import 'package:flutter/material.dart';

/// 工作区文件类型：决定图标、说明文字，以及能不能在手表上直接打开。
enum WorkspaceFileKind { image, text, code, markdown, json, pdf, archive, apk, executable, audio, video, spreadsheet, presentation, document, unknown }

class WorkspaceFileType {
  const WorkspaceFileType(this.kind, this.label, this.icon, this.openable);

  final WorkspaceFileKind kind;
  final String label;
  final IconData icon;

  /// 能在手表上打开（图片查看器 / 文本查看器）。
  final bool openable;

  bool get isImage => kind == WorkspaceFileKind.image;
  bool get isText => openable && kind != WorkspaceFileKind.image;
}

const Set<String> _imageExts = <String>{'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp', 'ico', 'heic', 'heif'};

const Set<String> _codeExts = <String>{
  'dart', 'py', 'js', 'mjs', 'cjs', 'ts', 'tsx', 'jsx', 'html', 'htm', 'css', 'scss', 'less', 'vue', 'svelte',
  'java', 'kt', 'kts', 'gradle', 'c', 'h', 'cpp', 'hpp', 'cc', 'cs', 'go', 'rs', 'rb', 'php', 'sql', 'swift',
  'm', 'mm', 'r', 'lua', 'pl', 'sh', 'bash', 'zsh', 'bat', 'cmd', 'ps1', 'xml', 'yaml', 'yml', 'toml', 'ini',
  'cfg', 'conf', 'properties', 'lock', 'patch', 'diff', 'tex', 'dockerfile', 'gitignore', 'gitattributes',
};

const Set<String> _textExts = <String>{
  'txt', 'log', 'csv', 'tsv', 'env', 'rst', 'adoc', 'srt', 'vtt',
};

const Set<String> _markdownExts = <String>{'md', 'markdown', 'mdx'};
const Set<String> _jsonExts = <String>{'json', 'jsonc', 'json5', 'ndjson'};
const Set<String> _archiveExts = <String>{'zip', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz', 'zst', 'jar', 'war', 'iso'};
const Set<String> _execExts = <String>{'exe', 'dll', 'so', 'dylib', 'bin', 'msi', 'bat', 'com', 'appimage', 'elf', 'o', 'a'};
const Set<String> _audioExts = <String>{'mp3', 'wav', 'flac', 'aac', 'ogg', 'opus', 'm4a', 'amr', 'mid', 'midi'};
const Set<String> _videoExts = <String>{'mp4', 'mov', 'mkv', 'avi', 'webm', 'flv', 'wmv', 'm4v', '3gp', 'ts'};
const Set<String> _spreadsheetExts = <String>{'xls', 'xlsx', 'xlsm', 'ods', 'numbers'};
const Set<String> _presentationExts = <String>{'ppt', 'pptx', 'odp', 'key'};
const Set<String> _documentExts = <String>{'doc', 'docx', 'odt', 'rtf', 'pages', 'epub'};
const Set<String> _specialTextNames = <String>{'dockerfile', 'makefile', 'readme', 'license', 'licence', 'notice', 'changelog', 'authors', 'contributing'};

/// 按文件名后缀识别类型。
WorkspaceFileType detectWorkspaceFile(String name) {
  final String lower = name.toLowerCase();
  final int dot = lower.lastIndexOf('.');
  final String ext = dot > 0 && dot < lower.length - 1 ? lower.substring(dot + 1) : '';
  if (ext.isEmpty || _specialTextNames.contains(lower)) {
    if (_specialTextNames.contains(lower)) {
      return const WorkspaceFileType(WorkspaceFileKind.text, '文本', Icons.text_snippet_outlined, true);
    }
    return const WorkspaceFileType(WorkspaceFileKind.unknown, '文件', Icons.insert_drive_file_outlined, false);
  }
  if (_imageExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.image, '图片', Icons.image_outlined, true);
  }
  if (_markdownExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.markdown, 'Markdown', Icons.article_outlined, true);
  }
  if (_jsonExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.json, 'JSON', Icons.data_object, true);
  }
  if (_codeExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.code, '代码', Icons.code, true);
  }
  if (_textExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.text, '文本', Icons.text_snippet_outlined, true);
  }
  if (ext == 'pdf') {
    return const WorkspaceFileType(WorkspaceFileKind.pdf, 'PDF 文档', Icons.picture_as_pdf_outlined, false);
  }
  if (ext == 'apk' || ext == 'aab') {
    return const WorkspaceFileType(WorkspaceFileKind.apk, '安卓安装包', Icons.android, false);
  }
  if (_archiveExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.archive, '压缩包', Icons.folder_zip_outlined, false);
  }
  if (_execExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.executable, '可执行文件', Icons.desktop_windows_outlined, false);
  }
  if (_audioExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.audio, '音频', Icons.audiotrack_outlined, false);
  }
  if (_videoExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.video, '视频', Icons.movie_outlined, false);
  }
  if (_spreadsheetExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.spreadsheet, '表格', Icons.table_chart_outlined, false);
  }
  if (_presentationExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.presentation, '演示文稿', Icons.slideshow_outlined, false);
  }
  if (_documentExts.contains(ext)) {
    return const WorkspaceFileType(WorkspaceFileKind.document, '文档', Icons.description_outlined, false);
  }
  return const WorkspaceFileType(WorkspaceFileKind.unknown, '文件', Icons.insert_drive_file_outlined, false);
}
