import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_osm_plugin/flutter_osm_plugin.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/saved_location_item.dart';
import '../../../../data/repositories/location_repository.dart';
import '../widgets/saved_location_map_card.dart';

/// ~5 decimals — match backend `coord-keys` for “pin moved?” detection.
double _roundCoordKey(double x) {
  const f = 100000;
  return (x * f).round() / f;
}

/// Location detail backed by `GET /locations/saved/:id`; quietly refetches every 30s while open.
class LocationDetailsEditScreen extends StatefulWidget {
  const LocationDetailsEditScreen({
    super.key,
    required this.locationId,
    this.seed,
  });

  final String locationId;
  final SavedLocationItem? seed;

  @override
  State<LocationDetailsEditScreen> createState() =>
      _LocationDetailsEditScreenState();
}

class _LocationDetailsEditScreenState extends State<LocationDetailsEditScreen> {
  late TextEditingController _displayNameController;
  final FocusNode _displayNameFocus = FocusNode();
  int _selectedIconIndex = 0;
  Timer? _pollTimer;

  bool _pageLoading = false;
  bool _silentRefreshing = false;
  String? _pageError;

  late String _title;
  late String _address;
  late String _labelDisplay;
  late IconData _icon;
  late int _aqi;
  late String _aqiStatus;
  Map<String, dynamic>? _airComposition;
  List<Map<String, dynamic>> _insightTiles = [];
  List<Map<String, dynamic>> _forecast24h = [];
  bool _saveBusy = false;
  bool _removeBusy = false;
  bool _isPrimary = false;
  bool _primaryBusy = false;
  double? _serverLat;
  double? _serverLon;
  double? _draftLat;
  double? _draftLon;
  int _mapRevision = 0;

