import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/saved_location_item.dart';
import '../../../../data/repositories/location_repository.dart';
import 'add_new_location_screen.dart';
import 'location_details_edit_screen.dart';
import 'notifications_inbox_screen.dart';

/// Saved Locations backed by `GET /locations/saved`; refreshes every 30s while open.
class SavedLocationsScreen extends StatefulWidget {
  const SavedLocationsScreen({super.key});

  @override
  State<SavedLocationsScreen> createState() => _SavedLocationsScreenState();
}

class _SavedLocationsScreenState extends State<SavedLocationsScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  Timer? _pollTimer;
  SavedLocationsResult? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(ApiConfig.backgroundRefreshInterval, (_) {
      if (mounted) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _pollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() => _loading = true);
    }
    try {
      final res =
          await sl<LocationRepository>().listSaved(search: _searchController.text);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!silent) _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _load();
    });
  }

  static IconData _iconFor(String? icon) {
    switch (icon) {
      case 'work':
        return Icons.work;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'favorite':
        return Icons.favorite;
      case 'home':
      default:
        return Icons.home;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _load(silent: true),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
            _buildAppBar(context),
            SliverToBoxAdapter(
              child: Padding(
                padding:
                    EdgeInsets.symmetric(horizontal: context.horizontalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.verticalSpacing),
                    const _HeroSection(),
                    SizedBox(height: context.verticalSpacing),
                    _SearchBar(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                    ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          children: [
                            Text(_error!,
                                style: Theme.of(context).textTheme.bodySmall),
                            TextButton(
                              onPressed: () {
                                setState(() => _loading = true);
                                _load();
                              },
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    else if (_data != null) ..._buildBody(context, _data!),
                    SizedBox(height: context.bottomNavBarPadding),
                  ],
                ),
              ),
            ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddNewLocationScreen(),
            ),
          );
          if (mounted) _load();
        },
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        child: const Icon(Icons.add),
      ),
    );
  }

  List<Widget> _buildBody(BuildContext context, SavedLocationsResult data) {
    // API orders primary first (`isPrimary DESC`, then title).
    final locs = data.locations;
    final SavedLocationItem? primary =
        locs.isEmpty ? null : locs.first;
    final others =
        locs.length > 1 ? locs.sublist(1) : <SavedLocationItem>[];

    return [
      if (primary != null) ...[
        _PrimaryHomeCard(
          radius: context.cardRadius,
          item: primary,
          onDetailsTap: () async {
            final changed = await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => LocationDetailsEditScreen(
                  locationId: primary.id,
                  seed: primary,
                ),
              ),
            );
            if (mounted && changed == true) _load();
          },
        ),
        SizedBox(height: context.verticalSpacing),
      ],
      if (data.cleanestToday != null)
        _CleanestAirBanner(
          radius: context.cardRadius,
          message: data.cleanestToday!.message,
        ),
      if (data.cleanestToday != null) SizedBox(height: context.verticalSpacing),
      _LocationCards(
        radius: context.cardRadius,
        items: others,
        iconFor: _iconFor,
        onAfterDetailClosed: () {
          if (mounted) _load();
        },
      ),
      SizedBox(height: context.verticalSpacing * 1.5),
      _AddPlaceSection(
        radius: context.cardRadius * 1.5,
        onDiscoverTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddNewLocationScreen(),
            ),
          );
          if (mounted) _load();
        },
      ),
    ];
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
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.location_on, color: AppColors.primary, size: 24),
          const SizedBox(width: 8),
          Text(
            'Saved Locations',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
          ),
        ],
      ),
      centerTitle: true,
      actions: [
        IconButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsInboxScreen()),
            );
          },
          icon: Icon(Icons.notifications_outlined, color: AppColors.tertiary),
        ),
      ],
    );
  }
}

class _HeroSection extends StatelessWidget {
  const _HeroSection();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Saved Locations',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onSurface,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Monitor air quality in the places that matter most to you.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: 'Add a new city, gym, or workspace..',
        hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.outline,
            ),
        prefixIcon: Icon(Icons.search, color: AppColors.outline, size: 24),
        filled: true,
        fillColor: AppColors.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}

class _PrimaryHomeCard extends StatelessWidget {
  const _PrimaryHomeCard({
    required this.radius,
    required this.item,
    required this.onDetailsTap,
  });

  final double radius;
  final SavedLocationItem item;
  final VoidCallback onDetailsTap;

