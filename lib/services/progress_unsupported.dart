Future<Set<String>> readProgress([int? accountId]) async => {};

Future<void> writeProgress(Set<String> selections, [int? accountId]) async {
  throw UnsupportedError('Local storage is unavailable on this platform');
}
