import 'dart:convert';

import 'package:web/web.dart' as web;

String _key(int? accountId) => accountId == null
    ? 'cricrise.progress.v1'
    : 'cricrise.progress.v1.account.$accountId';

Future<Set<String>> readProgress([int? accountId]) async {
  final data = web.window.localStorage.getItem(_key(accountId));
  if (data == null) return {};
  return (jsonDecode(data) as List<dynamic>).cast<String>().toSet();
}

Future<void> writeProgress(Set<String> selections, [int? accountId]) async {
  web.window.localStorage.setItem(
    _key(accountId),
    jsonEncode(selections.toList()),
  );
}
