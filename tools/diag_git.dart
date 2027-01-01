import 'dart:io';

Future<void> main() async {
  final flutter = r'E:\DeepSeek 工作区\Dsh go watch 版\env\flutter';
  for (final spec in [
    ['git', ['--version'], flutter],
    [
      'git',
      ['-c', 'log.showSignature=false', 'log', '-n', '1', '--pretty=format:%ar'],
      flutter
    ],
    [r'E:\DeepSeek 工作区\Dsh go watch 版\env\git\cmd\git.exe', ['--version'], null],
  ]) {
    final exe = spec[0] as String;
    final args = (spec[1] as List).cast<String>();
    final cwd = spec[2] as String?;
    try {
      final p = await Process.start(exe, args, workingDirectory: cwd);
      final out = await p.stdout.transform(SystemEncoding().decoder).join();
      final err = await p.stderr.transform(SystemEncoding().decoder).join();
      stdout.writeln('OK  $exe $args cwd=$cwd rc=${await p.exitCode} out=${out.trim()} err=${err.trim()}');
    } catch (e) {
      stdout.writeln('ERR $exe $args cwd=$cwd -> ${e.runtimeType}: $e');
    }
  }
}
