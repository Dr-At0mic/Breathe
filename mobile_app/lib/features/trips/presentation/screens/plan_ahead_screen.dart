import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_osm_plugin/flutter_osm_plugin.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/location/client_geo_context.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/place_search_result.dart';
import '../../../../data/repositories/location_repository.dart';
import '../../../../data/repositories/trips_repository.dart';
import '../../../profile/presentation/screens/map_picker_screen.dart';

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _displayDate(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

String _weekdayLong(DateTime d) {
  const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return days[d.weekday - 1];
}

/// Plan a journey: live place search, map picks, origin/destination, dates, transport, AQI routing flag (server).
class PlanAheadScreen extends StatefulWidget {
  const PlanAheadScreen({super.key});

  @override
  State<PlanAheadScreen> createState() => _PlanAheadScreenState();
}

class _PlanAheadScreenState extends State<PlanAheadScreen> {
  final _tripNameController = TextEditingController();
  final _originController = TextEditingController();
  final _destController = TextEditingController();

  PlaceSearchResult? _origin;
  PlaceSearchResult? _dest;

  DateTime? _startDate;
  DateTime? _endDate;

  String _transport = 'car';
  bool _aqiOptimizationEnabled = true;

  Timer? _originDebounce;
  Timer? _destDebounce;
  List<PlaceSearchResult> _originSuggestions = [];
  List<PlaceSearchResult> _destSuggestions = [];
  bool _originSearching = false;
  bool _destSearching = false;
  bool _submitting = false;

  @override
  void dispose() {
    _originDebounce?.cancel();
    _destDebounce?.cancel();
    _tripNameController.dispose();
    _originController.dispose();
    _destController.dispose();
    super.dispose();
  }

  void _scheduleOriginSearch(String q) {
    _originDebounce?.cancel();
    _originDebounce = Timer(const Duration(milliseconds: 400), () => _runOriginSearch(q));
  }

  Future<void> _runOriginSearch(String raw) async {
    final query = raw.trim();
    if (query.length < 2) {
      if (mounted) {
        setState(() {
          _originSuggestions = [];
          _originSearching = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _originSearching = true);
    try {
      final list = await sl<LocationRepository>().searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _originSuggestions = list;
        _originSearching = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _originSearching = false;
          _originSuggestions = [];
        });
      }
    }
  }

  void _scheduleDestSearch(String q) {
    _destDebounce?.cancel();
    _destDebounce = Timer(const Duration(milliseconds: 400), () => _runDestSearch(q));
  }

  Future<void> _runDestSearch(String raw) async {
    final query = raw.trim();
    if (query.length < 2) {
      if (mounted) {
        setState(() {
          _destSuggestions = [];
          _destSearching = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _destSearching = true);
    try {
      final list = await sl<LocationRepository>().searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _destSuggestions = list;
        _destSearching = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _destSearching = false;
          _destSuggestions = [];
        });
      }
    }
  }

  void _selectOrigin(PlaceSearchResult p) {
    setState(() {
      _origin = p;
      _originController.text = p.displayName;
      _originSuggestions = [];
    });
    FocusScope.of(context).unfocus();
  }

  void _selectDest(PlaceSearchResult p) {
    setState(() {
      _dest = p;
      _destController.text = p.displayName;
      _destSuggestions = [];
    });
    FocusScope.of(context).unfocus();
  }

  GeoPoint _mapSeed({PlaceSearchResult? place}) {
    final geo = sl<ClientGeoContext>();
    final lat = place?.lat ?? geo.lat ?? 40.7128;
    final lon = place?.lon ?? geo.lon ?? -74.0060;
    return GeoPoint(latitude: lat, longitude: lon);
  }

  Future<void> _resolveAndSetOrigin(double lat, double lon) async {
    try {
      final cur = await sl<LocationRepository>().getCurrent(
        lat: lat,
        lon: lon,
        useDeviceLocation: true,
      );
      if (!mounted) return;
      setState(() {
        _origin = PlaceSearchResult(
          placeId: cur.placeId ?? 'picked-$lat-$lon',
          displayName: cur.label,
          address: cur.address ?? cur.label,
          lat: lat,
          lon: lon,
        );
        _originController.text = cur.label;
        _originSuggestions = [];
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not resolve place: $e')),
      );
    }
  }

  Future<void> _resolveAndSetDest(double lat, double lon) async {
    try {
      final cur = await sl<LocationRepository>().getCurrent(
        lat: lat,
        lon: lon,
        useDeviceLocation: true,
      );
      if (!mounted) return;
      setState(() {
        _dest = PlaceSearchResult(
          placeId: cur.placeId ?? 'picked-$lat-$lon',
          displayName: cur.label,
          address: cur.address ?? cur.label,
          lat: lat,
          lon: lon,
        );
        _destController.text = cur.label;
        _destSuggestions = [];
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not resolve place: $e')),
      );
    }
  }

  Future<void> _pickOriginOnMap() async {
    final point = await Navigator.of(context).push<GeoPoint>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MapPickerScreen(initial: _mapSeed(place: _origin)),
      ),
    );
    if (point == null || !mounted) return;
    await _resolveAndSetOrigin(point.latitude, point.longitude);
  }

  Future<void> _pickDestOnMap() async {
    final point = await Navigator.of(context).push<GeoPoint>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MapPickerScreen(initial: _mapSeed(place: _dest)),
      ),
    );
    if (point == null || !mounted) return;
    await _resolveAndSetDest(point.latitude, point.longitude);
  }

  Future<void> _useDeviceAsOrigin() async {
    final geo = sl<ClientGeoContext>();
    final ok = await geo.refreshFromDeviceGps();
    final la = geo.lat;
    final lo = geo.lon;
    if (!ok || la == null || lo == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Turn on location and grant permission to use this device as the start.')),
      );
      return;
    }
    await _resolveAndSetOrigin(la, lo);
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? first,
      firstDate: first,
      lastDate: first.add(const Duration(days: 730)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked;
      if (_endDate != null && _endDate!.isBefore(picked)) {
        _endDate = null;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final first = _startDate ?? DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? first,
      firstDate: first,
      lastDate: first.add(const Duration(days: 730)),
    );
    if (picked == null || !mounted) return;
    setState(() => _endDate = picked);
  }

  String _destLabelForApi() {
    if (_dest != null) return _dest!.displayName;
    final t = _destController.text.trim();
    if (t.isNotEmpty) return t;
    return '';
  }

  String _draftDestination() {
    final s = _destLabelForApi();
    if (s.isNotEmpty) return s;
    return 'Planned trip';
  }

  Future<void> _createTrip() async {
    final destLabel = _destLabelForApi();
    if (destLabel.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose or enter a destination.')),
      );
      return;
    }
    if (_startDate == null || _endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select start and end dates.')),
      );
      return;
    }
    if (_endDate!.isBefore(_startDate!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End date must be on or after start date.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await sl<TripsRepository>().createTrip(
        destination: destLabel,
        tripName: _tripNameController.text.trim().isNotEmpty
            ? _tripNameController.text.trim()
            : null,
        placeId: _dest?.placeId,
        originLabel: _origin?.displayName,
        originPlaceId: _origin?.placeId,
        originLat: _origin?.lat,
        originLon: _origin?.lon,
        startDate: _ymd(_startDate!),
        endDate: _ymd(_endDate!),
        transportMode: _transport,
        aqiOptimizationEnabled: _aqiOptimizationEnabled,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create trip: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _saveDraft() async {
    setState(() => _submitting = true);
    try {
      await sl<TripsRepository>().createDraft(
        destination: _draftDestination(),
        tripName: _tripNameController.text.trim().isNotEmpty
            ? _tripNameController.text.trim()
            : null,
        placeId: _dest?.placeId,
        originLabel: _origin?.displayName,
        originPlaceId: _origin?.placeId,
        originLat: _origin?.lat,
        originLon: _origin?.lon,
        startDate: _startDate != null ? _ymd(_startDate!) : null,
        endDate: _endDate != null ? _ymd(_endDate!) : null,
        transportMode: _transport,
        aqiOptimizationEnabled: _aqiOptimizationEnabled,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save draft: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: true,
        bottom: true,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _DynamicAppBar()),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: context.horizontalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.verticalSpacing),
                    const _HeroSection(),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _labeledField(
                      label: 'TRIP NAME (OPTIONAL)',
                      child: TextField(
                        controller: _tripNameController,
                        decoration: _inputDecoration(
                          hint: 'e.g. Spring break',
                          prefix: Icons.edit_outlined,
                        ),
                      ),
                    ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _PlaceColumn(
                      heading: 'STARTING PLACE',
                      hint: 'Search or pick on map',
                      controller: _originController,
                      onChanged: (v) {
                        _origin = null;
                        _scheduleOriginSearch(v);
                      },
                      suggestions: _originSuggestions,
                      searching: _originSearching,
                      onSelect: _selectOrigin,
                      onMap: _pickOriginOnMap,
                      extraActions: TextButton.icon(
                        onPressed: _submitting ? null : _useDeviceAsOrigin,
                        icon: const Icon(Icons.my_location, size: 18),
                        label: const Text('Use this device'),
                      ),
                    ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _PlaceColumn(
                      heading: 'DESTINATION',
                      hint: 'Type to search places',
                      controller: _destController,
                      onChanged: (v) {
                        _dest = null;
                        _scheduleDestSearch(v);
                      },
                      suggestions: _destSuggestions,
                      searching: _destSearching,
                      onSelect: _selectDest,
                      onMap: _pickDestOnMap,
                    ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _DateRow(
                      startDate: _startDate,
                      endDate: _endDate,
                      onPickStart: _pickStartDate,
                      onPickEnd: _pickEndDate,
                    ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _TransportSection(
                      selected: _transport,
                      onSelected: (v) => setState(() => _transport = v),
                    ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _AqiToggleSection(
                      enabled: _aqiOptimizationEnabled,
                      onChanged: (v) => setState(() => _aqiOptimizationEnabled = v),
                    ),
                    SizedBox(height: context.verticalSpacing * 2),
                    FilledButton(
                      onPressed: _submitting ? null : _createTrip,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Text('Create Trip'),
                                SizedBox(width: 12),
                                Icon(Icons.rocket_launch, size: 20),
                              ],
                            ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _submitting ? null : _saveDraft,
                      child: Text(
                        'SAVE AS DRAFT',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                            ),
                      ),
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

  InputDecoration _inputDecoration({
    required String hint,
    required IconData prefix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.outline),
      prefixIcon: Icon(prefix, color: AppColors.outline),
      border: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
  }

  Widget _labeledField({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.tertiary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _DynamicAppBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final padding = context.horizontalPadding;
    return Padding(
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
            child: Text(
              'New journey',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: padding,
            child: const Align(
              alignment: Alignment.centerRight,
              child: SizedBox(width: 48),
            ),
          ),
        ],
      ),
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
          'NEW JOURNEY',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.tertiary,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Plan Your Pure Path',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Search for places, refine on the map, set dates, and choose whether the server should bias toward cleaner-air routing or the fastest itinerary.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _PlaceColumn extends StatelessWidget {
  const _PlaceColumn({
    required this.heading,
    required this.hint,
    required this.controller,
    required this.onChanged,
    required this.suggestions,
    required this.searching,
    required this.onSelect,
    required this.onMap,
    this.extraActions,
  });

  final String heading;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final List<PlaceSearchResult> suggestions;
  final bool searching;
  final void Function(PlaceSearchResult) onSelect;
  final VoidCallback onMap;
  final Widget? extraActions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.tertiary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: AppColors.outline),
              prefixIcon: Icon(Icons.location_on_outlined, color: AppColors.outline),
              suffixIcon: searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            ),
          ),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(12),
            color: AppColors.surfaceContainerLowest,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: suggestions.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.outline.withValues(alpha: 0.2)),
                itemBuilder: (context, i) {
                  final p = suggestions[i];
                  return ListTile(
                    dense: true,
                    title: Text(
                      p.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      p.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    onTap: () => onSelect(p),
                  );
                },
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: onMap,
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text('Choose on map'),
            ),
            if (extraActions != null) extraActions!,
          ],
        ),
      ],
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.startDate,
    required this.endDate,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _DateCard(
            label: 'Start Date',
            icon: Icons.calendar_today,
            date: startDate != null ? _displayDate(startDate!) : 'Tap to pick',
            subtitle: startDate != null ? _weekdayLong(startDate!) : 'Departure',
            iconColor: AppColors.primary,
            isPlaceholder: startDate == null,
            onTap: onPickStart,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DateCard(
            label: 'End Date',
            icon: Icons.calendar_month,
            date: endDate != null ? _displayDate(endDate!) : 'Tap to pick',
            subtitle: endDate != null ? _weekdayLong(endDate!) : 'Return',
            iconColor: AppColors.outline,
            isPlaceholder: endDate == null,
            onTap: onPickEnd,
          ),
        ),
      ],
    );
  }
}

