import 'dart:convert';
import 'dart:io';

import 'package:dsh_remote/dsh_remote.dart';

/// 可选的翻译服务。设置里可以改「优先调用」哪一家，失败自动降级到下一家。
enum TranslateProvider { deepseek, microsoft, google }

extension TranslateProviderLabel on TranslateProvider {
  String get label => switch (this) {
        TranslateProvider.deepseek => 'DeepSeek',
        TranslateProvider.microsoft => '微软',
        TranslateProvider.google => '谷歌',
      };
}

TranslateProvider translateProviderByName(String? name) => TranslateProvider.values.firstWhere(
      (TranslateProvider p) => p.name == name,
      orElse: () => TranslateProvider.deepseek,
    );

/// 翻译配置：由 AppState 写入（读 SharedPreferences），随设置变化即时生效。
class TranslateConfig {
  TranslateConfig._();

  static TranslateProvider preferred = TranslateProvider.deepseek;
  static String deepSeekKey = '';
  static String microsoftKey = '';
  static String microsoftRegion = '';
  static bool deepSeekLoggedIn = false;

  // ---- 宿主（电脑上的 DSH）翻译：可复用宿主登录的 DeepSeek 账号 ----
  static bool hostEnabled = false;
  static DshClient? hostClient;
  static List<String> hostProviders = const <String>[];
  static int hostMaxChars = 4000;

  /// 尝试顺序：优先的在前，其余按枚举顺序兜底。
  static List<TranslateProvider> get order => <TranslateProvider>[
        preferred,
        ...TranslateProvider.values.where((TranslateProvider p) => p != preferred),
      ];
}

/// 思维链翻译：按 TranslateConfig.order 依次尝试 DeepSeek / 微软 / 谷歌。
/// 结果按 (provider, 原文) 缓存，避免同一条反复请求。
class TranscriptTranslate {
  TranscriptTranslate._();

  static final Map<String, String> _cache = <String, String>{};

  static Future<String> toZh(String text) async {
    final String source = text.trim();
    if (source.isEmpty) return '';
    Object? lastError;
    // 优先走宿主：宿主登录了 DeepSeek 账号（deepseek-account）时可直接用它翻译。
    if (TranslateConfig.hostEnabled && TranslateConfig.hostClient != null) {
      final String key = 'host\u0000$source';
      final String? cached = _cache[key];
      if (cached != null) return cached;
      try {
        final String result = await _hostTranslate(source);
        if (result.isNotEmpty) {
          _cache[key] = result;
          return result;
        }
      } on Object catch (error) {
        lastError = error;
      }
    }
    for (final TranslateProvider provider in TranslateConfig.order) {
      final String key = '${provider.name}\u0000$source';
      final String? cached = _cache[key];
      if (cached != null) return cached;
      try {
        final String result = switch (provider) {
          TranslateProvider.deepseek => await _deepSeek(source),
          TranslateProvider.microsoft => await _microsoft(source),
          TranslateProvider.google => await _google(source),
        };
        if (result.isEmpty) throw Exception('空结果');
        _cache[key] = result;
        return result;
      } on Object catch (error) {
        lastError = error;
      }
    }
    throw Exception('所有翻译服务都失败：$lastError');
  }

  /// 宿主侧翻译：`cotTranslation/translate`，provider 可用 deepseek-account（宿主网页登录的 DeepSeek 账号）、
  /// deepseek-official、bing、google，取决于宿主返回的 availableProviders。
  static Future<String> _hostTranslate(String text) async {
    final DshClient? client = TranslateConfig.hostClient;
    if (client == null) throw Exception('宿主未连接');
    final List<String> allowed = TranslateConfig.hostProviders;
    final List<String> candidates = <String>[
      for (final String p in const <String>['deepseek-account', 'deepseek-official', 'bing', 'google'])
        if (allowed.isEmpty || allowed.contains(p)) p,
    ];
    if (candidates.isEmpty) throw Exception('宿主没有可用的翻译服务');
    final int maxChars = TranslateConfig.hostMaxChars > 0 ? TranslateConfig.hostMaxChars : 4000;
    Object? last;
    for (final String provider in candidates) {
      try {
        final StringBuffer out = StringBuffer();
        for (final String part in _splitText(text, maxChars)) {
          final String piece =
              await client.translateReasoning(part, targetLanguage: 'zh-CN', provider: provider);
          out.write(piece);
        }
        final String result = out.toString().trim();
        if (result.isNotEmpty) return result;
      } on Object catch (error) {
        last = error;
      }
    }
    throw Exception('宿主翻译失败：$last');
  }

