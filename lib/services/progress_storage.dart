import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'backup_codec.dart';
import 'progress_unsupported.dart'
    if (dart.library.io) 'progress_io.dart'
    if (dart.library.js_interop) 'progress_web.dart';

abstract interface class ProgressStorage {
  Future<Set<String>> read();
  Future<void> write(Set<String> selections);
}

class LocalProgressStorage implements ProgressStorage {
  LocalProgressStorage({this.accountId});

  final int? accountId;

  @override
  Future<Set<String>> read() => readProgress(accountId);

  @override
  Future<void> write(Set<String> selections) => writeProgress(selections, accountId);
}

class ProgressController extends ChangeNotifier {
  ProgressController(this._storage);

  final ProgressStorage _storage;
  Set<String>? _selections;
  bool _saving = false;
  bool _disposed = false;

  bool get loaded => _selections != null;
  bool get ready => loaded && !_saving;

  Object? document(String name) {
    final prefix = 'document:$name:';
    for (final item in _selections ?? const <String>{}) {
      if (item.startsWith(prefix)) {
        return jsonDecode(item.substring(prefix.length));
      }
    }
    return null;
  }

  Future<void> saveDocuments(Map<String, Object?> documents) =>
      _update((selections) {
        for (final entry in documents.entries) {
          final prefix = 'document:${entry.key}:';
          selections.removeWhere((item) => item.startsWith(prefix));
          if (entry.value != null) {
            selections.add('$prefix${jsonEncode(entry.value)}');
          }
        }
      });

  String exportBackup() => encodeBackup(_selections!);

  void validateBackup(String text) => decodeBackup(text);

  Future<void> restoreBackup(String text) {
    final records = decodeBackup(text);
    return _update(
      (selections) => selections
        ..clear()
        ..addAll(records),
    );
  }

  bool contains(String key) => _selections?.contains(key) ?? false;

  Future<void> load() async {
    final selections = await _storage.read();
    if (_disposed) return;
    _selections = selections;
    notifyListeners();
  }

  Future<void> toggle(String key) => _update((selections) {
    if (!selections.remove(key)) selections.add(key);
  });

  Future<void> resetDrills() => _update(
    (selections) => selections.removeWhere((key) => key.startsWith('drill:')),
  );

  Future<void> _update(void Function(Set<String>) update) async {
    if (!ready) throw StateError('Local storage is busy or unavailable');
    final next = {..._selections!};
    update(next);
    _saving = true;
    notifyListeners();
    try {
      await _storage.write(next);
      _selections = next;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
