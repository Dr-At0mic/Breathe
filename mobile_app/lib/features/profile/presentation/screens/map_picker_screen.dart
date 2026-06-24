import 'package:flutter/material.dart';
import 'package:flutter_osm_plugin/flutter_osm_plugin.dart';

import '../../../../core/theme/app_colors.dart';

/// Full-screen OSM picker — avoids the small [AlertDialog] embed that can ANR / crash on some devices (e.g. Oppo).
class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key, required this.initial});

  final GeoPoint initial;

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late final MapController _controller;

  @override
  void initState() {
    super.initState();
    _controller = MapController.withPosition(initPosition: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final center = await _controller.centerMap;
    if (!mounted) return;
    Navigator.pop(context, center);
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
      body: Stack(
        children: [
          Positioned.fill(
            child: OSMFlutter(
              controller: _controller,
              mapIsLoading: const Center(
                child: CircularProgressIndicator(),
              ),
              osmOption: const OSMOption(
                zoomOption: ZoomOption(initZoom: 14),
                isPicker: true,
              ),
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
      ),
    );
  }
}