  Color get _aqiColor {
    if (!item.hasValidAqi) return AppColors.outline;
    final a = item.aqi;
    if (a <= 50) return AppColors.primary;
    if (a <= 100) return AppColors.tertiary;
    return AppColors.error;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.home, color: AppColors.primary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.label,
                            style:
                                Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5,
                                    ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.onSurface,
                          ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.address,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (item.isPrimary) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: AppColors.tertiary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'PRIMARY SAVED LOCATION',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: AppColors.tertiary,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    fontSize: 10,
                                    height: 1.25,
                                  ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        item.hasValidAqi ? '${item.aqi}' : '—',
                        style:
                            Theme.of(context).textTheme.displaySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: _aqiColor,
                                ),
                        maxLines: 1,
                        textAlign: TextAlign.end,
                      ),
                    ),
                    Text(
                      'AQI • ${item.aqiStatus.toUpperCase()}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: _aqiColor,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: context.cardPadding),
          FilledButton.tonal(
            onPressed: onDetailsTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.secondaryContainer,
              foregroundColor: AppColors.secondary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text('Details'),
          ),
        ],
      ),
    );
  }
}

class _CleanestAirBanner extends StatelessWidget {
  const _CleanestAirBanner({required this.radius, required this.message});

  final double radius;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        children: [
          Icon(Icons.eco, color: AppColors.onPrimary, size: 40),
          const SizedBox(height: 12),
          Text(
            'Cleanest Air Today',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onPrimary,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onPrimary.withValues(alpha: 0.9),
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: 0.8,
              backgroundColor: AppColors.onPrimary.withValues(alpha: 0.2),
              valueColor:
                  AlwaysStoppedAnimation<Color>(AppColors.onPrimary),
              minHeight: 4,
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationCards extends StatelessWidget {
  const _LocationCards({
    required this.radius,
    required this.items,
    required this.iconFor,
    this.onAfterDetailClosed,
  });

  final double radius;
  final List<SavedLocationItem> items;
  final IconData Function(String?) iconFor;
  final VoidCallback? onAfterDetailClosed;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        'No other saved places yet.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) SizedBox(width: context.verticalSpacing),
                Expanded(
                  child: _LocationCard(
                    item: items[i],
                    icon: iconFor(items[i].icon),
                    radius: radius,
                    onDetailsTap: () async {
                      final l = items[i];
                      final changed = await Navigator.of(context).push<bool>(
                        MaterialPageRoute<bool>(
                          builder: (_) => LocationDetailsEditScreen(
                            locationId: l.id,
                            seed: l,
                          ),
                        ),
                      );
                      if (changed == true) onAfterDetailClosed?.call();
                    },
                  ),
                ),
              ],
            ],
          );
        }
        return Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) SizedBox(height: context.verticalSpacing),
              _LocationCard(
                item: items[i],
                icon: iconFor(items[i].icon),
                radius: radius,
                onDetailsTap: () async {
                  final l = items[i];
                  final changed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => LocationDetailsEditScreen(
                        locationId: l.id,
                        seed: l,
                      ),
                    ),
                  );
                  if (changed == true) onAfterDetailClosed?.call();
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.item,
    required this.icon,
    required this.radius,
    required this.onDetailsTap,
  });

  final SavedLocationItem item;
  final IconData icon;
  final double radius;
  final VoidCallback onDetailsTap;

  String get _aqiStatus {
    if (item.aqiStatus.isNotEmpty) return item.aqiStatus.toUpperCase();
    final a = item.aqi;
    if (a <= 50) return 'GOOD';
    if (a <= 100) return 'MODERATE';
    return 'UNHEALTHY';
  }

  Color get _aqiColor {
    if (!item.hasValidAqi) return AppColors.outline;
    final a = item.aqi;
    if (a <= 50) return AppColors.primary;
    if (a <= 100) return AppColors.tertiary;
    return AppColors.error;
  }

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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, color: AppColors.primary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.label,
                            style:
                                Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5,
                                    ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.onSurface,
                          ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.address,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        item.hasValidAqi ? '${item.aqi}' : '—',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: _aqiColor,
                            ),
                        maxLines: 1,
                        textAlign: TextAlign.end,
                      ),
                    ),
                    Text(
                      'AQI • $_aqiStatus',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: _aqiColor,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: context.cardPadding),
          FilledButton.tonal(
            onPressed: onDetailsTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.secondaryContainer,
              foregroundColor: AppColors.secondary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text('Details'),
          ),
        ],
      ),
    );
  }
}

class _AddPlaceSection extends StatelessWidget {
  const _AddPlaceSection({
    required this.radius,
    required this.onDiscoverTap,
  });

  final double radius;
  final VoidCallback onDiscoverTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 2),
      decoration: BoxDecoration(
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.4),
          width: 2,
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.add_location,
              color: AppColors.primary,
              size: 32,
            ),
          ),
          SizedBox(height: context.cardPadding),
          Text(
            'Add another place?',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Save more locations to receive air quality alerts and health recommendations for those specific areas.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: context.cardPadding),
          FilledButton(
            onPressed: onDiscoverTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Discover New Places',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.onPrimary,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
