import 'dart:js_interop';

@JS('promptOverfieldInstall')
external JSBoolean _prompt();

bool promptWebInstall() => _prompt().toDart;
