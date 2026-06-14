import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/location/client_geo_context.dart';
import '../../../../core/location/session_location_bootstrap.dart';
import '../../../../core/refresh/active_tab_refresh_bus.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_top_nav.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../../../data/models/air_quality_current.dart';
import '../../../../data/models/air_quality_hourly_forecast.dart';
import '../../../../data/models/air_quality_recommendations.dart';
import '../../../../data/models/home_air_data.dart';
import '../../../../data/repositories/air_quality_repository.dart';
import '../../../../data/repositories/location_repository.dart';
import '../../../profile/presentation/screens/notifications_inbox_screen.dart';
import 'air_quality_metrics_detail_screen.dart';
import 'forecast_insights_screen.dart';

/// Same line shown under the AQI gauge — used to avoid repeating it in the health card.
String _aqiSummaryLine(String? homeSummaryUnderAqi, AirQualityCurrent aqi) {
  final s = homeSummaryUnderAqi?.trim();
  if (s != null && s.isNotEmpty) return s;
  return aqi.displayNarrative;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeAirData? _data;
  Object? _loadError;
  bool _initialLoad = true;
  /// Shown under the spinner on first load so HOME does not feel hung.
  String _loadingStatus = 'Preparing…';
  late void Function() _refreshListener;

  @override
  void initState() {
    super.initState();
    _refreshListener = () {
      if (!mounted) return;
      _loadHome(silent: true);
    };
    sl<ActiveTabRefreshBus>().tickFor(0).addListener(_refreshListener);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _loadHome(silent: false);
    });
  }

  @override
  void dispose() {
    sl<ActiveTabRefreshBus>().tickFor(0).removeListener(_refreshListener);
    super.dispose();
  }

  Future<void> _loadHome({required bool silent}) async {
    if (!silent && _data == null) {
      setState(() {
        _initialLoad = true;
        _loadError = null;
        _loadingStatus = 'Updating location…';
      });
    }

    try {
      final geo = sl<ClientGeoContext>();
      if (!silent) {
        await SessionLocationBootstrap.ensureInitialized(context);
        if (!mounted) return;
        setState(() {
          _loadingStatus = 'Loading weather & air quality…';
        });
      } else {
        await geo.refreshFromDeviceGps();
      }

      final loadHomeFuture =
          sl<AirQualityRepository>().loadHome(geo.airQualityParams());

      try {
        await geo
            .syncLabelFromBackend(sl<LocationRepository>())
            .timeout(const Duration(seconds: 12));
      } on Object {
        /* Nominatim / network — still load AQI with coords */
      }
      final result = await loadHomeFuture;
      if (!mounted) return;
      setState(() {
        _data = result;
        _loadError = null;
        _initialLoad = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initialLoad = false;
        if (!silent || _data == null) {
          _loadError = e;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_initialLoad && _data == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.primary),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Text(
                    _loadingStatus,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_loadError != null && _data == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: _buildErrorState(context, _loadError),
        ),
      );
    }

    final data = _data!;
    final aqi = data.current;
    final aqiSummaryLine = _aqiSummaryLine(data.homeSummaryUnderAqi, aqi);
    final geo = sl<ClientGeoContext>();
    final locParams = geo.airQualityParams();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: CustomScrollView(
          slivers: [
            ListenableBuilder(
              listenable: geo,
              builder: (context, _) => AppTopNav(
                location: geo.displayLabel,
                onNotificationsTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const NotificationsInboxScreen()),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: context.horizontalPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.verticalSpacing * 1.2),
                    _AqiGaugeSection(
                      aqi: aqi,
                      summaryUnderAqi: data.homeSummaryUnderAqi,
                    ),
                    SizedBox(height: context.verticalSpacing * 1.2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'KEY METRICS',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: AppColors.onSurfaceVariant,
                                      letterSpacing: 0.15,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              Text(
                                'At a glance',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => AirQualityMetricsDetailScreen(
                                  current: aqi,
                                ),
                              ),
                            );
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('View details'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _MetricsGrid(aqi: aqi),
                    SizedBox(height: context.verticalSpacing * 1.2),
                    _ForecastSection(
                      slots: data.hourly.slots,
                      onFullDetails: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ForecastInsightsScreen(
                              aqi: aqi,
                              locationParams: locParams,
                              hourly: data.hourly,
                              daily: data.daily,
                              recommendations: data.recommendations,
                              initialRegional: data.regionalComparison,
                              initialPeaks: data.peaks,
                            ),
                          ),
                        );
                      },
                    ),
                    SizedBox(height: context.verticalSpacing * 1.2),
                    _HealthRecommendationCard(
                      recommendations: data.recommendations,
                      fallbackTitle: aqi.aqiLevel,
                      fallbackBody: aqi.displayNarrative,
                      aqiSummaryLine: aqiSummaryLine,
                    ),
                    SizedBox(height: context.bottomNavBarPadding),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, Object? error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 64, color: AppColors.outline),
            const SizedBox(height: 16),
            Text(
              'Could not load air quality data',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              error?.toString() ?? 'Unknown error',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => _loadHome(silent: false),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AqiGaugeSection extends StatelessWidget {
  const _AqiGaugeSection({
    required this.aqi,
    this.summaryUnderAqi,
  });

  final AirQualityCurrent aqi;
  final String? summaryUnderAqi;

  String get _summaryLine {
    final s = summaryUnderAqi?.trim();
    if (s != null && s.isNotEmpty) return s;
    return aqi.displayNarrative;
  }

  @override
  Widget build(BuildContext context) {
    final gaugeSize = Responsive.scale(context.width, 220, 280);
    final value = aqi.aqi.clamp(0, 300).toDouble();
    return Column(
      children: [
        SizedBox(
          width: gaugeSize,
          height: gaugeSize,
          child: CustomPaint(
            painter: _AqiGaugePainter(value: value, maxValue: 100),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CURRENT AQI',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                          letterSpacing: 1.2,
                        ),
                  ),
                  Text(
                    '${aqi.aqi}',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontSize: Responsive.scale(context.width, 64, 88),
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      aqi.aqiLevel,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppColors.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: context.verticalSpacing),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            _summaryLine,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.onSurface,
                  height: 1.5,
                ),
          ),
        ),
        if (aqi.insights?.source == 'aura_off') ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Aura Insight is off — showing standard guidance only.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ],
    );
  }
}

