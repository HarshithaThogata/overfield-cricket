import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('LanguageModel.availability')
external JSPromise<JSString> _availability(_Options options);

@JS('LanguageModel.create')
external JSPromise<_Session> _create(_Options options);

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({
    required JSArray<_TextLanguage> expectedInputs,
    required JSArray<_TextLanguage> expectedOutputs,
  });
}

extension type _TextLanguage._(JSObject _) implements JSObject {
  external factory _TextLanguage({
    required String type,
    required JSArray<JSString> languages,
  });
}

extension type _Monitor._(JSObject _) implements JSObject {
  external void addEventListener(String event, JSFunction listener);
}

extension type _DownloadEvent._(JSObject _) implements JSObject {
  external double get loaded;
}

extension type _Session._(JSObject _) implements JSObject {
  external JSPromise<JSString> prompt(String input);
  external void destroy();
}

_Options _options({JSFunction? monitor}) {
  final text = [
    _TextLanguage(type: 'text', languages: ['en'.toJS].toJS),
  ].toJS;
  final options = _Options(expectedInputs: text, expectedOutputs: text);
  if (monitor != null) options.setProperty('monitor'.toJS, monitor);
  return options;
}

bool get hasCoachModel => globalContext.has('LanguageModel');

Future<String> coachAvailability() async {
  if (!hasCoachModel) return 'unavailable';
  try {
    return (await _availability(_options()).toDart).toDart;
  } catch (_) {
    return 'unavailable';
  }
}

Future<String> askCoach(
  String prompt, {
  required void Function(double) onDownload,
}) async {
  final options = _options(
    monitor: ((_Monitor monitor) {
      monitor.addEventListener(
        'downloadprogress',
        ((_DownloadEvent event) {
          onDownload(event.loaded.clamp(0.0, 1.0));
        }).toJS,
      );
    }).toJS,
  );
  final session = await _create(options).toDart;
  try {
    return (await session.prompt(prompt).toDart).toDart.trim();
  } finally {
    session.destroy();
  }
}