  static const _iconOptions = [
    Icons.home,
    Icons.work,
    Icons.fitness_center,
    Icons.favorite,
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.seed;
    if (s != null) {
      _title = s.title;
      _address = s.address;
      _labelDisplay = s.label;
      _icon = iconDataForSavedKey(s.icon);
      _aqi = s.aqi;
      _isPrimary = s.isPrimary;
      _aqiStatus =
          s.aqiStatus.isNotEmpty ? s.aqiStatus : _deriveAqiStatus(s.aqi);
    } else {
      _title = '';
      _address = '';
      _labelDisplay = '';
      _icon = Icons.location_on;
      _aqi = 0;
      _aqiStatus = '—';
      _isPrimary = false;
    }
    _displayNameController = TextEditingController(text: _title);
    _selectedIconIndex = _iconOptions.indexOf(_icon);
    if (_selectedIconIndex < 0) _selectedIconIndex = 0;

    _pageLoading = widget.seed == null;

    _pollTimer = Timer.periodic(ApiConfig.backgroundRefreshInterval, (_) {
      if (mounted) _fetchDetail(silent: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchDetail(silent: false);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _displayNameFocus.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  bool _coordsDirtyNow() {
    final sLa = _serverLat,
        sLo = _serverLon,
        dLa = _draftLat,
        dLo = _draftLon;
    if (sLa == null || sLo == null || dLa == null || dLo == null) return false;
    return _roundCoordKey(dLa) != _roundCoordKey(sLa) ||
        _roundCoordKey(dLo) != _roundCoordKey(sLo);
  }

  Future<void> _fetchDetail({required bool silent}) async {
    if (silent) {
      setState(() => _silentRefreshing = true);
    } else if (_pageLoading) {
      setState(() {
        _pageError = null;
      });
    }

    try {
      final json =
          await sl<LocationRepository>().getSavedDetail(widget.locationId);
      if (!mounted) return;

      final rawLabel = json['label'] as String? ?? 'custom';
      final newTitle = json['title'] as String? ?? _title;
      final newAddress = json['address'] as String? ?? _address;
      final newAqi = (json['aqi'] as num?)?.round() ?? _aqi;
      final newStatus = json['aqiStatus'] as String? ?? _deriveAqiStatus(newAqi);

      final lat = (json['lat'] as num?)?.toDouble();
      final lon = (json['lon'] as num?)?.toDouble();
      final userPinsDirty = silent &&
          lat != null &&
          lon != null &&
          _serverLat != null &&
          _serverLon != null &&
          _draftLat != null &&
          _draftLon != null &&
          (_roundCoordKey(_draftLat!) != _roundCoordKey(_serverLat!) ||
              _roundCoordKey(_draftLon!) != _roundCoordKey(_serverLon!));

      setState(() {
        _title = newTitle;
        _address = newAddress;
        _labelDisplay = prettySavedLabelChip(rawLabel);
        _icon = iconDataForSavedKey(json['icon'] as String?);
        _aqi = newAqi;
        _aqiStatus = newStatus;
        _isPrimary = json['isPrimary'] as bool? ?? false;
        _airComposition = json['airComposition'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(
                json['airComposition'] as Map,
              )
            : null;
        _insightTiles = _parseMapList(json['insightTiles']);
        _forecast24h = _parseMapList(json['forecast24h']);
        _pageLoading = false;
        _pageError = null;
        _silentRefreshing = false;
        _selectedIconIndex = _iconOptions.indexOf(_icon);
        if (_selectedIconIndex < 0) _selectedIconIndex = 0;

        if (lat != null && lon != null) {
          if (!silent) {
            _serverLat = lat;
            _serverLon = lon;
            _draftLat = lat;
            _draftLon = lon;
            _mapRevision++;
          } else {
            _serverLat = lat;
            _serverLon = lon;
            if (!userPinsDirty) {
              _draftLat = lat;
              _draftLon = lon;
            }
          }
        }
      });

      if (!_displayNameFocus.hasFocus) {
        _displayNameController.text = _title;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pageLoading = false;
        _silentRefreshing = false;
        if (!silent) _pageError = e.toString();
      });
    }
  }

  /// Maps picker row to backend `SavedLocation.icon` (see Nest `LocationIcon`).
  static String _iconKeyForPickerIndex(int i) {
    switch (i) {
      case 1:
        return 'work';
      case 2:
        return 'fitness_center';
      case 3:
        return 'favorite';
      case 0:
      default:
        return 'home';
    }
  }

  /// Maps picker to backend `SavedLocation.label` (matches add-location flow).
  static String _labelKeyForPickerIndex(int i) {
    switch (i) {
      case 1:
        return 'work';
      case 2:
        return 'gym';
      case 3:
        return 'family';
      case 0:
      default:
        return 'home';
    }
  }

  Future<void> _onSave() async {
    if (_saveBusy) return;
    final name = _displayNameController.text.trim();
    if (name.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a display name.')),
      );
      return;
    }
    setState(() => _saveBusy = true);
    try {
      final movedPin = _coordsDirtyNow();
      double? latOut;
      double? lonOut;
      String? addressOut;
      String? placeIdOut;
      if (movedPin && _draftLat != null && _draftLon != null) {
        latOut = _draftLat;
        lonOut = _draftLon;
        try {
          final cur = await sl<LocationRepository>().getCurrent(
            lat: latOut,
            lon: lonOut,
            useDeviceLocation: true,
          );
          addressOut =
              (cur.address != null && cur.address!.trim().isNotEmpty)
                  ? cur.address
                  : cur.label;
          placeIdOut = (cur.placeId != null && cur.placeId!.trim().isNotEmpty)
              ? cur.placeId
              : null;
        } catch (_) {
          addressOut = null;
          placeIdOut = null;
        }
        final la = latOut!;
        final lo = lonOut!;
        addressOut ??= '${la.toStringAsFixed(5)}, ${lo.toStringAsFixed(5)}';
        placeIdOut ??=
            'picked-${_roundCoordKey(la)}-${_roundCoordKey(lo)}';
      }

      await sl<LocationRepository>().updateSaved(
        id: widget.locationId,
        displayName: name,
        icon: _iconKeyForPickerIndex(_selectedIconIndex),
        label: _labelKeyForPickerIndex(_selectedIconIndex),
        lat: latOut,
        lon: lonOut,
        address: addressOut,
        placeId: placeIdOut,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location updated')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _saveBusy = false);
    }
  }

  Future<void> _onRemove() async {
    if (_removeBusy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove location?'),
        content: const Text(
          'This saved place will be removed from your list. You can add it again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Remove', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _removeBusy = true);
    try {
      await sl<LocationRepository>().deleteSaved(widget.locationId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location removed')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _removeBusy = false);
    }
  }

  Future<void> _onMakePrimary() async {
    if (_primaryBusy || _isPrimary) return;
    setState(() => _primaryBusy = true);
    try {
      await sl<LocationRepository>().setSavedPrimary(widget.locationId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This is now your primary saved location'),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _primaryBusy = false);
    }
  }

  List<Map<String, dynamic>> _parseMapList(dynamic raw) {
    if (raw is! List<dynamic>) return [];
    final out = <Map<String, dynamic>>[];
    for (final e in raw) {
      if (e is Map) out.add(Map<String, dynamic>.from(e));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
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
                    if (_pageLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_pageError != null && widget.seed == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          _pageError!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    else ...[
                      _LocationHeader(
                        title: _title,
                        address: _address,
                        label: _labelDisplay,
                        icon: _icon,
                        aqi: _aqi,
                        aqiStatus: _aqiStatus,
                        isPrimarySaved: _isPrimary,
                      ),
                      if (!_isPrimary) ...[
                        SizedBox(height: context.verticalSpacing * 0.75),
                        OutlinedButton.icon(
                          onPressed: _primaryBusy ? null : _onMakePrimary,
                          icon: _primaryBusy
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary,
                                  ),
                                )
                              : Icon(
                                  Icons.star_outline_rounded,
                                  color: AppColors.primary,
                                ),
                          label: const Text('Make primary location'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: BorderSide(
                              color: AppColors.primary.withValues(alpha: 0.45),
                            ),
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: context.verticalSpacing),
                      _AirCompositionCard(
                        radius: context.cardRadius,
                        air: _airComposition,
                      ),
                      SizedBox(height: context.verticalSpacing),
                      _InsightTiles(
                        radius: context.cardRadius,
                        items: _insightTiles,
                      ),
                      SizedBox(height: context.verticalSpacing),
                      _Forecast24hCard(
                        radius: context.cardRadius,
                        slots: _forecast24h,
                      ),
                      SizedBox(height: context.verticalSpacing),
                      if (_serverLat != null && _serverLon != null) ...[
                        SavedLocationMapCard(
                          key: ValueKey(
                            '${widget.locationId}-$_mapRevision',
                          ),
                          latitude: _serverLat!,
                          longitude: _serverLon!,
                          borderRadius: context.cardRadius,
                          onCenterMoved: (GeoPoint p) {
                            setState(() {
                              _draftLat = p.latitude;
                              _draftLon = p.longitude;
                            });
                          },
                        ),
                        SizedBox(height: context.verticalSpacing),
                      ],
                      _EditSection(
                        radius: context.cardRadius,
                        displayNameController: _displayNameController,
                        displayNameFocus: _displayNameFocus,
                        selectedIconIndex: _selectedIconIndex,
                        onIconSelected: (i) =>
                            setState(() => _selectedIconIndex = i),
                        isSaveBusy: _saveBusy,
                        onSave: _onSave,
                        onCancel: () => Navigator.pop(context),
                        isRemoveBusy: _removeBusy,
                        onRemove: _onRemove,
                      ),
                    ],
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
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
      ),
      centerTitle: true,
      actions: [
        if (_silentRefreshing)
          const Padding(
            padding: EdgeInsets.only(left: 8, right: 4),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        IconButton(
          onPressed: () => _fetchDetail(silent: true),
          icon: Icon(Icons.refresh, color: AppColors.primary),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

IconData iconDataForSavedKey(String? icon) {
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

String prettySavedLabelChip(String raw) {
  switch (raw.toLowerCase()) {
    case 'home':
      return 'PRIMARY RESIDENCE';
    case 'work':
      return 'WORKPLACE';
    case 'gym':
      return 'GYM';
    case 'family':
      return 'FAMILY';
    case 'custom':
      return 'CUSTOM';
    default:
      return raw.toUpperCase();
  }
}

String _deriveAqiStatus(int aqi) {
  if (aqi < 0) return 'Unavailable';
  if (aqi <= 50) return 'Excellent';
  if (aqi <= 100) return 'Good';
  return 'Moderate';
}

class _LocationHeader extends StatelessWidget {
  const _LocationHeader({
    required this.title,
    required this.address,
    required this.label,
    required this.icon,
    required this.aqi,
    required this.aqiStatus,
    this.isPrimarySaved = false,
  });

  final String title;
  final String address;
  final String label;
  final IconData icon;
  final int aqi;
  final String aqiStatus;
  final bool isPrimarySaved;

  Color get _aqiColor {
    if (aqi < 0) return AppColors.outline;
    if (aqi <= 50) return AppColors.primary;
    if (aqi <= 100) return AppColors.tertiary;
    return AppColors.error;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
            ),
          ],
        ),
        if (isPrimarySaved) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.star_rounded, size: 18, color: AppColors.tertiary),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'PRIMARY SAVED LOCATION',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.onSurface,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    address,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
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
                  aqi < 0 ? '—' : '$aqi',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: _aqiColor,
                      ),
                ),
                Text(
                  'AQI • $aqiStatus',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: _aqiColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        fontSize: 10,
                      ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _AirCompositionCard extends StatelessWidget {
  const _AirCompositionCard({
    required this.radius,
    this.air,
  });

  final double radius;
  final Map<String, dynamic>? air;

  @override
  Widget build(BuildContext context) {
    final pm = air?['pm25'];
    final co = air?['co2'];
    final hum = air?['humidity'];
    final pmVal = pm is Map ? '${pm['value'] ?? '—'}' : '—';
    final pmProg =
        pm is Map ? (pm['progress'] as num?)?.toDouble() ?? 0.15 : 0.15;
    final coVal = co is Map ? '${co['value'] ?? '—'}' : '—';
    final coProg =
        co is Map ? (co['progress'] as num?)?.toDouble() ?? 0.4 : 0.4;
    final humVal = hum is Map ? '${hum['value'] ?? '—'}' : '—';
    final humProg =
        hum is Map ? (hum['progress'] as num?)?.toDouble() ?? 0.5 : 0.5;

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
            'AIR COMPOSITION',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  fontSize: 11,
                ),
          ),
          SizedBox(height: context.cardPadding),
          _MetricBar(
            label: 'PM2.5',
            value: pmVal,
            progress: pmProg,
            color: AppColors.primary,
          ),
          const SizedBox(height: 20),
          _MetricBar(
            label: 'CO2',
            value: coVal,
            progress: coProg,
            color: AppColors.secondary,
          ),
          const SizedBox(height: 20),
          _MetricBar(
            label: 'Humidity',
            value: humVal,
            progress: humProg,
            color: AppColors.tertiary,
          ),
        ],
      ),
    );
  }
}

class _MetricBar extends StatelessWidget {
  const _MetricBar({
    required this.label,
    required this.value,
    required this.progress,
    required this.color,
  });

  final String label;
  final String value;
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            backgroundColor: AppColors.surfaceContainer,
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 6,
          ),
        ),
      ],
    );
  }
}

class _InsightTiles extends StatelessWidget {
  const _InsightTiles({
    required this.radius,
    required this.items,
  });

