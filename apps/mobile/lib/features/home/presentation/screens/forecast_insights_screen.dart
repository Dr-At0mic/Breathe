import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../../../data/models/air_quality_current.dart';
import '../../../../data/models/air_quality_daily_forecast.dart';
import '../../../../data/models/air_quality_hourly_forecast.dart';
import '../../../../data/models/air_quality_peaks.dart';
import '../../../../data/models/air_quality_recommendations.dart';
import '../../../../data/models/air_quality_params.dart';
import '../../../../data/models/air_quality_regional_comparison.dart';
import '../../../../data/repositories/air_quality_repository.dart';
import '../../../profile/presentation/screens/notifications_inbox_screen.dart';

/// Full-screen forecast insights: hero + trends from [aqi] / hourly / daily;
/// peak + regional from `GET .../forecast-extras` (or preloaded from home-bundle).
class ForecastInsightsScreen extends StatefulWidget {
  const ForecastInsightsScreen({
    super.key,
    required this.aqi,
    required this.locationParams,
    this.hourly,
    this.daily,
    this.recommendations,
    this.initialRegional,
    this.initialPeaks,
  });

  final AirQualityCurrent aqi;
  final AirQualityParams locationParams;
  final AirQualityHourlyForecast? hourly;
  final AirQualityDailyForecast? daily;
  final AirQualityRecommendations? recommendations;
  final RegionalComparisonResponse? initialRegional;
  final PeakPollutionResponse? initialPeaks;

  @override
  State<ForecastInsightsScreen> createState() => _ForecastInsightsScreenState();
}

class _ForecastInsightsScreenState extends State<ForecastInsightsScreen> {
  bool _sevenDay = true;

