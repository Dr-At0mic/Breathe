import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/air_quality_current.dart';

/// Full breakdown of [AirQualityCurrent.metrics] (pollutants + conditions).
class AirQualityMetricsDetailScreen extends StatelessWidget {
  const AirQualityMetricsDetailScreen({
    super.key,
    required this.current,
  });

  final AirQualityCurrent current;

  static const List<String> _priorityLower = [
    'pm25',
    'pm10',
    'ozone',
    'no2',
    'so2',
    'co',
    'co2',
    'temperature',
    'humidity',
    'windspeed',
    'winddirectiondegrees',
  ];

  static String _normalizeKey(String k) => k.toLowerCase().replaceAll('.', '');

  static String _displayLabel(String rawKey) {
    switch (_normalizeKey(rawKey)) {
      case 'pm25':
      case 'pm2_5':
        return 'PM2.5';
      case 'pm10':
        return 'PM10';
      case 'ozone':
        return 'Ozone';
      case 'no2':
        return 'NO₂';
      case 'so2':
        return 'SO₂';
      case 'co':
        return 'CO';
      case 'co2':
        return 'CO₂';
      case 'temperature':
      case 'temp':
        return 'Temperature';
      case 'humidity':
        return 'Humidity';
      case 'windspeed':
        return 'Wind speed';
      case 'winddirectiondegrees':
        return 'Wind direction';
      default:
        return rawKey
            .replaceAllMapped(
              RegExp('([a-z])([A-Z])'),
              (m) => '${m[1]} ${m[2]}',
            )
            .replaceAll('_', ' ')
            .trim();
    }
  }

  static IconData _iconForKey(String rawKey) {
    switch (_normalizeKey(rawKey)) {
      case 'pm25':
      case 'pm10':
        return Icons.air;
      case 'ozone':
      case 'no2':
      case 'so2':
      case 'co':
      case 'co2':
        return Icons.science_outlined;
      case 'temperature':
      case 'temp':
        return Icons.thermostat;
      case 'humidity':
        return Icons.water_drop_outlined;
      case 'windspeed':
        return Icons.air;
      case 'winddirectiondegrees':
        return Icons.explore_outlined;
      default:
        return Icons.analytics_outlined;
    }
  }

  static String _sectionForKey(String rawKey) {
    final k = _normalizeKey(rawKey);
    if (['pm25', 'pm10', 'ozone', 'no2', 'so2', 'co'].contains(k)) {
      return 'Pollutants';
    }
    if (k == 'co2') {
      return 'Greenhouse gas';
    }
    if (['temperature', 'temp', 'humidity', 'windspeed', 'winddirectiondegrees']
        .contains(k)) {
      return 'Conditions';
    }
    return 'Other';
  }

  static List<MapEntry<String, AirQualityMetric>> _orderedEntries(
    Map<String, AirQualityMetric> metrics,
  ) {
    final out = <MapEntry<String, AirQualityMetric>>[];
    final usedNorm = <String>{};
    for (final p in _priorityLower) {
      for (final e in metrics.entries) {
        if (_normalizeKey(e.key) == p) {
          if (!usedNorm.contains(p)) {
            out.add(e);
            usedNorm.add(p);
          }
          break;
        }
      }
    }
    final rest = metrics.entries
        .where((e) => !usedNorm.contains(_normalizeKey(e.key)))
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    out.addAll(rest);
    return out;
  }

  static String _formatValue(AirQualityMetric m) {
    final v = m.value;
    final u = (m.unit ?? '').trim();
    final formatted = v == v.roundToDouble() ? '${v.toInt()}' : '$v';
    return u.isEmpty ? formatted : '$formatted $u';
  }

  @override
  Widget build(BuildContext context) {
    final entries = _orderedEntries(current.metrics);
    final groups = <String, List<MapEntry<String, AirQualityMetric>>>{};
    for (final e in entries) {
      final s = _sectionForKey(e.key);
      groups.putIfAbsent(s, () => []).add(e);
    }
    final sectionOrder = ['Pollutants', 'Greenhouse gas', 'Conditions', 'Other'];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: AppColors.background,
              foregroundColor: AppColors.onSurface,
              title: const Text('Air measurements'),
            ),
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: context.horizontalPadding,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _HeaderSummary(aqi: current),
                  SizedBox(height: context.verticalSpacing),
                  if (entries.isEmpty)
                    Text(
                      'No detailed measurements were included in this response.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                    )
                  else
                    ...sectionOrder.expand((section) {
                      final rows = groups[section];
                      if (rows == null || rows.isEmpty) {
                        return <Widget>[];
                      }
                      return [
                        Text(
                          section.toUpperCase(),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.outline,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                              ),
                        ),
                        const SizedBox(height: 10),
                        ...rows.map(
                          (e) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _MetricDetailTile(
                              icon: _iconForKey(e.key),
                              label: _displayLabel(e.key),
                              value: _formatValue(e.value),
                            ),
                          ),
                        ),
                        SizedBox(height: context.verticalSpacing * 0.75),
                      ];
                    }),
                  if (current.updatedAt != null &&
                      current.updatedAt!.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Last updated: ${current.updatedAt}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                      ),
                    ),
                  if (current.weather?.fetchedAt != null &&
                      current.weather!.fetchedAt!.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 24),
                      child: Text(
                        'Weather snapshot: ${current.weather!.fetchedAt}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                      ),
                    ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderSummary extends StatelessWidget {
  const _HeaderSummary({required this.aqi});

  final AirQualityCurrent aqi;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(context.cardRadius),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${aqi.aqi}',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            aqi.displayNarrative,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.onSurface,
                  height: 1.45,
                ),
          ),
        ],
      ),
    );
  }
}

class _MetricDetailTile extends StatelessWidget {
  const _MetricDetailTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 0.65;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 0.85),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.tertiary, size: 26),
          SizedBox(width: context.cardPadding),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.onSurface,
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

