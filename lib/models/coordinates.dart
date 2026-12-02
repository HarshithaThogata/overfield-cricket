import 'dart:math' as math;

typedef Coordinates = ({double latitude, double longitude});

Coordinates? parseCoordinates(String input) {
  final parts = input.split(',');
  if (parts.length != 2) return null;
  final latitude = double.tryParse(parts[0].trim());
  final longitude = double.tryParse(parts[1].trim());
  if (latitude == null ||
      longitude == null ||
      !latitude.isFinite ||
      !longitude.isFinite ||
      latitude.abs() > 90 ||
      longitude.abs() > 180) {
    return null;
  }
  return (latitude: latitude, longitude: longitude);
}

double distanceKm(Coordinates first, Coordinates second) {
  double radians(double degrees) => degrees * math.pi / 180;
  final lat = math.sin(radians(second.latitude - first.latitude) / 2);
  final lon = math.sin(radians(second.longitude - first.longitude) / 2);
  final a =
      lat * lat +
      math.cos(radians(first.latitude)) *
          math.cos(radians(second.latitude)) *
          lon *
          lon;
  return 12742 * math.asin(math.sqrt(a.clamp(0, 1)));
}

Uri? parseBookingLink(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

Uri appleMapsLink(String query, {Coordinates? pin}) => Uri.https(
  'maps.apple.com',
  '/',
  {'q': query, if (pin != null) 'll': '${pin.latitude},${pin.longitude}'},
);
