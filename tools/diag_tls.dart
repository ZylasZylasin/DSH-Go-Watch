import 'dart:io';

Future<void> main() async {
  for (final url in [
    'https://pub.dev/api/packages/crypto',
    'https://pub.flutter-io.cn/api/packages/crypto',
    'https://storage.flutter-io.cn/flutter_infra_release/releases/releases_windows.json',
  ]) {
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      stdout.writeln('OK  $url -> ${res.statusCode} ${res.headers.contentType}');
      await res.drain<void>();
    } catch (e) {
      stdout.writeln('ERR $url -> ${e.runtimeType}: $e');
    } finally {
      client.close(force: true);
    }
  }
}
