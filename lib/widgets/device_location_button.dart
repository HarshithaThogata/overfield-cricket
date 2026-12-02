import 'package:material_ui/material_ui.dart';

import '../models/coordinates.dart';
import '../services/locate_stub.dart'
    if (dart.library.js_interop) '../services/locate_web.dart';

class DeviceLocationButton extends StatefulWidget {
  const DeviceLocationButton({
    super.key,
    required this.label,
    required this.onLocation,
    required this.fallbackHint,
  });

  final String label;
  final String fallbackHint;
  final ValueChanged<Coordinates> onLocation;

  @override
  State<DeviceLocationButton> createState() => _DeviceLocationButtonState();
}

class _DeviceLocationButtonState extends State<DeviceLocationButton> {
  bool _loading = false;
  String? _error;

  Future<void> _find() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final position = await locate();
      if (mounted) widget.onLocation(position);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is StateError
              ? error.message
              : 'Could not get your location.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!canLocate) {
      return isAppleMobileBrowser
          ? const Text(
              'Open the HTTPS version in Safari to use device location.',
            )
          : const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: _loading ? null : _find,
          icon: const Icon(Icons.my_location),
          label: Text(
            _loading
                ? 'Finding your location…'
                : _error == null
                ? widget.label
                : 'Retry device location',
          ),
        ),
        if (_error case final String error)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text('$error ${widget.fallbackHint}'),
          ),
      ],
    );
  }
}
