import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../../../data/models/archive_models.dart';
import '../../../../data/repositories/archive_repository.dart';

String tripLogAqiLabel(int aqi) {
  if (aqi <= 50) return 'EXCELLENT';
  if (aqi <= 100) return 'MODERATE';
  if (aqi <= 150) return 'UNHEALTHY';
  return 'HAZARDOUS';
}

String tripLogEcoScoreLabel(int score) {
  final s = score.clamp(0, 100);
  if (s >= 80) return 'Excellent';
  if (s >= 60) return 'Good';
  if (s >= 40) return 'Fair';
  return 'Room to improve';
}

/// Trip log backed by `GET /archive/journeys/:id`.
class TripLogDetailsScreen extends StatefulWidget {
  const TripLogDetailsScreen({
    super.key,
    required this.journeyId,
  });

  final String journeyId;

  @override
  State<TripLogDetailsScreen> createState() => _TripLogDetailsScreenState();
}

class _TripLogDetailsScreenState extends State<TripLogDetailsScreen> {
  ArchiveJourneyDetail? _detail;
  Object? _error;
  bool _loading = true;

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
      final d = await sl<ArchiveRepository>().getJourneyDetail(widget.journeyId);
      if (!mounted) return;
      setState(() {
        _detail = d;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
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
                    : CustomScrollView(
                        slivers: [
                          _buildAppBar(context, _detail!.location),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.horizontalPadding,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SizedBox(height: context.verticalSpacing),
                                  _TripHeader(
                                    title: _detail!.tripTitle,
                                    dates: _detail!.dates,
                                    location: _detail!.location,
                                  ),
                                  SizedBox(height: context.verticalSpacing * 1.25),
                                  _EcoGaugeSection(
                                    ecoScore: _detail!.ecoScore,
                                    distanceKm: _detail!.distanceKm,
                                  ),
                                  SizedBox(height: context.verticalSpacing),
                                  _AqiAndHealthSection(
                                    radius: context.cardRadius,
                                    aqi: _detail!.aqi,
                                    respiratoryInsight: _detail!.respiratoryInsight,
                                    healthImpacts: _detail!.healthImpacts,
                                  ),
                                  SizedBox(height: context.verticalSpacing),
                                  if (_detail!.pollutantExposure.isNotEmpty)
                                    _PollutantSectionDynamic(
                                      radius: context.cardRadius,
                                      rows: _detail!.pollutantExposure,
                                    )
                                  else
                                    _PollutantPlaceholder(radius: context.cardRadius),
                                  SizedBox(height: context.verticalSpacing),
                                  if (_detail!.keyLocations.isNotEmpty)
                                    _KeyLocationsSectionDynamic(
                                      radius: context.cardRadius,
                                      locations: _detail!.keyLocations,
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

  Widget _buildAppBar(BuildContext context, String locationLabel) {
    return SliverAppBar(
      floating: true,
      backgroundColor: AppColors.background.withValues(alpha: 0.9),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        onPressed: () => Navigator.pop(context),
        icon: Icon(Icons.arrow_back, color: AppColors.primary),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Breathe',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
          ),
          const SizedBox(width: 8),
          Text(
            _journeyNavLabel(locationLabel),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
          ),
        ],
      ),
      centerTitle: true,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.primaryContainer,
            child: Icon(Icons.person, color: AppColors.primary, size: 20),
          ),
        ),
      ],
    );
  }

  String _journeyNavLabel(String loc) {
    if (loc.toLowerCase().contains('kyoto')) return 'KYOTO JOURNEY';
    if (loc.toLowerCase().contains('london')) return 'LONDON JOURNEY';
    return 'TRIP LOG';
  }
}

class _TripHeader extends StatelessWidget {
  const _TripHeader({
    required this.title,
    required this.dates,
    required this.location,
  });

