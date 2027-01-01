import 'dart:convert';
import 'dart:io';

/// 手表上跑的一个小网页服务（默认 8730）。
///
/// 提供三件事：
/// * `/`       —— 登录：把手机带到账号授权页（代替在手表上扫码）
/// * `/pair`   —— 添加电脑：手机拍照/选图识别电脑上的配对二维码（jsQR 离线解码），
///                解出来的文本 POST 给手表，手表去跟 Server 换配对码
/// * `/jsqr.js`—— 内嵌的二维码解码器
class LanBridge {
  HttpServer? _server;

  String? lanIp;
  int? port;
  String _jsQr = '';
  String Function()? _loginUrl;
  String Function()? _deviceName;
  Future<Map<String, Object?>> Function(String scanned)? _onClaim;
  Map<String, Object?> Function()? _onStatus;

  bool get running => _server != null;

  String? get url => (lanIp == null || port == null) ? null : 'http://$lanIp:$port';

  String? get pairUrl => url == null ? null : '$url/pair';

  void configurePairing({
    required Future<Map<String, Object?>> Function(String scanned) onClaim,
    required Map<String, Object?> Function() onStatus,
  }) {
    _onClaim = onClaim;
    _onStatus = onStatus;
  }

  Future<bool> start({
    required String Function() loginUrl,
    required String Function() deviceName,
    String jsQr = '',
    int firstPort = 8730,
  }) async {
    _loginUrl = loginUrl;
    _deviceName = deviceName;
    _jsQr = jsQr;
    await stop();
    lanIp = await _firstLanAddress();
    for (int p = firstPort; p < firstPort + 10; p++) {
      try {
        final HttpServer server = await HttpServer.bind(InternetAddress.anyIPv4, p);
        _server = server;
        port = p;
        server.listen(_route);
        return true;
      } on SocketException {
        continue;
      }
    }
    return false;
  }

  Future<void> stop() async {
    final HttpServer? server = _server;
    _server = null;
    port = null;
    if (server != null) await server.close(force: true);
  }

