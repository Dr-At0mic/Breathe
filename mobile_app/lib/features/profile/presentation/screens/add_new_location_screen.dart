import 'package:flutter/material.dart';
import 'package:flutter_osm_plugin/flutter_osm_plugin.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/location/client_geo_context.dart';
import '../../../../core/permissions/app_permissions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/place_search_result.dart';
import '../../../../data/repositories/location_repository.dart';
import 'map_picker_screen.dart';

/// Add saved location: OSM map picker or GPS → backend reverse geocode → `POST /locations/saved`.
class AddNewLocationScreen extends StatefulWidget {
  const AddNewLocationScreen({super.key});

  @override
  State<AddNewLocationScreen> createState() => _AddNewLocationScreenState();
}

class _AddNewLocationScreenState extends State<AddNewLocationScreen> {
  final _customLabelController = TextEditingController();
  int _selectedLabelIndex = 0;
  PlaceSearchResult? _selected;
  bool _resolvingAddress = false;
  bool _saving = false;

  @override
  void dispose() {
    _customLabelController.dispose();
    super.dispose();
  }

  String get _apiLabel {
    if (_customLabelController.text.trim().isNotEmpty) return 'custom';
    switch (_selectedLabelIndex) {
      case 0:
        return 'home';
      case 1:
        return 'work';
      case 2:
        return 'gym';
      default:
        return 'custom';
    }
  }

  String _displayNameForSave(PlaceSearchResult place) {
    final c = _customLabelController.text.trim();
    if (c.isNotEmpty) return c;
    const chips = ['Home', 'Work', 'Gym'];
    return '${chips[_selectedLabelIndex.clamp(0, 2)]} — ${place.displayName}';
  }

  void _showHelp() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How to add a location'),
        content: const SingleChildScrollView(
          child: Text(
            '• Tap “Choose on map” to open OpenStreetMap. Move the map so the pin is on the right spot, then tap confirm.\n\n'
            '• Or use “Use current location” for GPS (location permission required).\n\n'
            '• The address comes from your map or GPS pick only—you can’t type a street address manually.\n\n'
            '• Choose Home, Work, or Gym (optional custom label), then Save.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  GeoPoint _pickerStartPoint() {
    final geo = sl<ClientGeoContext>();
    if (geo.lat != null && geo.lon != null) {
      return GeoPoint(latitude: geo.lat!, longitude: geo.lon!);
    }
    return GeoPoint(latitude: 40.7128, longitude: -74.0060);
  }

  Future<void> _pickOnMap() async {
    final point = await Navigator.of(context).push<GeoPoint>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => MapPickerScreen(initial: _pickerStartPoint()),
      ),
    );
    if (point == null || !mounted) return;
    await _resolveFromLatLon(point.latitude, point.longitude);
  }

  Future<void> _resolveFromLatLon(double lat, double lon) async {
    setState(() => _resolvingAddress = true);
    try {
      final details = await sl<LocationRepository>().getCurrent(
        lat: lat,
        lon: lon,
        useDeviceLocation: true,
      );
      if (!mounted) return;
      setState(() {
        _selected = PlaceSearchResult(
          placeId: details.placeId ?? 'rev-$lat-$lon',
          displayName: details.label,
          address: details.address ?? details.label,
          lat: lat,
          lon: lon,
        );
        _resolvingAddress = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _resolvingAddress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not resolve place: $e')),
      );
    }
  }

  Future<void> _useMyLocation() async {
    final ok = await AppPermissions.ensureLocationForGps();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location permission is required to use your current position.',
            ),
          ),
        );
      }
      return;
    }
    final geo = sl<ClientGeoContext>();
    final got = await geo.refreshFromDeviceGps();
    if (!got) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read GPS position.')),
        );
      }
      return;
    }
    final la = geo.lat;
    final lo = geo.lon;
    if (la == null || lo == null) return;
    await _resolveFromLatLon(la, lo);
  }

  Future<void> _save() async {
    final place = _selected;
    if (place == null || place.placeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pick a place on the map or use your location.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await sl<LocationRepository>().addSaved(
        address: place.address.isNotEmpty ? place.address : place.displayName,
        displayName: _displayNameForSave(place),
        label: _apiLabel,
        placeId: place.placeId,
        lat: place.lat,
        lon: place.lon,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _resolvingAddress;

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
                padding:
                    EdgeInsets.symmetric(horizontal: context.horizontalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.verticalSpacing),
                    const _HeroSection(),
                    SizedBox(height: context.verticalSpacing),
                    _InputRow(
                      radius: context.cardRadius,
                      selectedLabelIndex: _selectedLabelIndex,
                      onLabelSelected: (i) =>
                          setState(() => _selectedLabelIndex = i),
                      customLabelController: _customLabelController,
                      selected: _selected,
                      resolving: _resolvingAddress,
                      onChooseMap: busy ? null : _pickOnMap,
                      onUseMyLocation: busy ? null : _useMyLocation,
                    ),
                    SizedBox(height: context.verticalSpacing),
                    _SelectedPreviewCard(
                      radius: context.cardRadius,
                      selected: _selected,
                      resolving: _resolvingAddress,
                    ),
                    SizedBox(height: context.verticalSpacing),
                    _ActionButtons(
                      saving: _saving,
                      enabled: !busy,
                      onSave: _save,
                      onDiscard: () => Navigator.pop(context),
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
        'Add New Location',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
      ),
      centerTitle: true,
      actions: [
        IconButton(
          onPressed: _showHelp,
          icon: Icon(Icons.help_outline, color: AppColors.primary),
          tooltip: 'How this works',
        ),
        const SizedBox(width: 4),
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
          'ATMOSPHERIC MONITORING',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
                fontSize: 11,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Expand your horizon.',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onSurface,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Track air quality across your most frequent destinations to ensure every breath you take is clean.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
                height: 1.5,
              ),
        ),
      ],
    );
  }
}

