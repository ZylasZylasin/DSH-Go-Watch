import 'dart:io';
Future<void> main() async {
  for (final url in [
    'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json',
    'https://pub.dev/api/packages/crypto',
  ]) {
    final c = HttpClient();
    try {
      final r = await (await c.getUrl(Uri.parse(url))).close();
      stdout.writeln('OK  ${r.statusCode}  $url');
      await r.drain<void>();
    } catch (e) {
      stdout.writeln('ERR $url -> $e');
    } finally { c.close(force: true); }
  }
}
