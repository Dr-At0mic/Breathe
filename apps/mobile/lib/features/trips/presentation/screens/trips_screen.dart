import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/location/client_geo_context.dart';
import '../../../../core/refresh/active_tab_refresh_bus.dart';
import '../../../profile/presentation/screens/notifications_inbox_screen.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_top_nav.dart';
import '../../../profile/presentation/screens/notifications_inbox_screen.dart';
import '../../../../data/models/trip_list_models.dart';
import '../../../../data/repositories/trips_repository.dart';
import 'edit_trip_draft_screen.dart';
import 'plan_ahead_screen.dart';
import 'trip_details_screen.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  int _selectedTabIndex = 0;
  List<UpcomingTripSummary> _upcoming = [];
  List<DraftTripSummary> _drafts = [];
  bool _loading = true;
  String? _error;
  late void Function() _refreshListener;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshListener = () {
      if (mounted) _load();
    };
    sl<ActiveTabRefreshBus>().tickFor(1).addListener(_refreshListener);
  }

  @override
  void dispose() {
    sl<ActiveTabRefreshBus>().tickFor(1).removeListener(_refreshListener);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = sl<TripsRepository>();
      final u = await repo.listUpcoming();
      final d = await repo.listDrafts();
      if (!mounted) return;
      setState(() {
        _upcoming = u;
        _drafts = d;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final geo = sl<ClientGeoContext>();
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
                padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.verticalSpacing),
                    _TripsHeader(),
                    SizedBox(height: context.verticalSpacing),
                    _TripsTabBar(
                      selectedIndex: _selectedTabIndex,
                      onTabSelected: (i) => setState(() => _selectedTabIndex = i),
                    ),
                    SizedBox(height: context.verticalSpacing),
                  ],
                ),
              ),
            ),
            if (_selectedTabIndex == 0) ..._buildUpcomingTrips(context),
            if (_selectedTabIndex == 1) ..._buildDrafts(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildUpcomingTrips(BuildContext context) {
    if (_loading) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(context.horizontalPadding),
            child: Column(
              children: [
                Text(_error!, style: Theme.of(context).textTheme.bodySmall),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      ];
    }
    if (_upcoming.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
            child: Text(
              'No upcoming trips yet. Create one from Plan Ahead.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
            child: Column(
              children: [
                SizedBox(height: context.verticalSpacing * 1.5),
                _PlanAheadCard(),
                SizedBox(height: context.bottomNavBarPadding),
              ],
            ),
          ),
        ),
      ];
    }
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final trip = _upcoming[index];
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
              child: Column(
                children: [
                  if (index > 0) SizedBox(height: context.verticalSpacing),
                  _UpcomingTripCard(
                    trip: trip,
                    onTripChanged: _load,
                  ),
                ],
              ),
            );
          },
          childCount: _upcoming.length,
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
          child: Column(
            children: [
              SizedBox(height: context.verticalSpacing * 1.5),
              _PlanAheadCard(),
              SizedBox(height: context.bottomNavBarPadding),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildDrafts(BuildContext context) {
    if (_loading) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DraftsHeader(count: _drafts.length),
              SizedBox(height: context.verticalSpacing),
              if (_drafts.isEmpty)
                Text(
                  'No drafts saved.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                )
              else
                ..._drafts.map(
                  (d) => Padding(
                    padding: EdgeInsets.only(bottom: context.verticalSpacing),
                    child: _DraftTripCard(draft: d),
                  ),
                ),
              SizedBox(height: context.verticalSpacing * 1.5),
              _PlanAheadCard(),
              SizedBox(height: context.bottomNavBarPadding),
            ],
          ),
        ),
      ),
    ];
  }
}

class _TripsHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your Journey',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.secondary,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'My Trips',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Manage your upcoming destinations and air health alerts.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _TripsTabBar extends StatelessWidget {
  const _TripsTabBar({
    required this.selectedIndex,
    required this.onTabSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabButton(
              label: 'Upcoming Trips',
              isSelected: selectedIndex == 0,
              onTap: () => onTabSelected(0),
            ),
          ),
          Expanded(
            child: _TabButton(
              label: 'Drafts',
              isSelected: selectedIndex == 1,
              onTap: () => onTabSelected(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.onSurface : AppColors.onSurfaceVariant,
              ),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

class _DraftsHeader extends StatelessWidget {
  const _DraftsHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          'Drafts',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
          ),
        ),
      ],
    );
  }
}