class _InputRow extends StatelessWidget {
  const _InputRow({
    required this.radius,
    required this.selectedLabelIndex,
    required this.onLabelSelected,
    required this.customLabelController,
    required this.selected,
    required this.resolving,
    required this.onChooseMap,
    required this.onUseMyLocation,
  });

  final double radius;
  final int selectedLabelIndex;
  final ValueChanged<int> onLabelSelected;
  final TextEditingController customLabelController;
  final PlaceSearchResult? selected;
  final bool resolving;
  final VoidCallback? onChooseMap;
  final VoidCallback? onUseMyLocation;

  static final _outlineButtonStyle = OutlinedButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    minimumSize: const Size.fromHeight(52),
    alignment: Alignment.center,
  );

  @override
  Widget build(BuildContext context) {
    final pickCard = _LocationPickCard(
      radius: radius,
      selected: selected,
      resolving: resolving,
      onChooseMap: onChooseMap,
      onUseMyLocation: onUseMyLocation,
      buttonStyle: _outlineButtonStyle,
    );
    final label = _LabelCard(
      radius: radius,
      selectedIndex: selectedLabelIndex,
      onSelected: onLabelSelected,
      customController: customLabelController,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: pickCard),
              SizedBox(width: context.verticalSpacing),
              Expanded(child: label),
            ],
          );
        }
        return Column(
          children: [
            pickCard,
            SizedBox(height: context.verticalSpacing),
            label,
          ],
        );
      },
    );
  }
}

class _LocationPickCard extends StatelessWidget {
  const _LocationPickCard({
    required this.radius,
    required this.selected,
    required this.resolving,
    required this.onChooseMap,
    required this.onUseMyLocation,
    required this.buttonStyle,
  });

  final double radius;
  final PlaceSearchResult? selected;
  final bool resolving;
  final VoidCallback? onChooseMap;
  final VoidCallback? onUseMyLocation;
  final ButtonStyle buttonStyle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'LOCATION',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontSize: 10,
                ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.place_outlined, color: AppColors.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    resolving
                        ? 'Looking up address…'
                        : (selected == null
                            ? 'No place selected yet.'
                            : selected!.displayName),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: selected != null && !resolving
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: AppColors.onSurface,
                        ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onChooseMap,
            style: buttonStyle,
            icon: const Icon(Icons.map_outlined, size: 20),
            label: const Text('Choose on map'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onUseMyLocation,
            style: buttonStyle,
            icon: const Icon(Icons.my_location, size: 20),
            label: const Text('Use current location'),
          ),
        ],
      ),
    );
  }
}

class _SelectedPreviewCard extends StatelessWidget {
  const _SelectedPreviewCard({
    required this.radius,
    required this.selected,
    required this.resolving,
  });

  final double radius;
  final PlaceSearchResult? selected;
  final bool resolving;

  @override
  Widget build(BuildContext context) {
    final ready = selected != null && !resolving;
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.25),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: AppColors.tertiary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SELECTED AREA',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        fontSize: 10,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  selected?.address ?? 'Pick on the map or use GPS.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurface,
                        height: 1.35,
                      ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: ready ? AppColors.primary : AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                ready ? 'READY' : 'PENDING',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: ready ? Colors.white : AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      fontSize: 10,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LabelCard extends StatelessWidget {
  const _LabelCard({
    required this.radius,
    required this.selectedIndex,
    required this.onSelected,
    required this.customController,
  });

  final double radius;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final TextEditingController customController;

  static const _labels = ['Home', 'Work', 'Gym'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LABEL AS',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontSize: 10,
                ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _labels.length; i++)
                _LabelChip(
                  label: _labels[i],
                  isSelected: selectedIndex == i,
                  onTap: () => onSelected(i),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: customController,
            decoration: InputDecoration(
              hintText: 'Custom label (optional)…',
              hintStyle: TextStyle(
                color: AppColors.outlineVariant.withValues(alpha: 0.5),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 14,
              ),
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.surfaceContainerHigh),
              ),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.surfaceContainerHigh),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.primary, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LabelChip extends StatelessWidget {
  const _LabelChip({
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
      color: isSelected
          ? AppColors.primaryContainer
          : AppColors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: isSelected
                      ? AppColors.onPrimaryContainer
                      : AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.onSave,
    required this.onDiscard,
    required this.saving,
    required this.enabled,
  });

  final VoidCallback onSave;
  final VoidCallback onDiscard;
  final bool saving;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: (enabled && !saving) ? onSave : null,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            saving ? 'Saving…' : 'Save Location',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onPrimary,
                ),
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: saving ? null : onDiscard,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          child: Text(
            'Discard Changes',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ],
    );
  }
}
