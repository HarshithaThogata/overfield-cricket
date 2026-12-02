import 'package:web/web.dart' as web;

bool openEmailDraft(Uri address) {
  web.window.location.assign(address.toString());
  return true;
}