IconData _tripCardWeatherIcon(String? condition) {
  switch (condition) {
    case 'cloud':
    case 'cloudy':
      return Icons.cloud_outlined;
    case 'rain':
    case 'rainy':
      return Icons.grain;
    case 'clear':
    case 'sunny':
      return Icons.wb_sunny_outlined;
    default:
      return Icons.wb_cloudy_outlined;
  }
}

class _UpcomingTripCard extends StatelessWidget {
  const _UpcomingTripCard({
    required this.trip,
    required this.onTripChanged,
  });

  final UpcomingTripSummary trip;
  final Future<void> Function() onTripChanged;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    final innerR = context.cardRadius * 1.1;
    final aqiTone = trip.aqi < 0
        ? AppColors.outline
        : trip.aqi <= 50
            ? AppColors.primary
            : trip.aqi <= 100
                ? AppColors.tertiary
                : AppColors.error;
    final showTripName = trip.tripName.trim().isNotEmpty &&
        trip.tripName.trim().toLowerCase() !=
            trip.destination.trim().toLowerCase();

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(
                      context.cardPadding,
                      context.cardPadding + 4,
                      context.cardPadding,
                      context.cardPadding + 8,
                    ),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF0D4A14),
                          Color(0xFF1C6D25),
                          Color(0xFF2A8F3A),
                        ],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.flight_takeoff_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'NEXT TRIP',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: Colors.white.withValues(
                                            alpha: 0.85,
                                          ),
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.4,
                                        ),
                                  ),
                                  if (showTripName) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      trip.tripName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.manrope(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Text(
                                    trip.destination,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.manrope(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                      height: 1.22,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _tripCardWeatherIcon(trip.weatherCondition),
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 15,
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                trip.dates,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: -20,
                    top: -24,
                    child: CircleAvatar(
                      radius: 48,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ],
              ),
              Container(
                color: AppColors.surfaceContainerLowest,
                padding: EdgeInsets.all(context.cardPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: aqiTone.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: aqiTone.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.air, size: 20, color: aqiTone),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'AIR AT DESTINATION',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: AppColors.onSurfaceVariant,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              fontSize: 9,
                                            ),
                                      ),
                                      Text(
                                        trip.aqi < 0
                                            ? '—'
                                            : '${trip.aqi} · ${trip.aqiLevel}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: aqiTone,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryContainer
                                .withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.thermostat,
                                size: 20,
                                color: AppColors.secondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${trip.temperature}°${trip.temperatureUnit}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.secondary,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: context.cardPadding),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () async {
                          final changed =
                              await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) =>
                                  TripDetailsScreen(tripId: trip.id),
                            ),
                          );
                          if (changed == true && context.mounted) {
                            await onTripChanged();
                          }
                        },
                        borderRadius: BorderRadius.circular(innerR),
                        child: Ink(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                AppColors.primary,
                                AppColors.primaryDim,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(innerR),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(
                                  alpha: 0.35,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'View trip',
                                  style: GoogleFonts.manrope(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftTripCard extends StatelessWidget {
  const _DraftTripCard({required this.draft});

  final DraftTripSummary draft;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EditTripDraftScreen(
              tripId: draft.id,
              tripName: draft.tripName,
              destination: draft.destination,
              dates: draft.dates,
            ),
          ),
        );
      },
      child: Container(
        padding: EdgeInsets.all(context.cardPadding * 1.5),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.5),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.place_outlined, color: AppColors.primary, size: 26),
            ),
            SizedBox(width: context.cardPadding),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DESTINATION',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          fontSize: 10,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    draft.destination,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    draft.dates,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.edit_note, size: 16, color: AppColors.outlineVariant),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          (draft.savedAgo != null && draft.savedAgo!.isNotEmpty)
                              ? 'DRAFT • ${draft.savedAgo!.toUpperCase()}'
                              : 'DRAFT',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                fontSize: 10,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.outlineVariant.withValues(alpha: 0.2),
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.arrow_forward, color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanAheadCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: 0.05),
            AppColors.primaryContainer.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Icon(Icons.add_location_alt, color: AppColors.primary, size: 32),
          ),
          SizedBox(height: context.cardPadding),
          Text(
            'Planning a new escape?',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Scan any global destination to check historical air quality trends before you book.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
          ),
          SizedBox(height: context.cardPadding),
          FilledButton(
            onPressed: () async {
              final created = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => const PlanAheadScreen(),
                ),
              );
              if (created == true && context.mounted) {
                final state = context.findAncestorStateOfType<_TripsScreenState>();
                state?._load();
              }
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Plan Ahead'),
          ),
        ],
      ),
    );
  }
}
