import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../models/coordinates.dart';

bool get canLocate => web.window.isSecureContext;

bool get isAppleMobileBrowser {
  final navigator = web.window.navigator;
  final agent = navigator.userAgent;
  return agent.contains('iPhone') ||
      agent.contains('iPad') ||
      agent.contains('iPod') ||
      (agent.contains('Macintosh') && navigator.maxTouchPoints > 1);
}

Future<Coordinates> locate() async {
  final result = Completer<Coordinates>();
  web.window.navigator.geolocation.getCurrentPosition(
    ((web.GeolocationPosition position) {
      final coordinates = position.coords;
      result.complete((
        latitude: coordinates.latitude,
        longitude: coordinates.longitude,
      ));
    }).toJS,
    ((web.GeolocationPositionError error) {
      result.completeError(
        StateError(switch (error.code) {
          1 =>
            isAppleMobileBrowser
                ? 'Location is blocked. In Safari, open the Page Menu, then Website Settings, and allow Location.'
                : 'Location is blocked. Allow Location in your browser’s site settings, then retry.',
          2 => 'Your browser could not find your location. Check that device location is turned on.',
          _ => 'Your device did not return a location in time.',
        }),
      );
    }).toJS,
    web.PositionOptions(
      enableHighAccuracy: false,
      timeout: 30000,
      maximumAge: 120000,
    ),
  );
  return result.future.timeout(
    const Duration(seconds: 45),
    onTimeout: () =>
        throw StateError('Your device did not return a location in time.'),
  );
}

bool get canOpenLocationLinks => true;

void openLocationLink(Uri link) =>
    web.window.open(link.toString(), '_blank', 'noopener,noreferrer');