  final String title;
  final String dates;
  final String location;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onSurface,
              ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.calendar_today,
                size: 16,
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                dates,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
        if (location.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.place_outlined,
                  size: 16,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  location,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Same arc gauge pattern as [home_screen] `_AqiGaugeSection`, for 0–100 eco score.
class _EcoGaugeSection extends StatelessWidget {
  const _EcoGaugeSection({
    required this.ecoScore,
    required this.distanceKm,
  });

  final int ecoScore;
  final double distanceKm;

  String get _caption {
    if (distanceKm > 0) {
      return '${distanceKm.toStringAsFixed(1)} km tracked · destination air snapshot saved when you completed this trip.';
    }
    return 'Air quality snapshot saved when you marked this trip complete.';
  }

  @override
  Widget build(BuildContext context) {
    final gaugeSize = Responsive.scale(context.width, 220, 280);
    final value = ecoScore.clamp(0, 100).toDouble();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: context.verticalSpacing * 1.1,
        horizontal: context.cardPadding,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(context.cardRadius * 1.2),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            width: gaugeSize,
            height: gaugeSize,
            child: CustomPaint(
              painter: _EcoGaugePainter(value: value, maxValue: 100),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'ECO SCORE',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      '$ecoScore',
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                            fontSize: Responsive.scale(context.width, 64, 88),
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            height: 1,
                          ),
                    ),
                    Text(
                      '/ 100',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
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
                        tripLogEcoScoreLabel(ecoScore),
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
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              _caption,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.onSurface,
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EcoGaugePainter extends CustomPainter {
  _EcoGaugePainter({required this.value, this.maxValue = 100});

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

    const sweepAngle = 270 * (math.pi / 180);
    const startAngle = -90 * (math.pi / 180);
    final progressSweep = sweepAngle * ((value / maxValue).clamp(0.0, 1.0));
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
  bool shouldRepaint(covariant _EcoGaugePainter oldDelegate) =>
      oldDelegate.value != value;
}

class _AqiAndHealthSection extends StatelessWidget {
  const _AqiAndHealthSection({
    required this.radius,
    required this.aqi,
    required this.respiratoryInsight,
    required this.healthImpacts,
  });

  final double radius;
  final int aqi;
  final String respiratoryInsight;
  final List<ArchiveHealthImpact> healthImpacts;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        final hasImpacts = healthImpacts.isNotEmpty;
        if (!hasImpacts) {
          return _AqiCard(
            radius: radius,
            aqi: aqi,
            insight: respiratoryInsight,
          );
        }
        return isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: _AqiCard(
                      radius: radius,
                      aqi: aqi,
                      insight: respiratoryInsight,
                    ),
                  ),
                  SizedBox(width: context.verticalSpacing),
                  Expanded(
                    child: _HealthImpactsCardDynamic(
                      radius: radius,
                      impacts: healthImpacts,
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  _AqiCard(
                    radius: radius,
                    aqi: aqi,
                    insight: respiratoryInsight,
                  ),
                  SizedBox(height: context.verticalSpacing),
                  _HealthImpactsCardDynamic(
                    radius: radius,
                    impacts: healthImpacts,
                  ),
                ],
              );
      },
    );
  }
}

class _AqiCard extends StatelessWidget {
  const _AqiCard({
    required this.radius,
    required this.aqi,
    required this.insight,
  });

  final double radius;
  final int aqi;
  final String insight;

  @override
  Widget build(BuildContext context) {
    final value = (1 - (aqi.clamp(0, 200) / 200)).clamp(0.0, 1.0);
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        children: [
          Text(
            'AVG. AIR QUALITY',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 160,
            height: 160,
            child: CustomPaint(
              painter: _CircularAqiPainter(value: value),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$aqi',
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.onSurface,
                          ),
                    ),
                    Text(
                      tripLogAqiLabel(aqi),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            insight.isNotEmpty
                ? insight
                : 'Air quality snapshot saved when you marked this trip complete.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _CircularAqiPainter extends CustomPainter {
  _CircularAqiPainter({required this.value});

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;
    final backgroundPaint = Paint()
      ..color = AppColors.surfaceContainer
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    canvas.drawCircle(center, radius, backgroundPaint);

    final progressPaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    const startAngle = -1.5708; // -90 degrees
    final sweepAngle = 2 * 3.14159 * value;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HealthImpactsCardDynamic extends StatelessWidget {
  const _HealthImpactsCardDynamic({
    required this.radius,
    required this.impacts,
  });

  final double radius;
  final List<ArchiveHealthImpact> impacts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Health Impacts',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
          ),
          SizedBox(height: context.cardPadding),
          ...impacts.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          e.label,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      Text(
                        e.value,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }
}

class _PollutantSectionDynamic extends StatelessWidget {
  const _PollutantSectionDynamic({
    required this.radius,
    required this.rows,
  });

  final double radius;
  final List<ArchivePollutantRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pollutant exposure',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
          ),
          SizedBox(height: context.cardPadding),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: 2,
            children: [
              for (var i = 0; i < rows.length; i++)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rows[i].name,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: rows[i].progress.clamp(0.0, 1.0),
                        backgroundColor: AppColors.surfaceContainer,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          i == 2 ? AppColors.tertiary : AppColors.primary,
                        ),
                        minHeight: 4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rows[i].value,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PollutantPlaceholder extends StatelessWidget {
  const _PollutantPlaceholder({required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        'Granular pollutant breakdown is not stored for this trip. The summary above reflects your AQI snapshot at completion.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _KeyLocationsSectionDynamic extends StatelessWidget {
  const _KeyLocationsSectionDynamic({
    required this.radius,
    required this.locations,
  });

  final double radius;
  final List<ArchiveKeyLocation> locations;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Destination',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.onSurface,
              ),
        ),
        SizedBox(height: context.verticalSpacing),
        ...locations.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _LocationCard(
                title: e.title,
                subtitle: e.subtitle,
                aqi: e.aqi,
                imageUrl: e.imageUrl,
                radius: radius,
              ),
            )),
      ],
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.title,
    required this.subtitle,
    required this.aqi,
    required this.imageUrl,
    required this.radius,
  });

  final String title;
  final String subtitle;
  final int aqi;
  final String imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 64,
              height: 64,
              child: SafeNetworkImage(
                uri: imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: AppColors.surfaceContainerHigh,
                  child: const Icon(Icons.image),
                ),
              ),
            ),
          ),
          SizedBox(width: context.cardPadding),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.onSurface,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'AQI $aqi',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
        ],
      ),
    );
  }
}
