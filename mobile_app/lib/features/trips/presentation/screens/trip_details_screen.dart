import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/driving_route_model.dart';
import '../../../../data/models/trip_detail_model.dart';
import '../../../../data/repositories/trips_repository.dart';

IconData _tripGuidanceIcon(String k) {
  switch (k) {
    case 'air':
      return Icons.flight;
    case 'train':
      return Icons.train;
    case 'fitness_center':
      return Icons.fitness_center;
    default:
      return Icons.health_and_safety;
  }
}

/// Trip detail backed by `GET /trips/:id` — forecast timeline, home vs destination, complete trip.
class TripDetailsScreen extends StatefulWidget {
  const TripDetailsScreen({
    super.key,
    required this.tripId,
  });

  final String tripId;

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  TripDetail? _detail;
  DrivingRouteResponse? _drivingRoute;
  String? _routeError;
  Object? _error;
  bool _loading = true;
  bool _completing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = sl<TripsRepository>();
      final d = await repo.getTrip(widget.tripId);
      DrivingRouteResponse? route;
      String? routeErr;
      try {
        route = await repo.getDrivingRoute(widget.tripId);
      } on ApiException catch (e) {
        routeErr = e.message ?? 'Could not load driving route';
      }
      if (!mounted) return;
      setState(() {
        _detail = d;
        _drivingRoute = route;
        _routeError = routeErr;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _onCompleteTrip() async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Mark trip complete?'),
            content: const Text(
              'We will save destination (and home) AQI snapshots for your archive. '
              'You can view them under Profile → Archive.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Complete'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok || !mounted) return;
    setState(() => _completing = true);
    try {
      await sl<TripsRepository>().completeTrip(widget.tripId);
      if (!mounted) return;
      setState(() => _completing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Trip saved to your archive.')),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _completing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Request failed')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _completing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: true,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error.toString(), textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(onPressed: _load, child: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                : _detail == null
                    ? const SizedBox.shrink()
                    : _buildLoaded(context, _detail!),
      ),
    );
  }

  Widget _buildLoaded(BuildContext context, TripDetail d) {
    final title = d.destination.isNotEmpty ? d.destination : d.tripName;
    return CustomScrollView(
      slivers: [
        _DetailsAppBar(title: title),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: context.verticalSpacing),
                _DestinationSection(detail: d),
                if (d.airWindowInsight != null) ...[
                  SizedBox(height: context.verticalSpacing),
                  _AirWindowInsightCard(insight: d.airWindowInsight!),
                ],
                if (d.originComparison != null) ...[
                  SizedBox(height: context.verticalSpacing),
                  _OriginComparisonCard(comparison: d.originComparison!),
                ],
                SizedBox(height: context.verticalSpacing * 1.5),
                _MapAndWeatherSection(
                  drivingRoute: _drivingRoute,
                  routeError: _routeError,
                  onRetryRoute: _load,
                  imageUrl: (d.imageUrl != null && d.imageUrl!.isNotEmpty)
                      ? d.imageUrl!
                      : 'https://images.unsplash.com/photo-1523482580670-f9221ab0eb61?w=800&q=80',
                  areaLabel: d.destination,
                  temperature: d.temperature,
                  condition: d.condition,
                  humidity: d.humidity,
                ),
                SizedBox(height: context.verticalSpacing * 1.5),
                _ForecastSection(timeline: d.airTimeline),
                SizedBox(height: context.verticalSpacing * 1.5),
                _GuidanceSection(
                  title: 'Travel & air tips',
                  items: d.transportGuidance.isNotEmpty
                      ? d.transportGuidance
                      : d.healthGuidance,
                ),
                if (d.isUpcoming) ...[
                  SizedBox(height: context.verticalSpacing * 1.5),
                  FilledButton(
                    onPressed: _completing ? null : _onCompleteTrip,
                    child: _completing
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Mark trip complete'),
                  ),
                ],
                if (d.isCompleted) ...[
                  SizedBox(height: context.verticalSpacing),
                  Text(
                    'This trip is in your archive. Open Profile → Archive for the full log.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                  ),
                ],
                SizedBox(height: context.bottomNavBarPadding),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailsAppBar extends StatelessWidget {
  const _DetailsAppBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final padding = context.horizontalPadding;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: padding,
              child: Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.arrow_back, color: AppColors.primary),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.all(8),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: padding * 0.5),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            SizedBox(width: padding * 0.5),
          ],
        ),
      ),
    );
  }
}

