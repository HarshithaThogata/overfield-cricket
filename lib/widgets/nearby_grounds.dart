import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../services/locate_stub.dart'
    if (dart.library.js_interop) '../services/locate_web.dart';
import '../services/progress_storage.dart';
import 'device_location_button.dart';

class NearbyGrounds extends StatefulWidget {
  const NearbyGrounds({super.key, required this.progress});

  final ProgressController progress;

  @override
  State<NearbyGrounds> createState() => _NearbyGroundsState();
}

class _NearbyGroundsState extends State<NearbyGrounds> {
  Coordinates? _position;

  Uri _maps(String query) => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': query,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.progress,
    builder: (context, _) {
      final grounds = (widget.progress.document('grounds') as List? ?? const [])
          .whereType<Map>();
      final position = _position;
      final nearby = [
        for (final ground in grounds)
          (
            name: ground['name'] as String,
            area: ground['area'] as String,
            coords: parseCoordinates(ground['coordinates'] as String? ?? ''),
            booking: parseBookingLink(ground['booking_url'] as String? ?? ''),
          ),
      ];
      final visible = position == null
          ? nearby
          : nearby.where((ground) => ground.coords != null).toList();
      if (position != null) {
        visible.sort(
          (a, b) => distanceKm(
            position,
            a.coords!,
          ).compareTo(distanceKm(position, b.coords!)),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              DeviceLocationButton(
                label: 'Find nearest saved grounds',
                fallbackHint: isAppleMobileBrowser
                    ? 'You can still search Apple Maps or Google Maps.'
                    : 'You can still use Search Google Maps.',
                onLocation: (position) => setState(() => _position = position),
              ),
              if (isAppleMobileBrowser)
                OutlinedButton.icon(
                  onPressed: () =>
                      openLocationLink(appleMapsLink('cricket grounds')),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Search Apple Maps'),
                ),
              if (canOpenLocationLinks)
                OutlinedButton.icon(
                  onPressed: () =>
                      openLocationLink(_maps('cricket grounds near me')),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Search Google Maps'),
                ),
              if (position != null)
                TextButton(
                  onPressed: () => setState(() => _position = null),
                  child: const Text('Show all saved grounds'),
                ),
            ],
          ),
          if (position != null && visible.isEmpty)
            const Text(
              'Add coordinates to a saved ground to see its distance.',
            ),
          for (final ground in visible)
            if (position != null ||
                ground.booking != null ||
                isAppleMobileBrowser)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ground.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        position != null
                            ? "${ground.area} · ${distanceKm(position, ground.coords!).toStringAsFixed(1)} km away"
                            : ground.area,
                      ),
                      if (canOpenLocationLinks)
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => openLocationLink(
                                _maps(
                                  ground.coords == null
                                      ? '${ground.name} ${ground.area}'
                                      : '${ground.coords!.latitude},${ground.coords!.longitude}',
                                ),
                              ),
                              child: Text(
                                isAppleMobileBrowser
                                    ? 'Open in Google Maps'
                                    : 'Open map',
                              ),
                            ),
                            if (isAppleMobileBrowser)
                              TextButton(
                                onPressed: () => openLocationLink(
                                  appleMapsLink(
                                    '${ground.name} ${ground.area}',
                                    pin: ground.coords,
                                  ),
                                ),
                                child: const Text('Open in Apple Maps'),
                              ),
                            if (ground.booking case final Uri booking)
                              TextButton(
                                onPressed: () => openLocationLink(booking),
                                child: const Text('Open booking site'),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
        ],
      );
    },
  );
}