  Future<void> _route(HttpRequest request) async {
    final HttpResponse response = request.response;
    response.headers.set('Cache-Control', 'no-store');
    try {
      final String path = request.uri.path;
      if (path == '/jsqr.js') {
        response.headers.contentType = ContentType('text', 'javascript', charset: 'utf-8');
        response.write(_jsQr);
      } else if (path == '/pair') {
        response.headers.contentType = ContentType.html;
        response.write(_pairPage());
      } else if (path == '/pair/claim' && request.method == 'POST') {
        final String body = await utf8.decoder.bind(request).join();
        Map<String, Object?> payload = <String, Object?>{};
        try {
          final Object? decoded = jsonDecode(body);
          if (decoded is Map) payload = decoded.cast<String, Object?>();
        } on FormatException {
          payload = <String, Object?>{};
        }
        final String scanned = '${payload['text'] ?? ''}';
        final Future<Map<String, Object?>> Function(String)? claim = _onClaim;
        final Map<String, Object?> result = claim == null
            ? <String, Object?>{'error': 'PAIRING_UNAVAILABLE'}
            : await claim(scanned);
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(result));
      } else if (path == '/pair/status') {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(_onStatus?.call() ?? <String, Object?>{}));
      } else {
        response.headers.contentType = ContentType.html;
        response.write(_loginPage());
      }
    } on Object catch (error) {
      response.statusCode = 500;
      response.write('bridge error: $error');
    }
    await response.close();
  }

  static String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  String _loginPage() {
    final String target = _loginUrl?.call() ?? '';
    final String name = _escape(_deviceName?.call() ?? 'DSH Go Watch');
    final String host = _escape(url ?? '');
    final String body = target.isEmpty
        ? '<p>手表当前没有待完成的登录。<br>请先在手表的「连接主机」页点「开始登录」，再刷新本页。</p>'
        : '<a class="btn" href="${_escape(target)}">在手机上登录</a>'
            '<div class="hint">按钮没反应就把地址粘到浏览器：<br>${_escape(target)}</div>';
    return '''
<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>DSH Go Watch · 登录</title>
<style>
  :root{color-scheme:dark}
  body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;
    background:linear-gradient(180deg,#23262F,#14161B);color:#E9EDF6;
    font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC",sans-serif}
  .card{width:min(92vw,440px);padding:26px 22px;border-radius:22px;background:rgba(255,255,255,.06);
    border:1px solid rgba(255,255,255,.10);box-shadow:0 18px 48px rgba(0,0,0,.45)}
  h1{margin:0 0 8px;font-size:19px;font-weight:600}
  p{margin:0 0 16px;font-size:13px;line-height:1.6;color:#9AA3B5}
  a.btn{display:block;text-align:center;text-decoration:none;padding:14px;border-radius:14px;
    background:#7C9CF5;color:#10131A;font-weight:600;font-size:15px}
  .hint{margin-top:14px;font-size:12px;color:#6F7889;word-break:break-all}
  .dot{display:inline-block;width:7px;height:7px;border-radius:4px;background:#5BC48B;margin-right:6px}
  .nav{margin-top:18px;font-size:12px;color:#7E879B}
  .nav a{color:#9DB4F7}
</style></head><body><div class="card">
  <h1><span class="dot"></span>DSH Go Watch</h1>
  <p>手表 <b>$name</b> 在线（$host）。</p>
  $body
  <div class="nav">要添加一台电脑？打开 <a href="/pair">$host/pair</a></div>
</div></body></html>
''';
  }

  String _pairPage() => '''
<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>DSH Go Watch · 添加电脑</title>
<style>
  :root{color-scheme:dark}
  body{margin:0;padding:18px 14px 40px;background:linear-gradient(180deg,#23262F,#14161B);color:#E9EDF6;
    font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC",sans-serif}
  .wrap{max-width:460px;margin:0 auto}
  h1{margin:6px 0 10px;font-size:19px;font-weight:600}
  p{margin:0 0 14px;font-size:13px;line-height:1.65;color:#9AA3B5}
  .pick{display:block;padding:13px;border-radius:14px;background:#7C9CF5;color:#10131A;text-align:center;
    font-weight:600;font-size:15px;cursor:pointer}
  input[type=file]{display:none}
  textarea{width:100%;box-sizing:border-box;margin-top:12px;min-height:70px;padding:10px;border-radius:12px;
    background:rgba(255,255,255,.06);border:1px solid rgba(255,255,255,.12);color:#E9EDF6;font-size:12px}
  button.alt{margin-top:10px;width:100%;padding:11px;border-radius:12px;background:rgba(255,255,255,.10);
    border:1px solid rgba(255,255,255,.16);color:#E9EDF6;font-size:14px;font-weight:600}
  .code{margin:16px 0;padding:18px;border-radius:16px;background:rgba(124,156,245,.14);
    border:1px solid rgba(124,156,245,.45);text-align:center}
  .code b{display:block;font-size:34px;letter-spacing:6px;font-variant-numeric:tabular-nums;color:#DCE6FF}
  .code small{display:block;margin-top:8px;font-size:12px;color:#9AA3B5}
  .ok{margin:16px 0;padding:16px;border-radius:16px;background:rgba(91,196,139,.14);
    border:1px solid rgba(91,196,139,.45);text-align:center;font-size:14px}
  .err{margin-top:12px;padding:12px;border-radius:12px;background:rgba(240,120,120,.14);
    border:1px solid rgba(240,120,120,.4);font-size:12.5px;color:#FFD5D5;white-space:pre-wrap}
  .step{font-size:12px;color:#6F7889;margin-top:16px;line-height:1.7}
</style></head><body><div class="wrap">
  <h1>添加电脑（配对）</h1>
  <p>在电脑上打开 DSH 的「远程」插件，点「添加手机」，屏幕上会出现配对二维码。<br>
     用下面的按钮拍下 / 选择那张二维码，识别后手表的屏幕上和这里都会出现一个 8 位码。</p>
  <label class="pick" for="shot">拍照 / 选择二维码图片</label>
  <input id="shot" type="file" accept="image/*" capture="environment">
  <textarea id="manual" placeholder="也可以把二维码里的链接粘贴到这里"></textarea>
  <button class="alt" id="send">用粘贴的内容配对</button>
  <div id="out"></div>
  <div class="step">识别出 8 位码后，在电脑的插件里输入它即可完成绑定。</div>
</div>
<canvas id="cv" style="display:none"></canvas>
<script src="/jsqr.js"></script>
<script>
const out = document.getElementById('out');
let timer = null;

function show(html) { out.innerHTML = html; }
function err(text) { show('<div class="err">' + text + '</div>'); }

function submit(text) {
  show('<div class="step">正在向手表申请配对码…</div>');
  fetch('/pair/claim', {
    method: 'POST',
    headers: {'Content-Type': 'application/json'},
    body: JSON.stringify({text: text})
  }).then(r => r.json()).then(d => {
    if (d.error) { err(d.error + (d.message ? '：' + d.message : '')); return; }
    show('<div class="code"><b>' + (d.code || '------') + '</b><small>' +
         (d.host ? '正在与「' + d.host + '」配对' : '') +
         '<br>把这 8 位码输入电脑上的 DSH 远程插件</small></div>' +
         '<div class="step" id="wait">等待电脑确认…</div>');
    if (timer) clearInterval(timer);
    timer = setInterval(check, 2000);
  }).catch(e => err('提交失败：' + e));
}

function check() {
  fetch('/pair/status').then(r => r.json()).then(d => {
    if (d.done) {
      clearInterval(timer); timer = null;
      show('<div class="ok">已添加电脑：' + (d.host || '') + '<br>回到手表就能看到它</div>');
    } else if (d.error) {
      clearInterval(timer); timer = null;
      err(d.error + (d.message ? '：' + d.message : ''));
    }
  }).catch(() => {});
}

document.getElementById('shot').addEventListener('change', ev => {
  const file = ev.target.files && ev.target.files[0];
  if (!file) return;
  const img = new Image();
  img.onload = () => {
    const cv = document.getElementById('cv');
    const scale = Math.min(1, 1400 / Math.max(img.width, img.height));
    cv.width = Math.round(img.width * scale);
    cv.height = Math.round(img.height * scale);
    const ctx = cv.getContext('2d');
    ctx.drawImage(img, 0, 0, cv.width, cv.height);
    const data = ctx.getImageData(0, 0, cv.width, cv.height);
    const res = (typeof jsQR === 'function') ? jsQR(data.data, cv.width, cv.height) : null;
    if (res && res.data) { submit(res.data); }
    else { err('没在图片里识别到二维码，换一张更清楚的，或把链接粘贴到下面的输入框。'); }
    URL.revokeObjectURL(img.src);
  };
  img.onerror = () => err('图片读不出来，换一张试试。');
  img.src = URL.createObjectURL(file);
});

document.getElementById('send').addEventListener('click', () => {
  const text = document.getElementById('manual').value.trim();
  if (!text) { err('先粘贴二维码里的链接'); return; }
  submit(text);
});
</script></body></html>
''';

  static Future<String?> _firstLanAddress() async {
    try {
      final List<NetworkInterface> interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      String? fallback;
      for (final NetworkInterface interface in interfaces) {
        for (final InternetAddress address in interface.addresses) {
          final String ip = address.address;
          if (ip.startsWith('192.168.') || ip.startsWith('10.')) return ip;
          fallback ??= ip;
        }
      }
      return fallback;
    } on Object {
      return null;
    }
  }
}
