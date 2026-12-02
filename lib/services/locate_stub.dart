import '../models/coordinates.dart';

const canLocate = false;
const isAppleMobileBrowser = false;

Future<Coordinates> locate() => Future.error(
  UnsupportedError('Location is available in supported browsers.'),
);

const canOpenLocationLinks = false;

void openLocationLink(Uri link) {}