  RegionalComparisonResponse? _regional;
  PeakPollutionResponse? _peaks;
  bool _extrasLoaded = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _regional = widget.initialRegional;
    _peaks = widget.initialPeaks;
    final preloaded =
        widget.initialRegional != null || widget.initialPeaks != null;
    if (preloaded) _extrasLoaded = true;
    _loadInsightsExtras();
    _refreshTimer = Timer.periodic(ApiConfig.backgroundRefreshInterval, (_) {
      if (mounted) _loadInsightsExtras();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadInsightsExtras() async {
    final repo = sl<AirQualityRepository>();
    final params = widget.locationParams;
    try {
      final pair = await repo.getForecastExtras(params);
      if (!mounted) return;
      setState(() {
        _regional = pair.regional ?? _regional;
        _peaks = pair.peaks ?? _peaks;
        _extrasLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _extrasLoaded = true);
    }
  }

  static const _fallbackWeekHeights = [
    0.40, 0.35, 0.55, 0.75, 0.60, 0.45, 0.30,
  ];
  static const _fallbackWeekLabels = [
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
  ];
  static const _fallbackHourHeights = [
    0.55, 0.85, 0.45, 0.35, 0.40, 0.50, 0.70,
  ];
  static const _fallbackHourLabels = [
    '6a', '8a', '10a', '12p', '2p', '4p', '6p',
  ];

  List<ForecastDay> get _dailySlice {
    final d = widget.daily?.days ?? const <ForecastDay>[];
    if (d.length <= 7) return d;
    return d.sublist(0, 7);
  }

  List<double> _sevenDayHeights() {
    final days = _dailySlice;
    if (days.length >= 2) {
      return days.map((e) => e.progressValue.clamp(0.12, 1.0)).toList();
    }
    return _fallbackWeekHeights;
  }

  List<String> _sevenDayLabels() {
    final days = _dailySlice;
    if (days.isNotEmpty) {
      return days.map((e) => e.trendShortLabel).toList();
    }
    return _fallbackWeekLabels;
  }

  List<double> _sampledHourlyHeights() {
    final slots = widget.hourly?.slots ?? const [];
    if (slots.length < 2) return _fallbackHourHeights;
    final aqis = slots.map((s) => s.aqi.toDouble()).toList();
    final maxA = aqis.reduce(math.max);
    if (maxA <= 0) return _fallbackHourHeights;
    final normalized =
        aqis.map((a) => (a / maxA).clamp(0.15, 1.0)).toList();
    if (normalized.length <= 7) return normalized;
    return List.generate(7, (i) {
      final t = i / 6;
      final idx = (t * (normalized.length - 1)).round();
      return normalized[idx];
    });
  }

  List<String> _sampledHourlyLabels() {
    final slots = widget.hourly?.slots ?? const [];
    if (slots.isEmpty) return _fallbackHourLabels;
    if (slots.length <= 7) {
      return slots
          .map((s) => s.label.isNotEmpty ? s.label : s.time)
          .toList();
    }
    return List.generate(7, (i) {
      final t = i / 6;
      final idx = (t * (slots.length - 1)).round();
      final s = slots[idx];
      return s.label.isNotEmpty ? s.label : s.time;
    });
  }

  @override
  Widget build(BuildContext context) {
    final aqi = widget.aqi;
    final showWideExtras = context.width >= 600;
    final hp = context.horizontalPadding;
    final heights = _sevenDay ? _sevenDayHeights() : _sampledHourlyHeights();
    final labels = _sevenDay ? _sevenDayLabels() : _sampledHourlyLabels();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hp, 8, hp, 0),
              sliver: SliverToBoxAdapter(
                child: _InsightsAppBar(onBack: () => Navigator.of(context).pop()),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hp, 24, hp, 32),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 896),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeroSummaryCard(
                          aqi: aqi,
                          showSidePanel: showWideExtras,
                        ),
                        const SizedBox(height: 32),
                        LayoutBuilder(
                          builder: (context, c) {
                            final wide = c.maxWidth >= 600;
                            if (!wide) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _PollutionTrendsCard(
                                    sevenDay: _sevenDay,
                                    onToggle24h: () => setState(() => _sevenDay = false),
                                    onToggle7d: () => setState(() => _sevenDay = true),
                                    heights: heights,
                                    labels: labels,
                                  ),
                                  const SizedBox(height: 24),
                                  _PeakDensityCard(
                                    peaks: _peaks,
                                    loaded: _extrasLoaded,
                                  ),
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 8,
                                  child: _PollutionTrendsCard(
                                    sevenDay: _sevenDay,
                                    onToggle24h: () => setState(() => _sevenDay = false),
                                    onToggle7d: () => setState(() => _sevenDay = true),
                                    heights: heights,
                                    labels: labels,
                                  ),
                                ),
                                const SizedBox(width: 24),
                                Expanded(
                                  flex: 4,
                                  child: _PeakDensityCard(
                                    peaks: _peaks,
                                    loaded: _extrasLoaded,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 32),
                        _RegionalComparisonSection(
                          aqi: aqi,
                          regional: _regional,
                          loaded: _extrasLoaded,
                        ),
                        const SizedBox(height: 32),
                        _HealthGuidanceSection(
                          aqi: aqi,
                          recommendations: widget.recommendations,
                        ),
                        SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightsAppBar extends StatelessWidget {
  const _InsightsAppBar({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
          color: AppColors.primary,
          style: IconButton.styleFrom(
            foregroundColor: AppColors.primary,
          ),
        ),
        Expanded(
          child: Text(
            'Forecast Insights',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  letterSpacing: -0.5,
                ),
          ),
        ),
        IconButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsInboxScreen()),
            );
          },
          icon: const Icon(Icons.more_vert_rounded),
          color: AppColors.onSurface,
        ),
      ],
    );
  }
}

class _HeroSummaryCard extends StatelessWidget {
  const _HeroSummaryCard({
    required this.aqi,
    required this.showSidePanel,
  });

  final AirQualityCurrent aqi;
  final bool showSidePanel;

