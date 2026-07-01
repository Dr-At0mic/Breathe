import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/maps/osm_picker_map.dart';
import '../../../../core/theme/app_colors.dart';

/// Full-screen map picker — pan/zoom the map; the center pin marks your spot.
class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key, required this.initial});

  final LatLng initial;

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final _mapKey = GlobalKey<OsmPickerMapState>();

  void _confirm() {
    final map = _mapKey.currentState;
    if (map == null) return;
    Navigator.pop(context, map.center);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Choose location'),
        actions: [
          TextButton(
            onPressed: _confirm,
            child: Text(
              'Use this spot',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: OsmPickerMap(
        key: _mapKey,
        initialCenter: widget.initial,
      ),
    );
  }
}