  final double radius;
  final List<Map<String, dynamic>> items;

  static IconData _iconFor(String? name) {
    switch (name) {
      case 'directions_run':
        return Icons.directions_run;
      case 'masks':
        return Icons.masks;
      case 'home':
        return Icons.home;
      case 'ac_unit':
        return Icons.ac_unit;
      case 'water_drop':
        return Icons.water_drop;
      case 'wb_sunny':
        return Icons.wb_sunny;
      case 'air':
        return Icons.air;
      case 'health_and_safety':
        return Icons.health_and_safety;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'directions_walk':
        return Icons.directions_walk;
      case 'spa':
        return Icons.spa;
      case 'local_hospital':
        return Icons.local_hospital;
      case 'window':
      default:
        return Icons.window;
    }
  }

  static Color _bgForTone(String? tone) {
    switch (tone) {
      case 'secondary':
        return AppColors.secondaryContainer.withValues(alpha: 0.3);
      case 'tertiary':
        return AppColors.tertiaryContainer.withValues(alpha: 0.3);
      case 'error':
        return AppColors.errorContainer.withValues(alpha: 0.3);
      case 'primary':
      default:
        return AppColors.primaryContainer.withValues(alpha: 0.3);
    }
  }

  static Color _iconColorForTone(String? tone) {
    switch (tone) {
      case 'secondary':
        return AppColors.secondary;
      case 'tertiary':
        return AppColors.tertiary;
      case 'error':
        return AppColors.error;
      case 'primary':
      default:
        return AppColors.primary;
    }
  }