class _DestinationSection extends StatelessWidget {
  const _DestinationSection({required this.detail});

  final TripDetail detail;

  @override
  Widget build(BuildContext context) {
    final tripName = detail.tripName.isNotEmpty ? detail.tripName : detail.destination;
    final parts = tripName.split(', ');
    final city = parts.isNotEmpty ? parts[0] : tripName;
    final country = parts.length > 1 ? parts.sublist(1).join(', ') : '';
    final aqiTone = !detail.hasValidAqi
        ? AppColors.outline
        : detail.aqi <= 50
            ? AppColors.primary
            : detail.aqi <= 100
                ? AppColors.tertiary
                : AppColors.error;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'DESTINATION & STAY WINDOW',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.tertiary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
              ),
              const SizedBox(height: 8),
              RichText(
                text: TextSpan(
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.onSurface,
                      ),
                  children: [
                    TextSpan(text: country.isNotEmpty ? '$city, ' : city),
                    if (country.isNotEmpty)
                      TextSpan(
                        text: country,
                        style: const TextStyle(color: AppColors.primary),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                detail.dates,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  detail.aqiLevel.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    detail.hasValidAqi ? '${detail.aqi}' : '—',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 48,
                          height: 1,
                          color: aqiTone,
                        ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'AQI',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AirWindowInsightCard extends StatelessWidget {
  const _AirWindowInsightCard({required this.insight});

  final TripAirWindowInsight insight;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.2;
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Best & worst air in your dates',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          _insightRow(
            context,
            Icons.trending_down,
            'Best day',
            insight.bestLabel,
            insight.bestAqi,
          ),
          const SizedBox(height: 8),
          _insightRow(
            context,
            Icons.trending_up,
            'Worst day',
            insight.worstLabel,
            insight.worstAqi,
          ),
          const SizedBox(height: 8),
          Text(
            'Average AQI across stay: ${insight.averageAqi}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  Widget _insightRow(
    BuildContext context,
    IconData icon,
    String label,
    String day,
    int aqi,
  ) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$label · $day',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        Text(
          '$aqi AQI',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }
}

class _OriginComparisonCard extends StatelessWidget {
  const _OriginComparisonCard({required this.comparison});

  final TripOriginComparison comparison;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.2;
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Home vs destination',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _miniAqi(
                  context,
                  comparison.originLabel,
                  comparison.originAqi,
                  comparison.originAqiLevel,
                ),
              ),
              Icon(Icons.arrow_forward, color: AppColors.outline),
              Expanded(
                child: _miniAqi(
                  context,
                  'Destination',
                  comparison.destinationAqi,
                  comparison.destinationAqiLevel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            comparison.summary,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  height: 1.45,
                ),
          ),
        ],
      ),
    );
  }

  Widget _miniAqi(BuildContext context, String label, int aqi, String level) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
        ),
        Text(
          '$aqi',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        Text(
          level,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }
}

class _MapAndWeatherSection extends StatelessWidget {
  const _MapAndWeatherSection({
    required this.drivingRoute,
    this.routeError,
    this.onRetryRoute,
    required this.imageUrl,
    required this.areaLabel,
    required this.temperature,
    required this.condition,
    required this.humidity,
  });

  final DrivingRouteResponse? drivingRoute;
  final String? routeError;
  final VoidCallback? onRetryRoute;
  final String imageUrl;
  final String areaLabel;
  final int temperature;
  final String condition;
  final int humidity;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    final mapWidget = _pickMapCard(context, radius);
    final errBanner = (routeError != null && routeError!.isNotEmpty)
        ? Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: AppColors.tertiaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.route, size: 20, color: AppColors.tertiary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Driving route unavailable',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      routeError!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            height: 1.35,
                          ),
                    ),
                    if (onRetryRoute != null) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: onRetryRoute,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Retry route'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          )
        : null;
    return context.width >= 800
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (errBanner != null) errBanner,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: mapWidget),
                  SizedBox(width: context.verticalSpacing),
                  Expanded(
                    child: _WeatherCard(
                      radius: radius,
                      temperature: temperature,
                      condition: condition,
                      humidity: humidity,
                    ),
                  ),
                ],
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (errBanner != null) errBanner,
              mapWidget,
              SizedBox(height: context.verticalSpacing),
              _WeatherCard(
                radius: radius,
                temperature: temperature,
                condition: condition,
                humidity: humidity,
              ),
            ],
          );
  }

  Widget _pickMapCard(BuildContext context, double radius) {
    if (drivingRoute != null && drivingRouteHasValidEndpoints(drivingRoute!)) {
      return _DrivingRouteMapCard(
        route: drivingRoute!,
        radius: radius,
        label: areaLabel,
      );
    }
    return _MapCard(imageUrl: imageUrl, radius: radius, label: areaLabel);
  }
}

