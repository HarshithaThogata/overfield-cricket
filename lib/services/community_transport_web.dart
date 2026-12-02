import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<Object?> sendCommunityRequest(
  String path,
  Map<String, Object?>? data,
) async {
  final headers = web.Headers();
  if (data != null) headers.set('Content-Type', 'application/json');
  final response = await web.window
      .fetch(
        path.toJS,
        web.RequestInit(
          method: data == null ? 'GET' : 'POST',
          credentials: 'same-origin',
          headers: headers,
          body: data == null ? null : jsonEncode(data).toJS,
        ),
      )
      .toDart
      .timeout(const Duration(seconds: 12));
  final raw = (await response.text().toDart).toDart;
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw StateError('The community service is unavailable.');
  }
  if (!response.ok) {
    final message = decoded is Map ? decoded['error'] : null;
    throw StateError(message is String ? message : 'Request failed.');
  }
  return decoded;
}