class _AqiGaugePainter extends CustomPainter {
  _AqiGaugePainter({required this.value, this.maxValue = 100});

  final double value;
  final double maxValue;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;
    const strokeWidth = 4.0;
    const trackWidth = 2.0;

    final trackPaint = Paint()
      ..color = AppColors.tertiaryContainer.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = trackWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final progressPaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    const sweepAngle = 270 * (3.14159 / 180);
    const startAngle = -90 * (3.14159 / 180);
    final progressSweep = sweepAngle * (value / maxValue);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      progressSweep,
      false,
      progressPaint,
    );

    final dotAngle = startAngle + progressSweep;
    final dotOffset = Offset(
      center.dx + radius * math.cos(dotAngle),
      center.dy + radius * math.sin(dotAngle),
    );
    canvas.drawCircle(dotOffset, 4, Paint()..color = AppColors.primary);
  }

  @override
  bool shouldRepaint(covariant _AqiGaugePainter oldDelegate) =>
      oldDelegate.value != value;
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.aqi});

  final AirQualityCurrent aqi;

  static String _formatMetric(AirQualityMetric? m) {
    if (m == null) return '—';
    final u = m.unit ?? '';
    return '${m.value} $u'.trim();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = context.width >= 400 || context.isTablet;
    final crossAxisCount = isWide ? 4 : 2;
    final horizontalPadding = context.horizontalPadding * 2;
    final cellWidth = (context.width - horizontalPadding - 12) / crossAxisCount;
    final aspectRatio = isWide ? 0.95 : (cellWidth / 100).clamp(1.0, 1.15);
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: crossAxisCount,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: aspectRatio,
      children: [
        _MetricCard(
          icon: Icons.air,
          label: 'PM 2.5',
          value: _formatMetric(aqi.metrics['pm25'] ?? aqi.metrics['PM2.5']),
        ),
        _MetricCard(
          icon: Icons.water_drop_outlined,
          label: 'HUMIDITY',
          value: _formatMetric(aqi.metrics['humidity']),
        ),
        _MetricCard(
          icon: Icons.thermostat,
          label: 'TEMP',
          value: _formatMetric(aqi.metrics['temperature'] ?? aqi.metrics['temp']),
        ),
        _MetricCard(
          icon: Icons.cloud_outlined,
          label: 'CO2',
          value: _formatMetric(aqi.metrics['co2']),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 0.6;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 0.7),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.tertiary, size: 20),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  letterSpacing: 0.8,
                  fontSize: 10,
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastSection extends StatelessWidget {
  const _ForecastSection({
    required this.slots,
    required this.onFullDetails,
  });

  final List<ForecastHourlySlot> slots;
  final VoidCallback onFullDetails;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FORECAST',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        letterSpacing: 0.15,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Text(
                  '24-Hour Outlook',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
            TextButton(
              onPressed: onFullDetails,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Full Details'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (slots.isEmpty)
          Text(
            'Hourly forecast is unavailable. Pull to refresh when the API is ready.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
          )
        else
          SizedBox(
            height: 155,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              itemCount: slots.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final s = slots[index];
                return _ForecastCard(
                  time: s.label.isNotEmpty ? s.label : s.time,
                  barHeights: s.barHeights,
                  aqi: s.aqi,
                  useTertiary: s.useTertiary,
                );
              },
            ),
          ),
      ],
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({
    required this.time,
    required this.barHeights,
    required this.aqi,
    this.useTertiary = false,
  });

  final String time;
  final List<double> barHeights;
  final int aqi;
  final bool useTertiary;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 0.6;
    final barColor = useTertiary ? AppColors.tertiary : AppColors.primary;
    final barColorLight =
        useTertiary ? AppColors.tertiaryContainer : AppColors.primaryContainer;
    return Container(
      width: 108,
      padding: EdgeInsets.symmetric(
        horizontal: context.cardPadding * 0.6,
        vertical: context.cardPadding * 0.5,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
        border: useTertiary
            ? Border.all(color: AppColors.primary.withValues(alpha: 0.2))
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            time,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 11,
                ),
            maxLines: 1,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: barHeights.asMap().entries.map((e) {
                return Container(
                  width: 6,
                  height: 40 * e.value,
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: e.key == 1 ? barColor : barColorLight,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$aqi',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: barColor,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _HealthRecommendationCard extends StatelessWidget {
  const _HealthRecommendationCard({
    this.recommendations,
    required this.fallbackTitle,
    required this.fallbackBody,
    required this.aqiSummaryLine,
  });

  final AirQualityRecommendations? recommendations;
  final String fallbackTitle;
  final String fallbackBody;
  /// Narrative already shown under the gauge; title/body must not repeat it.
  final String aqiSummaryLine;

  static String _normCopy(String s) =>
      s.trim().replaceAll(RegExp(r'\s+'), ' ');

  static bool _sameCopy(String a, String b) =>
      _normCopy(a).isNotEmpty && _normCopy(a) == _normCopy(b);

  static const _fallbackImageUrl =
      'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=800&q=80';

  String get _sectionLabel {
    final s = recommendations?.structured?.sectionLabel?.trim();
    if (s != null && s.isNotEmpty) return s;
    return 'HEALTH RECOMMENDATION';
  }

  String get _title {
    final h = recommendations?.structured?.header?.trim();
    if (h != null && h.isNotEmpty) {
      if (_sameCopy(h, aqiSummaryLine)) {
        return 'Air quality: $fallbackTitle';
      }
      return h;
    }
    if (recommendations?.title?.trim().isNotEmpty ?? false) {
      final t = recommendations!.title!.trim();
      if (_sameCopy(t, aqiSummaryLine)) {
        return 'Air quality: $fallbackTitle';
      }
      return t;
    }
    return 'Air quality: $fallbackTitle';
  }

  String get _body {
    final c = recommendations?.structured?.content?.trim();
    late final String candidate;
    if (c != null && c.isNotEmpty) {
      candidate = c;
    } else if (recommendations?.body?.trim().isNotEmpty ?? false) {
      candidate = recommendations!.body!.trim();
    } else {
      candidate = fallbackBody;
    }
    if (_sameCopy(candidate, aqiSummaryLine)) return '';
    if (_sameCopy(candidate, _title)) return '';
    return candidate;
  }

  String get _imageUrl =>
      (recommendations?.imageUrl?.trim().isNotEmpty ?? false)
          ? recommendations!.imageUrl!.trim()
          : _fallbackImageUrl;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.2;
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.1),
        ),
      ),
      child: context.isTablet
          ? _buildTabletLayout(context, radius)
          : _buildMobileLayout(context, radius),
    );
  }

  Widget _buildMobileLayout(BuildContext context, double radius) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(radius * 0.7),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: SafeNetworkImage(
              uri: _imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: AppColors.surfaceContainer,
                child: const Icon(Icons.image_not_supported, size: 48),
              ),
            ),
          ),
        ),
        SizedBox(height: context.cardPadding),
        ..._healthCardContent(context),
      ],
    );
  }

  Widget _buildTabletLayout(BuildContext context, double radius) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius * 0.7),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: SafeNetworkImage(
                uri: _imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: AppColors.surfaceContainer,
                  child: const Icon(Icons.image_not_supported, size: 48),
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: context.cardPadding),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _healthCardContent(context),
          ),
        ),
      ],
    );
  }

  List<Widget> _healthCardContent(BuildContext context) {
    return [
      Text(
        _sectionLabel,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
      ),
      const SizedBox(height: 8),
      Text(
        _title,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
      if (_body.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          _body,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
                height: 1.6,
              ),
        ),
      ],
      if (recommendations?.structured?.items.isNotEmpty ?? false) ...[
        const SizedBox(height: 16),
        for (final it in recommendations!.structured!.items) ...[
          if ((it.header?.trim().isNotEmpty ?? false) ||
              (it.content?.trim().isNotEmpty ?? false)) ...[
            if (it.header?.trim().isNotEmpty ?? false)
              Text(
                it.header!.trim(),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            if ((it.header?.trim().isNotEmpty ?? false) &&
                (it.content?.trim().isNotEmpty ?? false))
              const SizedBox(height: 6),
            if (it.content?.trim().isNotEmpty ?? false)
              Text(
                it.content!.trim(),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      height: 1.5,
                    ),
              ),
            const SizedBox(height: 12),
          ],
        ],
      ],
      if (recommendations?.personalization?.applied == true) ...[
        const SizedBox(height: 10),
        Text(
          'Includes tips matched to your health profile.',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    ];
  }
}