String _formatDriveDuration(int seconds) {
  if (seconds < 3600) {
    return '${(seconds / 60).round()} min';
  }
  final h = seconds ~/ 3600;
  final m = ((seconds % 3600) / 60).round();
  return '${h}h ${m}m';
}

LatLngBounds _expandTinyMapBounds(LatLngBounds b) {
  var latSpan = (b.north - b.south).abs();
  var lonSpan = (b.east - b.west).abs();
  const minDeg = 0.015;
  if (latSpan >= minDeg && lonSpan >= minDeg) return b;
  final cLat = (b.north + b.south) / 2;
  final cLon = (b.east + b.west) / 2;
  latSpan = latSpan < minDeg ? minDeg : latSpan;
  lonSpan = lonSpan < minDeg ? minDeg : lonSpan;
  return LatLngBounds(
    LatLng(cLat - latSpan / 2 - 0.002, cLon - lonSpan / 2 - 0.002),
    LatLng(cLat + latSpan / 2 + 0.002, cLon + lonSpan / 2 + 0.002),
  );
}

LatLngBounds _boundsForRouteMap(
  DrivingRouteResponse route, {
  required bool trustOsrm,
}) {
  final o = LatLng(route.origin.lat, route.origin.lon);
  final d = LatLng(route.destination.lat, route.destination.lon);
  final pts = <LatLng>[o, d];
  if (trustOsrm) {
    for (final rt in route.routes) {
      pts.addAll(lineStringToLatLngs(rt.geometry));
    }
  }
  return _expandTinyMapBounds(LatLngBounds.fromPoints(pts));
}

class _DrivingRouteMapCard extends StatefulWidget {
  const _DrivingRouteMapCard({
    required this.route,
    required this.radius,
    required this.label,
  });

  final DrivingRouteResponse route;
  final double radius;
  final String label;

  @override
  State<_DrivingRouteMapCard> createState() => _DrivingRouteMapCardState();
}

class _DrivingRouteMapCardState extends State<_DrivingRouteMapCard> {
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _mapReady = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final trustOsrm = isOsrmGeometryTrustworthy(route);

    final sorted = [...route.routes]..sort((a, b) {
        if (a.recommended == b.recommended) return a.rank.compareTo(b.rank);
        return a.recommended ? 1 : -1;
      });

    final lines = <Polyline>[];
    if (trustOsrm) {
      for (final r in sorted) {
        final pts = lineStringToLatLngs(r.geometry);
        if (pts.isEmpty) continue;
        lines.add(
          Polyline(
            points: pts,
            color: r.recommended
                ? AppColors.primary
                : AppColors.outlineVariant.withValues(alpha: 0.75),
            strokeWidth: r.recommended ? 5.5 : 3.5,
          ),
        );
      }
    } else {
      final o = LatLng(route.origin.lat, route.origin.lon);
      final d = LatLng(route.destination.lat, route.destination.lon);
      lines.add(
        Polyline(
          points: [o, d],
          color: AppColors.outlineVariant.withValues(alpha: 0.9),
          strokeWidth: 4,
        ),
      );
    }

    final bounds = _boundsForRouteMap(route, trustOsrm: trustOsrm);