  /// 按最大长度切分（尽量在空白/换行处断开，避免超出宿主单次上限）。
  static List<String> _splitText(String text, int maxChars) {
    if (text.length <= maxChars) return <String>[text];
    final List<String> parts = <String>[];
    int start = 0;
    while (start < text.length) {
      int end = start + maxChars;
      if (end >= text.length) {
        parts.add(text.substring(start));
        break;
      }
      int cut = end;
      for (int i = end; i > start + maxChars ~/ 2; i--) {
        final int c = text.codeUnitAt(i - 1);
        if (c == 10 || c == 32) {
          cut = i;
          break;
        }
      }
      parts.add(text.substring(start, cut));
      start = cut;
    }
    return parts;
  }

  static Future<String> _google(String text) async {
    final Uri uri = Uri.https('translate.googleapis.com', '/translate_a/single', <String, String>{
      'client': 'gtx',
      'sl': 'auto',
      'tl': 'zh-CN',
      'dt': 't',
      'q': text,
    });
    final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client.getUrl(uri);
      request.headers.set('User-Agent', 'Mozilla/5.0 (Linux; Android 11) DSHGoWatch/1.0');
      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw Exception('谷歌 HTTP ${response.statusCode}');
      }
      final Object? decoded = jsonDecode(body);
      final StringBuffer out = StringBuffer();
      if (decoded is List && decoded.isNotEmpty && decoded.first is List) {
        for (final Object? segment in decoded.first as List) {
          if (segment is List && segment.isNotEmpty && segment.first is String) {
            out.write(segment.first);
          }
        }
      }
      return out.toString().trim();
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _microsoft(String text) async {
    final String key = TranslateConfig.microsoftKey.trim();
    if (key.isEmpty) throw Exception('未配置微软翻译密钥');
    final String region = TranslateConfig.microsoftRegion.trim();
    final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request =
          await client.postUrl(Uri.parse('https://api.cognitive.microsofttranslator.com/translate?api-version=3.0&to=zh-Hans'));
      request.headers.set('Content-Type', 'application/json');
      request.headers.set('Ocp-Apim-Subscription-Key', key);
      if (region.isNotEmpty) request.headers.set('Ocp-Apim-Subscription-Region', region);
      request.add(utf8.encode(jsonEncode(<Map<String, String>>[
        <String, String>{'Text': text},
      ])));
      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw Exception('微软 HTTP ${response.statusCode}');
      }
      final Object? decoded = jsonDecode(body);
      if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        final Object? list = (decoded.first as Map)['translations'];
        if (list is List && list.isNotEmpty && list.first is Map) {
          final Object? t = (list.first as Map)['text'];
          if (t is String) return t.trim();
        }
      }
      throw Exception('微软返回格式异常');
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _deepSeek(String text) async {
    final String key = TranslateConfig.deepSeekKey.trim();
    if (key.isEmpty) throw Exception('DeepSeek 未登录');
    final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final HttpClientRequest request = await client.postUrl(Uri.parse('https://api.deepseek.com/chat/completions'));
      request.headers.set('Content-Type', 'application/json');
      request.headers.set('Authorization', 'Bearer $key');
      request.add(utf8.encode(jsonEncode(<String, Object?>{
        'model': 'deepseek-chat',
        'stream': false,
        'temperature': 0.2,
        'messages': <Map<String, String>>[
          <String, String>{
            'role': 'system',
            'content': '你是翻译。把用户发来的内容翻译成简体中文，只输出译文，不要解释。',
          },
          <String, String>{'role': 'user', 'content': text},
        ],
      })));
      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw Exception('DeepSeek HTTP ${response.statusCode}');
      }
      final Object? decoded = jsonDecode(body);
      if (decoded is Map) {
        final Object? choices = decoded['choices'];
        if (choices is List && choices.isNotEmpty && choices.first is Map) {
          final Object? message = (choices.first as Map)['message'];
          if (message is Map && message['content'] is String) {
            return (message['content'] as String).trim();
          }
        }
      }
      throw Exception('DeepSeek 返回格式异常');
    } finally {
      client.close(force: true);
    }
  }

  /// DeepSeek 登录验证：拿 API Key 调 `GET /models`，200 即视为登录成功。
  static Future<bool> verifyDeepSeekKey(String key) async {
    final String k = key.trim();
    if (k.isEmpty) return false;
    final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse('https://api.deepseek.com/models'));
      request.headers.set('Authorization', 'Bearer $k');
      final HttpClientResponse response = await request.close();
      await response.drain<void>();
      return response.statusCode == 200;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