  @override
  Widget build(BuildContext context) {
    final subtitle = _titleCaseLevel(aqi.aqiLevel);
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primary,
                  AppColors.primaryContainer,
                ],
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.onPrimary.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Live Monitoring',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.onPrimary,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                fontSize: 10,
                              ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${aqi.aqi} AQI',
                        style: Theme.of(context).textTheme.displayMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.onPrimary,
                              letterSpacing: -1,
                              fontSize: 48,
                            ),
                      ),
                      Text(
                        '$subtitle Air Quality',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.onPrimary,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        aqi.displayNarrative,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.onPrimary.withValues(alpha: 0.88),
                              height: 1.45,
                            ),
                      ),
                    ],
                  ),
                ),
                if (showSidePanel) ...[
                  const SizedBox(width: 24),
                  SizedBox(
                    width: 200,
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.cloud_done_rounded,
                              size: 56,
                              color: AppColors.onPrimary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Breathe Easy',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.onPrimary,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Text(
                                'PM2.5 is within healthy limits',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: AppColors.onPrimary.withValues(alpha: 0.75),
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            right: -60,
            top: -60,
            child: IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF12661E).withValues(alpha: 0.2),
                ),
              ),
            ),
          ),
          Positioned(
            left: -30,
            bottom: -30,
            child: IgnorePointer(
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryContainer.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _titleCaseLevel(String level) {
  if (level.isEmpty) return 'Unknown';
  return level[0].toUpperCase() + level.substring(1).toLowerCase();
}

class _PollutionTrendsCard extends StatelessWidget {
  const _PollutionTrendsCard({
    required this.sevenDay,
    required this.onToggle24h,
    required this.onToggle7d,
    required this.heights,
    required this.labels,
  });

  final bool sevenDay;
  final VoidCallback onToggle24h;
  final VoidCallback onToggle7d;
  final List<double> heights;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.onSurface.withValues(alpha: 0.06),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pollution Trends',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PM2.5 / CO2 Analysis',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ChipToggle(
                    label: '24h',
                    selected: !sevenDay,
                    onTap: onToggle24h,
                  ),
                  const SizedBox(width: 8),
                  _ChipToggle(
                    label: '7 Days',
                    selected: sevenDay,
                    onTap: onToggle7d,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 200,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(
                      4,
                      (_) => Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.onSurface.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(heights.length, (i) {
                    final h = heights[i];
                    final isPeak = h == heights.reduce((a, b) => a > b ? a : b);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: math.max(8.0, 200 * h),
                          decoration: BoxDecoration(
                            color: isPeak
                                ? AppColors.primary
                                : AppColors.primaryContainer
                                    .withValues(alpha: 0.35 + (i % 3) * 0.1),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: labels
                .map(
                  (e) => Text(
                    e,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          letterSpacing: 0.5,
                        ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _ChipToggle extends StatelessWidget {
  const _ChipToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? AppColors.onPrimary : AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
      ),
    );
  }
}

PeakWindow? _matchPeakWindow(List<PeakWindow> windows, String idFragment) {
  final f = idFragment.toLowerCase();
  for (final w in windows) {
    if (w.id.toLowerCase().contains(f)) return w;
  }
  return null;
}

class _PeakDensityCard extends StatelessWidget {
  const _PeakDensityCard({
    required this.loaded,
    this.peaks,
  });

  final bool loaded;
  final PeakPollutionResponse? peaks;

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
        ),
        child: const SizedBox(
          height: 220,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final windows = peaks?.windows ?? const <PeakWindow>[];
    final morning = _matchPeakWindow(windows, 'morning') ??
        (windows.isNotEmpty ? windows[0] : null);
    final midday = _matchPeakWindow(windows, 'midday') ??
        (windows.length > 1 ? windows[1] : null);
    final evening = _matchPeakWindow(windows, 'evening') ??
        (windows.length > 2 ? windows[2] : null);

    String timeOrDash(PeakWindow? w) {
      if (w == null || w.typicalLocalTime.isEmpty) return '—';
      return w.typicalLocalTime;
    }

    final mergedNotes = windows
        .map((w) => w.note.trim())
        .where((n) => n.isNotEmpty)
        .join('\n\n');
    final footerText = mergedNotes.isNotEmpty
        ? mergedNotes
        : 'Bands use aggregated hourly forecast windows (not multi-year climatology).';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Peak Density',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Forecast-window pollution bands',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 24),
          _PeakRow(
            label: morning?.label ?? 'Morning rush',
            time: timeOrDash(morning),
            fraction: morning?.relativeIntensity.clamp(0.05, 1.0) ?? 0.85,
            color: AppColors.error,
          ),
          const SizedBox(height: 16),
          _PeakRow(
            label: midday?.label ?? 'Midday',
            time: timeOrDash(midday),
            fraction: midday?.relativeIntensity.clamp(0.05, 1.0) ?? 0.20,
            color: AppColors.primary,
          ),
          const SizedBox(height: 16),
          _PeakRow(
            label: evening?.label ?? 'Evening rush',
            time: timeOrDash(evening),
            fraction: evening?.relativeIntensity.clamp(0.05, 1.0) ?? 0.60,
            color: AppColors.tertiary,
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.15),
              ),
            ),
            child: Text(
              footerText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeakRow extends StatelessWidget {
  const _PeakRow({
    required this.label,
    required this.time,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String time;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    fontSize: 10,
                  ),
            ),
            Text(
              time,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    fontSize: 10,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 10,
            backgroundColor: AppColors.surfaceContainerHigh,
            color: color,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      ],
    );
  }
}

class _RegionalComparisonSection extends StatelessWidget {
  const _RegionalComparisonSection({
    required this.aqi,
    required this.loaded,
    this.regional,
  });

  final AirQualityCurrent aqi;
  final bool loaded;
  final RegionalComparisonResponse? regional;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Regional Comparison',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Live Map',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!loaded)
          const SizedBox(
            height: 140,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (regional != null)
          _RegionalComparisonFromApi(data: regional!)
        else
          LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth >= 600) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _YourRegionCard(aqi: aqi)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _PeerRegionCardPlaceholder(),
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  _YourRegionCard(aqi: aqi),
                  const SizedBox(height: 16),
                  _PeerRegionCardPlaceholder(),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _RegionalComparisonFromApi extends StatelessWidget {
  const _RegionalComparisonFromApi({required this.data});

  final RegionalComparisonResponse data;

  @override
  Widget build(BuildContext context) {
    final ref = data.reference;
    final peers = data.peers;
    final firstPeer = peers.isNotEmpty ? peers.first : null;

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 600;
        final refCard = _RegionalReferenceCard(reference: ref);
        final peerCard = firstPeer != null
            ? _RegionalPeerCard(peer: firstPeer)
            : null;

        if (wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: refCard),
                  if (peerCard != null) ...[
                    const SizedBox(width: 16),
                    Expanded(child: peerCard),
                  ],
                ],
              ),
              if (peers.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    children: [
                      for (var i = 1; i < peers.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _RegionalPeerCard(peer: peers[i]),
                        ),
                    ],
                  ),
                ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            refCard,
            if (peerCard != null) ...[
              const SizedBox(height: 16),
              peerCard,
            ],
            if (peers.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  children: [
                    for (var i = 1; i < peers.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _RegionalPeerCard(peer: peers[i]),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RegionalReferenceCard extends StatelessWidget {
  const _RegionalReferenceCard({required this.reference});

  final RegionalReference reference;

  @override
  Widget build(BuildContext context) {
    final level = reference.aqiLevel;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0x1A1C6D25),
            ),
            child: const Icon(Icons.my_location_rounded,
                color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR LOCATION',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                ),
                Text(
                  reference.label.isNotEmpty
                      ? reference.label
                      : 'Current position',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${reference.aqi}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                    ),
              ),
              Text(
                level.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.primaryDim,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RegionalPeerCard extends StatelessWidget {
  const _RegionalPeerCard({required this.peer});

  final RegionalPeer peer;

  @override
  Widget build(BuildContext context) {
    final km = peer.distanceKm;
    final subtitle = km > 0
        ? '${km.toStringAsFixed(km >= 10 ? 0 : 1)} km away'
        : 'Nearby area';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.tertiary.withValues(alpha: 0.12),
            ),
            child:
                const Icon(Icons.near_me_rounded, color: AppColors.tertiary, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PEER AREA',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                ),
                Text(
                  peer.label.isNotEmpty ? peer.label : subtitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (peer.label.isNotEmpty && km > 0)
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${peer.aqi}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.tertiary,
                    ),
              ),
              Text(
                peer.aqiLevel.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.tertiary,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YourRegionCard extends StatelessWidget {
  const _YourRegionCard({required this.aqi});

  final AirQualityCurrent aqi;

  @override
  Widget build(BuildContext context) {
    final level = aqi.aqiLevel;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0x1A1C6D25),
            ),
            child: const Icon(Icons.my_location_rounded, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR LOCATION',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                ),
                Text(
                  'Central District',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${aqi.aqi}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                    ),
              ),
              Text(
                level.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.primaryDim,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shown only when regional-comparison API fails (offline / error).
class _PeerRegionCardPlaceholder extends StatelessWidget {
  const _PeerRegionCardPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.tertiary.withValues(alpha: 0.12),
            ),
            child: const Icon(Icons.near_me_rounded,
                color: AppColors.tertiary, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PEER AREAS',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                ),
                Text(
                  'No comparison data',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Text(
                  'Check connection or try again later.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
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

class _HealthGuidanceSection extends StatelessWidget {
  const _HealthGuidanceSection({
    required this.aqi,
    this.recommendations,
  });

  final AirQualityCurrent aqi;
  final AirQualityRecommendations? recommendations;

  static const _defaultImageUrl =
      'https://lh3.googleusercontent.com/aida-public/AB6AXuDDTmjZxP7E_S2eZKQjU0bnO0KYLAyHZ07AMcw5xTMVcSFcGCt-7SNqJzSzbr2jRY5ZYcxCFTY4-veuzP3yLVO6GrpjAJOIVp_RaO2qW4Hcgb3sruOGIJ12QWfNdOS6bkpCS4OrbnEF2rOaKbDSXIeFIGSKnmU7amWsH_rwBXL3iESCcfV91oQLnu_7xGHBRvjlJH96UXAnAb6M9p9ijpkZG7DVg-_vH9rtcihQK8NJPQcrW_-IQsr7T4DBhveqHsasS9VX1KF8YHI';

  String get _body {
    final rec = recommendations?.body?.trim();
    if (rec != null && rec.isNotEmpty) return rec;
    final summary = aqi.insights?.summary?.trim();
    if (summary != null && summary.isNotEmpty) return summary;
    return 'Based on recent readings, air quality should stay in the '
        '${aqi.aqiLevel} range for the next few hours.';
  }

  String get _imageUrl {
    final u = recommendations?.imageUrl?.trim();
    if (u != null && u.isNotEmpty) return u;
    return _defaultImageUrl;
  }

  @override
  Widget build(BuildContext context) {
    final items = recommendations?.items ?? const <RecommendationItem>[];

    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(40),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final row = c.maxWidth >= 600;
          if (!row) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: SafeNetworkImage(
                      uri: _imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => ColoredBox(
                        color: AppColors.surfaceContainer,
                        child: Icon(Icons.self_improvement_rounded,
                            size: 64, color: AppColors.outline),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                _HealthCopy(
                  body: _body,
                  tipItems: items,
                  personalization: recommendations?.personalization,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: SizedBox(
                    height: 192,
                    child: SafeNetworkImage(
                      uri: _imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => ColoredBox(
                        color: AppColors.surfaceContainer,
                        child: Icon(Icons.self_improvement_rounded,
                            size: 64, color: AppColors.outline),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 32),
              Expanded(
                flex: 8,
                child: _HealthCopy(
                  body: _body,
                  tipItems: items,
                  personalization: recommendations?.personalization,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HealthCopy extends StatelessWidget {
  const _HealthCopy({
    required this.body,
    this.tipItems = const [],
    this.personalization,
  });

  final String body;
  final List<RecommendationItem> tipItems;
  final RecommendationsPersonalization? personalization;

  @override
  Widget build(BuildContext context) {
    final first = tipItems.isNotEmpty ? tipItems[0] : null;
    final second = tipItems.length > 1 ? tipItems[1] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Health Guidance',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        if (personalization?.applied == true) ...[
          const SizedBox(height: 6),
          Text(
            (personalization?.source?.trim().isNotEmpty ?? false)
                ? personalization!.source!.trim()
                : 'Tips include items matched to your health profile.',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          body,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
                height: 1.5,
              ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _GuidanceChip(
              icon: Icons.directions_run_rounded,
              iconColor: AppColors.primary,
              title: (first?.title?.trim().isNotEmpty ?? false)
                  ? first!.title!.trim()
                  : 'Best Workout Time',
              subtitle: (first?.description?.trim().isNotEmpty ?? false)
                  ? first!.description!.trim()
                  : 'Now until 4:00 PM',
            ),
            _GuidanceChip(
              icon: Icons.window_rounded,
              iconColor: AppColors.secondary,
              title: (second?.title?.trim().isNotEmpty ?? false)
                  ? second!.title!.trim()
                  : 'Ventilation',
              subtitle: (second?.description?.trim().isNotEmpty ?? false)
                  ? second!.description!.trim()
                  : 'Safe to open windows',
            ),
          ],
        ),
      ],
    );
  }
}

class _GuidanceChip extends StatelessWidget {
  const _GuidanceChip({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                  softWrap: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