  static Color _textColorForTone(String? tone) {
    switch (tone) {
      case 'secondary':
      case 'tertiary':
        return AppColors.onSurface;
      case 'error':
        return AppColors.onErrorContainer;
      case 'primary':
      default:
        return AppColors.onPrimaryContainer;
    }
  }

  Widget _tile(
    BuildContext context, {
    required Map<String, dynamic>? raw,
    required String fallbackText,
    required String fallbackTone,
  }) {
    final text = raw != null ? '${raw['text'] ?? 'Tip'}' : fallbackText;
    final tone = (raw?['tone'] as String?)?.toLowerCase() ?? fallbackTone;
    final icon = _iconFor(raw?['icon'] as String?);
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: _bgForTone(tone),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        children: [
          Icon(icon, color: _iconColorForTone(tone), size: 32),
          const SizedBox(height: 12),
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: _textColorForTone(tone),
                  fontWeight: FontWeight.w700,
                ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = items.isNotEmpty ? items[0] : null;
    final b = items.length > 1 ? items[1] : null;

    return Row(
      children: [
        Expanded(
          child: _tile(
            context,
            raw: a is Map<String, dynamic> ? a : null,
            fallbackText: 'Open windows for ventilation',
            fallbackTone: 'primary',
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _tile(
            context,
            raw: b is Map<String, dynamic> ? b : null,
            fallbackText: 'Ideal for outdoor activities',
            fallbackTone: 'secondary',
          ),
        ),
      ],
    );
  }
}

class _Forecast24hCard extends StatelessWidget {
  const _Forecast24hCard({
    required this.radius,
    required this.slots,
  });

  final double radius;
  final List<Map<String, dynamic>> slots;

  static const _fallback = [
    ('Now', 24, 0.25, true),
    ('14:00', 28, 0.33, true),
    ('18:00', 42, 0.5, false),
    ('22:00', 31, 0.33, true),
  ];

  @override
  Widget build(BuildContext context) {
    final rows = slots.isEmpty
        ? _fallback
            .map(
              (e) => {
                'time': e.$1,
                'aqi': e.$2,
                'progress': e.$3,
                'isGood': e.$4,
              },
            )
            .toList()
        : slots;

    return Container(
      padding: EdgeInsets.all(context.cardPadding * 1.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '24H FORECAST',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  fontSize: 11,
                ),
          ),
          SizedBox(height: context.cardPadding),
          ...rows.map((m) {
            final time = '${m['time'] ?? ''}';
            final aqi = (m['aqi'] as num?)?.round() ?? 0;
            final prog = (m['progress'] as num?)?.toDouble() ?? 0.33;
            final good = m['isGood'] == true;
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      time,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: good ? AppColors.primary : AppColors.tertiary,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$aqi',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.onSurface,
                        ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: prog.clamp(0.0, 1.0),
                        backgroundColor: AppColors.surfaceContainerHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          good ? AppColors.primary : AppColors.tertiary,
                        ),
                        minHeight: 4,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _EditSection extends StatelessWidget {
  const _EditSection({
    required this.radius,
    required this.displayNameController,
    required this.displayNameFocus,
    required this.selectedIconIndex,
    required this.onIconSelected,
    required this.isSaveBusy,
    required this.onSave,
    required this.onCancel,
    required this.isRemoveBusy,
    required this.onRemove,
  });

  final double radius;
  final TextEditingController displayNameController;
  final FocusNode displayNameFocus;
  final int selectedIconIndex;
  final ValueChanged<int> onIconSelected;
  final bool isSaveBusy;
  final VoidCallback onSave;
  final VoidCallback onCancel;
  final bool isRemoveBusy;
  final VoidCallback onRemove;

  static const _iconOptions = [
    Icons.home,
    Icons.work,
    Icons.fitness_center,
    Icons.favorite,
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding * 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Edit Location Settings',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.onSurface,
                ),
          ),
          SizedBox(height: context.cardPadding * 1.5),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DISPLAY NAME',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      fontSize: 11,
                    ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: displayNameController,
                focusNode: displayNameFocus,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surfaceContainerHigh,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: context.cardPadding * 1.5),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SPOT ICON',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      fontSize: 11,
                    ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < _iconOptions.length; i++)
                    Padding(
                      padding: EdgeInsets.only(right: i < _iconOptions.length - 1 ? 16 : 0),
                      child: _IconButton(
                        icon: _iconOptions[i],
                        isSelected: selectedIconIndex == i,
                        onTap: () => onIconSelected(i),
                      ),
                    ),
                ],
              ),
            ],
          ),
          SizedBox(height: context.cardPadding * 1.5),
          FilledButton(
            onPressed: isSaveBusy ? null : onSave,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: isSaveBusy
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.onPrimary,
                    ),
                  )
                : const Text('Save Changes'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: isSaveBusy ? null : onCancel,
            style: OutlinedButton.styleFrom(
              backgroundColor: AppColors.surfaceContainerHigh,
              foregroundColor: AppColors.onSurfaceVariant,
              minimumSize: const Size(double.infinity, 48),
              side: BorderSide(color: AppColors.surfaceContainerHigh),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Cancel'),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: isSaveBusy || isRemoveBusy ? null : onRemove,
            icon: Icon(Icons.delete, color: AppColors.error, size: 20),
            label: Text(
              'Remove Location',
              style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.primary : AppColors.surfaceContainerHigh,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            icon,
            color: isSelected ? AppColors.onPrimary : AppColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
