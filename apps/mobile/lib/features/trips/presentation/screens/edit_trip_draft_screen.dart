import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/air_quality_params.dart';
import '../../../../data/models/predicted_aqi.dart';
import '../../../../data/repositories/air_quality_repository.dart';
import '../../../../data/repositories/trips_repository.dart';

/// Edit Trip Draft screen — loads trip from API, shows ML predicted AQI, PATCH on save.
class EditTripDraftScreen extends StatefulWidget {
  const EditTripDraftScreen({
    super.key,
    required this.tripId,
    this.tripName = '',
    this.destination = '',
    this.dates = '',
  });

  final String tripId;
  final String tripName;
  final String destination;
  final String dates;

  @override
  State<EditTripDraftScreen> createState() => _EditTripDraftScreenState();
}

class _EditTripDraftScreenState extends State<EditTripDraftScreen> {
  late TextEditingController _tripNameController;
  late TextEditingController _destinationController;
  int _selectedTransportIndex = 0;
  bool _loading = true;
  bool _saving = false;
  String _dates = '';
  PredictedAqi? _predicted;
  double? _lat;
  double? _lon;

  static const _modes = ['air', 'sea', 'rail'];

  @override
  void initState() {
    super.initState();
    _tripNameController = TextEditingController(text: widget.tripName);
    _destinationController = TextEditingController(text: widget.destination);
    _dates = widget.dates;
    _load();
  }

  Future<void> _load() async {
    try {
      final trip = await sl<TripsRepository>().getTrip(widget.tripId);
      final idx = _modes.indexOf(trip.transportMode ?? 'air');
      if (mounted) {
        setState(() {
          _tripNameController.text = trip.tripName;
          _destinationController.text = trip.destination;
          _dates = trip.dates;
          _selectedTransportIndex = idx >= 0 ? idx : 0;
          _lat = trip.mapViewport?.lat;
          _lon = trip.mapViewport?.lon;
        });
      }
      if (_lat != null && _lon != null) {
        final pred = await sl<AirQualityRepository>().getPredicted(
          AirQualityParams(lat: _lat, lon: _lon),
          startDate: trip.startDate,
          endDate: trip.endDate,
        );
        if (mounted) setState(() => _predicted = pred);
      }
    } catch (_) {
      // Keep draft fields from navigation args
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveDraft() async {
    setState(() => _saving = true);
    try {
      await sl<TripsRepository>().updateTrip(
        widget.tripId,
        tripName: _tripNameController.text.trim(),
        destination: _destinationController.text.trim(),
        transportMode: _modes[_selectedTransportIndex],
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmTrip() async {
    await _saveDraft();
    try {
      await sl<TripsRepository>().confirmTrip(widget.tripId);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tripNameController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: CustomScrollView(
          slivers: [
            _buildAppBar(context),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.verticalSpacing),
                    _HeroSection(
                      tripName: _tripNameController.text,
                    ),
                    SizedBox(height: context.verticalSpacing),
                    _FormCard(
                      label: 'TRIP NAME',
                      trailing: Icon(Icons.edit, color: AppColors.outlineVariant),
                      child: TextField(
                        controller: _tripNameController,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.onSurface,
                            ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _FormCard(
                      label: 'DESTINATION',
                      trailing: Icon(Icons.location_on, color: AppColors.primary),
                      child: TextField(
                        controller: _destinationController,
                        decoration: const InputDecoration(
                          hintText: 'Where to?',
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.onSurface,
                            ),
                      ),
                    ),
                    SizedBox(height: context.verticalSpacing),
                    _DatesCard(dates: _dates),
                    const SizedBox(height: 16),
                    _TransportModeCard(
                      selectedIndex: _selectedTransportIndex,
                      onSelected: (i) => setState(() => _selectedTransportIndex = i),
                    ),
                    SizedBox(height: context.verticalSpacing),
                    _AqiForecastCard(predicted: _predicted),
                    SizedBox(height: context.verticalSpacing),
                    _MapSection(destination: _destinationController.text),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _ActionButtons(
                      saving: _saving,
                      onConfirm: _confirmTrip,
                      onSaveDraft: _saveDraft,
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

  Widget _buildAppBar(BuildContext context) {
    return SliverAppBar(
      floating: true,
      backgroundColor: AppColors.background.withValues(alpha: 0.9),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        onPressed: () => Navigator.pop(context),
        icon: Icon(Icons.arrow_back, color: AppColors.primary),
      ),
      title: Text(
        'Breathe',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
            ),
      ),
      centerTitle: true,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.surfaceContainerHigh,
            child: Icon(Icons.person, color: AppColors.tertiary, size: 20),
          ),
        ),
      ],
    );
  }
}

class _HeroSection extends StatelessWidget {
  const _HeroSection({required this.tripName});

  final String tripName;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DRAFTING JOURNEY',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.tertiary.withValues(alpha: 0.8),
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
                fontSize: 11,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Edit $tripName',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onSurface,
              ),
        ),
        const SizedBox(height: 12),
        Text(
          'Refine your itinerary details and ensure the local air quality meets your wellness standards.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
                height: 1.5,
              ),
        ),
      ],
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.label,
    this.trailing,
    required this.child,
  });

