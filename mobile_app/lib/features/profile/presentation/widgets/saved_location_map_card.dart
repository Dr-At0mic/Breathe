import 'package:flutter/material.dart';
import 'package:flutter_osm_plugin/flutter_osm_plugin.dart';

import '../../../../core/theme/app_colors.dart';

/// OpenStreetMap preview with picker crosshair (pan map = move pin).
/// Reported center updates via [onCenterMoved] (throttle parent setState if needed).
class SavedLocationMapCard extends StatefulWidget {
  const SavedLocationMapCard({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.borderRadius,
    required this.onCenterMoved,
  });

  final double latitude;
  final double longitude;
  final double borderRadius;
  final ValueChanged<GeoPoint> onCenterMoved;

  @override
  State<SavedLocationMapCard> createState() => _SavedLocationMapCardState();
}

class _SavedLocationMapCardState extends State<SavedLocationMapCard> {
  late final MapController _controller;

  @override
  void initState() {
    super.initState();
    _controller = MapController.withPosition(
      initPosition: GeoPoint(
        latitude: widget.latitude,
        longitude: widget.longitude,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'LOCATION ON MAP',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                fontSize: 11,
              ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: SizedBox(
            height: 220,
            child: OSMFlutter(
              controller: _controller,
              onMapMoved: (region) => widget.onCenterMoved(region.center),
              mapIsLoading: const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              osmOption: const OSMOption(
                zoomOption: ZoomOption(initZoom: 16),
                isPicker: true,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Pan and zoom so the pin marks the right spot. Save applies name, icon, and pin changes.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}