class _DateCard extends StatelessWidget {
  const _DateCard({
    required this.label,
    required this.icon,
    required this.date,
    required this.subtitle,
    required this.iconColor,
    required this.onTap,
    this.isPlaceholder = false,
  });

  final String label;
  final IconData icon;
  final String date;
  final String subtitle;
  final Color iconColor;
  final VoidCallback onTap;
  final bool isPlaceholder;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(context.cardPadding),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.tertiary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(icon, color: iconColor, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        date,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontStyle: isPlaceholder ? FontStyle.italic : FontStyle.normal,
                              color: isPlaceholder ? AppColors.outline : AppColors.onSurface,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TransportSection extends StatelessWidget {
  const _TransportSection({
    required this.selected,
    required this.onSelected,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'MODE OF TRANSPORT',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.tertiary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _TransportOption(
                icon: Icons.directions_car,
                label: 'CAR',
                isSelected: selected == 'car',
                onTap: () => onSelected('car'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TransportOption(
                icon: Icons.train,
                label: 'TRAIN',
                isSelected: selected == 'train',
                onTap: () => onSelected('train'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TransportOption(
                icon: Icons.flight,
                label: 'PLANE',
                isSelected: selected == 'plane',
                onTap: () => onSelected('plane'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TransportOption extends StatelessWidget {
  const _TransportOption({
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryContainer : AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: isSelected
              ? Border.all(color: AppColors.primary.withValues(alpha: 0.2), width: 2)
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 28,
              color: isSelected ? AppColors.onPrimaryContainer : AppColors.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: isSelected ? AppColors.onPrimaryContainer : AppColors.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AqiToggleSection extends StatelessWidget {
  const _AqiToggleSection({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Icon(Icons.air, color: AppColors.onPrimary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AQI route optimization',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  enabled
                      ? 'On: server tips bias toward lower-AQI legs when practical (may be slower).'
                      : 'Off: server tips assume fastest typical routing.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: enabled,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
