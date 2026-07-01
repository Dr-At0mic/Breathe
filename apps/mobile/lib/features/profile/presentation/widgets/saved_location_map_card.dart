import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/maps/osm_map_config.dart';
import '../../../../core/maps/osm_picker_map.dart';
import '../../../../core/theme/app_colors.dart';

/// OpenStreetMap preview with picker crosshair (pan map = move pin).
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
  final ValueChanged<LatLng> onCenterMoved;

  @override
  State<SavedLocationMapCard> createState() => _SavedLocationMapCardState();
}

class _SavedLocationMapCardState extends State<SavedLocationMapCard> {
  final _mapKey = GlobalKey<OsmPickerMapState>();

  @override
  void didUpdateWidget(SavedLocationMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      _mapKey.currentState?.moveTo(
        LatLng(widget.latitude, widget.longitude),
        zoom: OsmMapConfig.editCardZoom,
      );
    }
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
            child: OsmPickerMap(
              key: _mapKey,
              initialCenter: LatLng(widget.latitude, widget.longitude),
              initialZoom: OsmMapConfig.editCardZoom,
              onCenterChanged: widget.onCenterMoved,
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