    ScoredRoute? rec;
    for (final r in route.routes) {
      if (r.recommended) {
        rec = r;
        break;
      }
    }
    rec ??= route.routes.isNotEmpty ? route.routes.first : null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 220,
              child: !_mapReady
                  ? const ColoredBox(
                      color: AppColors.surfaceContainer,
                      child: Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : FlutterMap(
                      options: MapOptions(
                        initialCameraFit: CameraFit.bounds(
                          bounds: bounds,
                          padding: const EdgeInsets.fromLTRB(28, 36, 28, 28),
                        ),
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.msc.airquality.breathe',
                        ),
                        PolylineLayer(polylines: lines),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(route.origin.lat, route.origin.lon),
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.radio_button_checked,
                                color: AppColors.secondary,
                                size: 26,
                              ),
                            ),
                            Marker(
                              point:
                                  LatLng(route.destination.lat, route.destination.lon),
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.location_on,
                                color: AppColors.error,
                                size: 32,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              color: AppColors.surfaceContainerLow,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.route, size: 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  if (!trustOsrm) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Your OSRM build does not cover this region (or returned an invalid path). '
                      'The line is a straight start→end guide. Rebuild OSRM with a regional extract that includes both points.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.tertiary,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                  if (rec != null && trustOsrm) ...[
                    const SizedBox(height: 6),
                    Text(
                      route.aqiOptimizationEnabled
                          ? 'Highlighted route is recommended for lower mean AQI along the drive '
                              '(${_formatDriveDuration(rec.durationSeconds)}, '
                              '${(rec.distanceMeters / 1000).toStringAsFixed(1)} km'
                              '${rec.aqiAlongRoute.meanAqi != null ? ', ~${rec.aqiAlongRoute.meanAqi} mean AQI sampled' : ''}).'
                          : 'Fastest driving route '
                              '(${_formatDriveDuration(rec.durationSeconds)}, '
                              '${(rec.distanceMeters / 1000).toStringAsFixed(1)} km).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            height: 1.35,
                          ),
                    ),
                  ],
                  if (route.routes.length > 1 && trustOsrm)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${route.routes.length} options — lighter lines are alternates.',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapCard extends StatelessWidget {
  const _MapCard({
    required this.imageUrl,
    required this.radius,
    required this.label,
  });

  final String imageUrl;
  final double radius;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            SafeNetworkImage(
              uri: imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: AppColors.surfaceContainer,
                child: const Icon(Icons.image, size: 48),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.5),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              bottom: 16,
              right: 16,
              child: Row(
                children: [
                  Icon(Icons.location_on, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({
    required this.radius,
    required this.temperature,
    required this.condition,
    required this.humidity,
  });

  final double radius;
  final int temperature;
  final String condition;
  final int humidity;

  @override
  Widget build(BuildContext context) {
    final h = (humidity.clamp(0, 100)) / 100.0;
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud, color: AppColors.secondary, size: 32),
          const SizedBox(height: 12),
          Text(
            '$temperature°C',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          Text(
            condition,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'HUMIDITY',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
              ),
              Text(
                '$humidity%',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: h,
              backgroundColor: AppColors.outlineVariant.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.secondary),
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastSection extends StatelessWidget {
  const _ForecastSection({required this.timeline});

  final List<TripAirTimelineEntry> timeline;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    if (timeline.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Stay forecast',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add trip dates and a mapped destination (place ID) to see daily air quality for your stay.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Stay forecast',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Row(
              children: [
                _LegendDot(color: AppColors.primary, label: 'Good'),
                const SizedBox(width: 12),
                _LegendDot(color: AppColors.tertiary, label: 'Higher'),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: EdgeInsets.all(context.cardPadding),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < timeline.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 80 * timeline[i].progress.clamp(0.05, 1.0),
                        decoration: BoxDecoration(
                          color: (timeline[i].isGood
                                  ? AppColors.primaryContainer
                                  : AppColors.tertiaryContainer)
                              .withValues(alpha: 0.6),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        timeline[i].label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontSize: 9,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _GuidanceSection extends StatelessWidget {
  const _GuidanceSection({
    required this.title,
    required this.items,
  });

  final String title;
  final List<TripGuidanceItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 16),
        ...items.map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _HealthCard(
              icon: _tripGuidanceIcon(e.iconKey),
              title: e.title,
              iconColor: AppColors.primary,
              description: e.description,
              radius: context.cardRadius * 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({
    required this.icon,
    required this.title,
    required this.iconColor,
    required this.description,
    required this.radius,
  });

  final IconData icon;
  final String title;
  final Color iconColor;
  final String description;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        height: 1.5,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
