import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// Shared OpenStreetMap raster settings for [flutter_map].
///
/// Map **display** uses live OSM tiles from the internet — not local OSRM data.
/// OSRM (Docker) is only used server-side to draw driving route lines on trips.
class OsmMapConfig {
  OsmMapConfig._();

  static const String userAgentPackageName = 'com.breathe.user';

  static const String tileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const double pickerZoom = 14;
  static const double editCardZoom = 16;

  static TileLayer get tileLayer => TileLayer(
        urlTemplate: tileUrlTemplate,
        userAgentPackageName: userAgentPackageName,
      );

  static List<Widget> get mapChildren => [
        tileLayer,
        const SimpleAttributionWidget(
          source: Text('© OpenStreetMap contributors'),
        ),
      ];
}
