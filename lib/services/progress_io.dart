import 'dart:convert';
import 'dart:io';

File _progressFile(int? accountId) {
  final env = Platform.environment;
  final base = Platform.isWindows
      ? (env['LOCALAPPDATA'] ?? env['APPDATA'])
      : (env['XDG_DATA_HOME'] ??
            (env['HOME'] == null
                ? null
                : '${env['HOME']}/${Platform.isMacOS ? 'Library/Application Support' : '.local/share'}'));
  if (base == null) {
    throw FileSystemException('Local app data directory is unavailable');
  }
  final name = accountId == null ? 'progress' : 'progress-account-$accountId';
  return File('$base/CricRise/$name.json');
}

Future<Set<String>> readProgress([int? accountId]) async {
  final file = _progressFile(accountId);
  if (!await file.exists()) return {};
  return (jsonDecode(await file.readAsString()) as List<dynamic>)
      .cast<String>()
      .toSet();
}

Future<void> writeProgress(Set<String> selections, [int? accountId]) async {
  final file = _progressFile(accountId);
  await file.parent.create(recursive: true);
  final temporary = await file.parent.createTemp('progress-');
  try {
    final pending = File('${temporary.path}/progress.json');
    await pending.writeAsString(jsonEncode(selections.toList()), flush: true);
    await pending.rename(file.path);
  } finally {
    await temporary.delete(recursive: true);
  }
}