  final String label;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.surfaceContainerHigh.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontSize: 10,
                ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: child),
              trailing ?? const SizedBox.shrink(),
            ],
          ),
        ],
      ),
    );
  }
}

class _DatesCard extends StatelessWidget {
  const _DatesCard({required this.dates});

  final String dates;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.surfaceContainerHigh.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SELECTED DATES',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontSize: 10,
                ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                dates,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.onSurface,
                    ),
              ),
              Icon(Icons.calendar_month, color: AppColors.primary),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 1,
            color: AppColors.outlineVariant.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.verified, color: AppColors.primary, size: 16),
              const SizedBox(width: 8),
              Text(
                'Optimized for clear skies',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransportModeCard extends StatelessWidget {
  const _TransportModeCard({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _modes = [
    (icon: Icons.flight, label: 'Air'),
    (icon: Icons.directions_boat, label: 'Sea'),
    (icon: Icons.train, label: 'Rail'),
  ];

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.surfaceContainerHigh.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TRANSPORT MODE',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontSize: 10,
                ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < _modes.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i < _modes.length - 1 ? 8 : 0),
                    child: _TransportButton(
                      icon: _modes[i].icon,
                      label: _modes[i].label,
                      isSelected: selectedIndex == i,
                      onTap: () => onSelected(i),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.primaryContainer : AppColors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            border: isSelected ? null : Border.all(
              color: AppColors.surfaceContainerHigh.withValues(alpha: 0.5),
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 24,
                color: isSelected ? AppColors.onPrimaryContainer : AppColors.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                label.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      fontSize: 9,
                      color: isSelected ? AppColors.onPrimaryContainer : AppColors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AqiForecastCard extends StatelessWidget {
  const _AqiForecastCard({this.predicted});

  final PredictedAqi? predicted;

  @override
  Widget build(BuildContext context) {
    final aqi = predicted?.aqi ?? 0;
    final quote = predicted?.quote ?? 'Loading forecast…';
    final progress = predicted?.safetyRangeValue ?? (aqi > 0 ? (aqi / 150).clamp(0.0, 1.0) : 0.42);
    final radius = context.cardRadius;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.75),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0D5C23),
            Color(0xFF0A3D18),
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PREDICTED AIR QUALITY',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.primaryContainer.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontSize: 9,
                ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      aqi > 0 ? 'AQI $aqi' : 'AQI —',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '"$quote"',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.primaryContainer,
                            fontStyle: FontStyle.italic,
                          ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  _AqiMetricChip(label: 'PM2.5', value: predicted?.pm25 ?? '—'),
                  const SizedBox(width: 12),
                  _AqiMetricChip(label: 'O3', value: predicted?.o3 ?? '—'),
                  const SizedBox(width: 12),
                  _AqiMetricChip(label: 'UV', value: predicted?.uv ?? '—'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.only(top: 16),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primaryContainer,
                      ),
                      minHeight: 6,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  'SAFETY RANGE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.primaryContainer.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        fontSize: 9,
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

class _AqiMetricChip extends StatelessWidget {
  const _AqiMetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w700,
                  fontSize: 9,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
          ),
        ],
      ),
    );
  }
}

class _MapSection extends StatelessWidget {
  const _MapSection({required this.destination});

  final String destination;

  static const _mapUrl =
      'https://images.unsplash.com/photo-1525625293386-3f8f99389edd?w=800&q=80';

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return Container(
      height: 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.surfaceContainerHigh.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SafeNetworkImage(
            uri: _mapUrl,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              color: AppColors.surfaceContainer,
              child: const Icon(Icons.map, size: 48),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.4),
                ],
              ),
            ),
          ),
          Positioned(
            left: 20,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.near_me, color: AppColors.primary, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    destination,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.onSurface,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.onConfirm,
    required this.onSaveDraft,
    this.saving = false,
  });

  final VoidCallback onConfirm;
  final VoidCallback onSaveDraft;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: saving ? null : onConfirm,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.primary,
                    AppColors.primaryContainer,
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, color: AppColors.onPrimary, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    'Confirm Trip',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.onPrimary,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: saving ? null : onSaveDraft,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.outlineVariant.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.edit_note, color: AppColors.onSurfaceVariant, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    'Save Draft',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
