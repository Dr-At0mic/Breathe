import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'osm_map_config.dart';

/// Pannable OpenStreetMap with a fixed center pin (move map, not the marker).
class OsmPickerMap extends StatefulWidget {
  const OsmPickerMap({
    super.key,
    required this.initialCenter,
    this.initialZoom = OsmMapConfig.pickerZoom,
    this.onCenterChanged,
  });

  final LatLng initialCenter;
  final double initialZoom;
  final ValueChanged<LatLng>? onCenterChanged;

  @override
  State<OsmPickerMap> createState() => OsmPickerMapState();
}

class OsmPickerMapState extends State<OsmPickerMap> {
  late final MapController _mapController;

  LatLng get center => _mapController.camera.center;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void moveTo(LatLng point, {double? zoom}) {
    _mapController.move(point, zoom ?? _mapController.camera.zoom);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: widget.initialCenter,
              initialZoom: widget.initialZoom,
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) {
                  widget.onCenterChanged?.call(camera.center);
                }
              },
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: OsmMapConfig.mapChildren,
          ),
        ),
        const IgnorePointer(
          child: Center(
            child: Icon(
              Icons.location_on_rounded,
              size: 44,
              color: Colors.redAccent,
            ),
          ),
        ),
      ],
    );
  }
}
