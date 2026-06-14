import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/location/client_geo_context.dart';
import '../../../../core/permissions/app_permissions.dart';
import '../../../../core/refresh/active_tab_refresh_bus.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/archive_models.dart';
import '../../../../data/models/health_preferences.dart';
import '../../../../data/models/saved_location_item.dart';
import '../../../../data/models/user_brief.dart';
import '../../../../data/repositories/archive_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/location_repository.dart';
import '../../../../data/repositories/user_repository.dart';
import 'trip_log_details_screen.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_top_nav.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import 'health_preferences_screen.dart';
import 'help_support_screen.dart';
import 'notifications_inbox_screen.dart';
import 'saved_locations_screen.dart';
import '../widgets/profile_footer.dart';
import '../widgets/profile_header_section.dart';
import '../widgets/profile_logout_card.dart';
import '../widgets/profile_menu_cards.dart';

/// Profile screen with user section, menu cards, and archive (historical journeys).
class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  UserBrief? _user;
  HealthPreferences? _health;
  bool _notificationsEnabled = true;
  bool _profileLoading = true;
  String? _profileBanner;
  ArchiveSummary _archiveSummary = ArchiveSummary.empty;
  List<ArchiveJourneyItem> _journeys = [];
  bool _archiveLoading = true;
  ArchivePreservation _preservation = const ArchivePreservation(co2AvoidedKg: 0, message: '');
  late void Function() _refreshListener;

  /// Summary line for Profile → Saved Locations card (`GET /locations/saved`).
  String _savedLocationsSubtitle = 'Loading saved places…';
  List<String> _savedLocationBadges = [];

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadArchive();
    _loadSavedLocationsPreview();
    // Tab pulse: only refresh Saved Locations card preview (subtitle/chips).
    // Full profile + archive reload when you open the screen or return from flows — not every 30s.
    _refreshListener = () {
      if (mounted) _loadSavedLocationsPreview();
    };
    sl<ActiveTabRefreshBus>().tickFor(2).addListener(_refreshListener);
  }

  @override
  void dispose() {
    sl<ActiveTabRefreshBus>().tickFor(2).removeListener(_refreshListener);
    super.dispose();
  }

  Future<void> _loadArchive() async {
    setState(() => _archiveLoading = true);
    try {
      final ar = sl<ArchiveRepository>();
      final summary = await ar.getSummary();
      final journeys = await ar.listJourneys();
      final preservation = await ar.getPreservation();
      if (mounted) {
        setState(() {
          _archiveSummary = summary;
          _journeys = journeys;
          _preservation = preservation;
          _archiveLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _archiveLoading = false);
    }
  }

  Future<void> _loadSavedLocationsPreview() async {
    try {
      final data = await sl<LocationRepository>().listSaved();
      if (!mounted) return;
      setState(() {
        _savedLocationsSubtitle = _subtitleForSavedLocations(data);
        _savedLocationBadges = _badgeLabelsForSaved(data);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savedLocationsSubtitle = 'Could not load saved places';
        _savedLocationBadges = [];
      });
    }
  }

  String _subtitleForSavedLocations(SavedLocationsResult data) {
    final n = data.locations.length;
    if (n == 0) return 'No saved places yet — tap to add';
    if (n == 1) return '1 saved place';
    return '$n saved places';
  }

  List<String> _badgeLabelsForSaved(SavedLocationsResult data) {
    final sorted = List<SavedLocationItem>.from(data.locations);
    sorted.sort((a, b) {
      if (a.isPrimary == b.isPrimary) return 0;
      return a.isPrimary ? -1 : 1;
    });
    return sorted.take(3).map(_shortBadgeForLocation).toList();
  }

  String _shortBadgeForLocation(SavedLocationItem item) {
    var raw = item.label.trim();
    if (raw.isEmpty) raw = item.title.trim();
    if (raw.isEmpty) return '·';
    if (raw.length <= 3) return raw.toUpperCase();
    final parts =
        raw.split(RegExp(r'[\s,]+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2 &&
        parts[0].isNotEmpty &&
        parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return raw
        .substring(0, raw.length >= 3 ? 3 : raw.length)
        .toUpperCase();
  }

  Future<void> _loadProfile() async {
    final userRepo = sl<UserRepository>();
    final storage = sl<TokenStorage>();
    setState(() {
      _profileLoading = true;
      _profileBanner = null;
    });

    try {
      final user = await userRepo.getMe();
      if (!mounted) return;
      setState(() => _user = user);
      await storage.mergeStoredUser(user.toJson());
    } catch (_) {
      final cached = storage.storedUser;
      if (cached != null) {
        if (mounted) {
          setState(() {
            _user = UserBrief.fromJson(cached);
            _profileBanner = 'Using saved profile; could not refresh from server.';
          });
        }
      } else if (mounted) {
        setState(() {
          _profileBanner = 'Sign in to load your profile.';
        });
      }
    }

    try {
      final h = await userRepo.getHealthPreferences();
      if (mounted) setState(() => _health = h);
    } catch (_) {}

    try {
      final n = await userRepo.getNotificationSettings();
      if (mounted) setState(() => _notificationsEnabled = n.enabled);
    } catch (_) {}

    if (mounted) setState(() => _profileLoading = false);
  }

  List<String> _filteredBadges(UserBrief u) {
    return u.badges
        .where((b) => !b.toLowerCase().contains('premium'))
        .toList();
  }

  Future<void> _exportCarbonReport(BuildContext context) async {
    try {
      final url = await sl<ArchiveRepository>().exportCarbonReport();
      if (!context.mounted) return;
      if (url.startsWith('http')) {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Carbon report generated')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  List<String> _healthPreferenceTags() {
    final h = _health;
    if (h == null) return [];
    final t = <String>[];
    if (h.pollen) t.add('Pollen');
    if (h.asthmaFriendly) t.add('Asthma friendly');
    if (h.uv) t.add('UV');
    if (h.pm25) t.add('PM2.5');
    return t;
  }

  Future<void> _pickAndUploadAvatar() async {
    final allowed = await AppPermissions.ensurePhotosForGallery();
    if (!allowed) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo library permission is required to pick a picture.'),
          ),
        );
      }
      return;
    }
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      imageQuality: 85,
    );
    if (file == null) return;

    try {
      final url = await sl<UserRepository>().uploadAvatar(file.path);
      await sl<TokenStorage>().mergeStoredUser({'avatarUrl': url});
      final user = await sl<UserRepository>().getMe();
      if (mounted) setState(() => _user = user);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not upload photo: $e')),
        );
      }
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    await sl<AuthRepository>().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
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
            ListenableBuilder(
              listenable: sl<ClientGeoContext>(),
              builder: (context, _) => AppTopNav(
                location: sl<ClientGeoContext>().displayLabel,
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
                    if (_profileBanner != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _profileBanner!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                        ),
                      ),
                    if (_profileLoading && _user == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_user != null)
                      ProfileHeaderSection(
                        avatarUrl: _user!.avatarUrl,
                        userName: _user!.displayName?.trim().isNotEmpty == true
                            ? _user!.displayName!.trim()
                            : 'Breathe user',
                        userEmail:
                            _user!.email.isNotEmpty ? _user!.email : '—',
                        badges: _filteredBadges(_user!),
                        onEditTap: _pickAndUploadAvatar,
                      )
                    else
                      Text(
                        'Sign in to see your profile.',
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    ProfileMenuCards(
                      healthPreferenceTags: _healthPreferenceTags(),
                      savedLocationsSubtitle: _savedLocationsSubtitle,
                      savedLocationBadges: _savedLocationBadges,
                      notificationsSubtitle: _notificationsEnabled
                          ? 'Push notifications on'
                          : 'Push notifications off',
                      notificationsEnabled: _notificationsEnabled,
                      onNotificationsToggle: (v) async {
                        setState(() => _notificationsEnabled = v);
                        try {
                          await sl<UserRepository>()
                              .patchNotificationSettings(enabled: v);
                        } catch (e) {
                          if (!context.mounted) return;
                          setState(() => _notificationsEnabled = !v);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Could not update: $e')),
                          );
                        }
                      },
                      onHealthPreferences: () async {
                        final updated = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(
                            builder: (_) => HealthPreferencesScreen(
                              initial: _health,
                            ),
                          ),
                        );
                        if (updated == true && mounted) {
                          try {
                            final h = await sl<UserRepository>()
                                .getHealthPreferences();
                            if (mounted) setState(() => _health = h);
                          } catch (_) {}
                        }
                      },
                      onSavedLocations: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const SavedLocationsScreen(),
                          ),
                        );
                        if (mounted) await _loadSavedLocationsPreview();
                      },
                      onHelpSupport: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
                        );
                      },
                    ),
                    SizedBox(height: context.verticalSpacing * 2),
                    // Archive section
                    _HeroSection(),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    if (_archiveLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else
                      _SummaryStatsSection(summary: _archiveSummary),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _PastJourneysSection(journeys: _journeys),
                    SizedBox(height: context.verticalSpacing * 1.5),
                    _LifetimePreservationCard(
                      preservation: _preservation,
                      onExport: () => _exportCarbonReport(context),
                    ),
                    SizedBox(height: context.verticalSpacing * 2),
                    // Logout at bottom
                    ProfileLogoutCard(
                      onLogout: () => _handleLogout(context),
                    ),
                    const ProfileFooter(),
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
}

class _HeroSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Archive',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your historical atmospheric journeys.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _SummaryStatsSection extends StatelessWidget {
  const _SummaryStatsSection({required this.summary});

  final ArchiveSummary summary;

  String get _distanceStr {
    final k = summary.totalDistanceKm;
    final s = k.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    final lead = s.length % 3;
    if (lead > 0) {
      buf.write(s.substring(0, lead));
    }
    for (var i = lead; i < s.length; i += 3) {
      if (buf.isNotEmpty) buf.write(',');
      buf.write(s.substring(i, i + 3));
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.width >= 700;
    final gapH = Responsive.scale(context.width, 8.0, 12.0);
    final gapV = context.verticalSpacing * 0.65;

    if (wide) {
      return Row(
        children: [
          Expanded(
            child: _StatCard(
              label: 'TOTAL DISTANCE',
              value: _distanceStr,
              unit: 'km',
              labelColor: AppColors.outline,
              valueColor: AppColors.onSurface,
              backgroundColor: AppColors.surfaceContainerLow,
            ),
          ),
          SizedBox(width: context.verticalSpacing),
          Expanded(
            child: _StatCard(
              label: 'AVG. AQI EXPOSURE',
              value: '${summary.avgAqiExposure}',
              unit: summary.avgAqiLabel,
              labelColor: AppColors.onPrimaryContainer,
              valueColor: AppColors.primary,
              backgroundColor:
                  AppColors.primaryContainer.withValues(alpha: 0.2),
            ),
          ),
          SizedBox(width: context.verticalSpacing),
          Expanded(
            child: _StatCard(
              label: 'ECO-IMPACT',
              value: summary.ecoGrade,
              unit: summary.ecoPercentile,
              labelColor: AppColors.secondary,
              valueColor: AppColors.secondary,
              backgroundColor:
                  AppColors.secondaryContainer.withValues(alpha: 0.3),
            ),
          ),
        ],
      );
    }

    // Phones (e.g. ~360–430dp): two tiles per row, eco as a slim full-width bar.
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatCard(
                  label: 'DISTANCE',
                  value: _distanceStr,
                  unit: 'km',
                  labelColor: AppColors.outline,
                  valueColor: AppColors.onSurface,
                  backgroundColor: AppColors.surfaceContainerLow,
                  compact: true,
                ),
              ),
              SizedBox(width: gapH),
              Expanded(
                child: _StatCard(
                  label: 'AVG. AQI',
                  value: '${summary.avgAqiExposure}',
                  unit: summary.avgAqiLabel,
                  labelColor: AppColors.onPrimaryContainer,
                  valueColor: AppColors.primary,
                  backgroundColor:
                      AppColors.primaryContainer.withValues(alpha: 0.2),
                  compact: true,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gapV),
        _StatCard(
          label: 'ECO-IMPACT',
          value: summary.ecoGrade,
          unit: summary.ecoPercentile,
          labelColor: AppColors.secondary,
          valueColor: AppColors.secondary,
          backgroundColor:
              AppColors.secondaryContainer.withValues(alpha: 0.3),
          compact: true,
          horizontalBar: true,
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.labelColor,
    required this.valueColor,
    required this.backgroundColor,
    this.compact = false,
    this.horizontalBar = false,
  });

  final String label;
  final String value;
  final String unit;
  final Color labelColor;
  final Color valueColor;
  final Color backgroundColor;
  final bool compact;
  final bool horizontalBar;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    final pad = compact
        ? EdgeInsets.symmetric(
            horizontal: Responsive.scale(context.width, 10, 14),
            vertical: compact && horizontalBar ? 10 : 12,
          )
        : EdgeInsets.all(context.cardPadding);
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: labelColor,
          fontWeight: FontWeight.w700,
          letterSpacing: compact ? 1.1 : 1.5,
          fontSize: compact ? 10 : null,
        );
    final valueStyle = Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: valueColor,
          fontSize: compact
              ? Responsive.scale(context.width, 22, 26)
              : null,
        );
    final unitStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: valueColor.withValues(alpha: 0.9),
          fontSize: compact ? 13 : null,
          fontWeight: compact ? FontWeight.w600 : null,
        );

    final valueRow = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: horizontalBar ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(value, style: valueStyle),
          const SizedBox(width: 4),
          Text(unit, style: unitStyle),
        ],
      ),
    );

    if (horizontalBar) {
      return Container(
        padding: pad,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(label, style: labelStyle),
            ),
            Flexible(
              flex: 0,
              child: valueRow,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: pad,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: labelStyle),
          SizedBox(height: compact ? 6 : 12),
          valueRow,
        ],
      ),
    );
  }
}

class _PastJourneysSection extends StatelessWidget {
  const _PastJourneysSection({required this.journeys});

  final List<ArchiveJourneyItem> journeys;

  static Color _colorFor(String? key) {
    switch (key) {
      case 'tertiary':
        return AppColors.tertiary;
      case 'error':
        return AppColors.error;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PAST JOURNEYS',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.outline,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
        ),
        SizedBox(height: context.verticalSpacing),
        if (journeys.isEmpty)
          Text(
            'No completed journeys yet.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
          )
        else
          ...journeys.map(
            (j) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _PastJourneyCard(
                name: j.location,
                dates: j.dates,
                aqi: j.aqi,
                impact: j.ecoScore,
                aqiColor: _colorFor(j.aqiColor),
                tripTitle: j.tripTitle,
                radius: context.cardRadius,
                onViewLog: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TripLogDetailsScreen(journeyId: j.id),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// Muted eco arc (home-style) for past journeys — reads as history, not live status.
class _ArchivedEcoGaugePanel extends StatelessWidget {
  const _ArchivedEcoGaugePanel({
    required this.ecoScore,
    required this.radius,
    required this.compact,
  });

  final int ecoScore;
  final double radius;
  final bool compact;

  static const Color _mutedProgress = Color(0xFF5A7D62);
  static const Color _panelTint = Color(0xFFE8ECED);

  @override
  Widget build(BuildContext context) {
    final score = ecoScore.clamp(0, 100);
    final gaugeSize = compact
        ? 64.0
        : Responsive.scale(context.width, 88.0, 104.0);
    final panelHeight = compact ? 96.0 : 118.0;
    final sideWidth = compact ? 128.0 : double.infinity;

    return SizedBox(
      width: sideWidth,
      height: panelHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _panelTint,
          borderRadius: BorderRadius.circular(radius * 0.5),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius * 0.5),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                right: -8,
                bottom: -12,
                child: Icon(
                  Icons.history,
                  size: compact ? 72 : 96,
                  color: AppColors.outline.withValues(alpha: 0.08),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 12,
                  vertical: compact ? 6 : 8,
                ),
                child: Column(
                  crossAxisAlignment: compact
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 13,
                          color: AppColors.onSurfaceVariant.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'ARCHIVED',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                                fontSize: 10,
                              ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: gaugeSize,
                          height: gaugeSize,
                          child: CustomPaint(
                            painter: _ArchivedArcPainter(
                              value: score.toDouble(),
                              maxValue: 100,
                              trackColor: AppColors.outlineVariant
                                  .withValues(alpha: 0.45),
                              progressColor: _mutedProgress,
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'ECO',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: AppColors.onSurfaceVariant,
                                          letterSpacing: 1.1,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 9,
                                        ),
                                  ),
                                  Text(
                                    '$score',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.onSurfaceVariant,
                                          height: 1,
                                          fontSize: compact ? 22 : 28,
                                        ),
                                  ),
                                  Text(
                                    '/ 100',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: AppColors.outline,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 10,
                                        ),
                                  ),
                                ],
                              ),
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

class _ArchivedArcPainter extends CustomPainter {
  _ArchivedArcPainter({
    required this.value,
    required this.maxValue,
    required this.trackColor,
    required this.progressColor,
  });

  final double value;
  final double maxValue;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    const strokeWidth = 3.0;
    const trackWidth = 1.5;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = trackWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final progressPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    const sweepAngle = 270 * (math.pi / 180);
    const startAngle = -90 * (math.pi / 180);
    final progressSweep =
        sweepAngle * ((value / maxValue).clamp(0.0, 1.0));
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
    canvas.drawCircle(dotOffset, 3, Paint()..color = progressColor);
  }

  @override
  bool shouldRepaint(covariant _ArchivedArcPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor;
}

class _PastJourneyCard extends StatelessWidget {
  const _PastJourneyCard({
    required this.name,
    required this.dates,
    required this.aqi,
    required this.impact,
    required this.aqiColor,
    required this.tripTitle,
    required this.radius,
    required this.onViewLog,
  });

  final String name;
  final String dates;
  final int aqi;
  final int impact;
  final Color aqiColor;
  final String tripTitle;
  final double radius;
  final VoidCallback onViewLog;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: context.width >= 700
          ? Row(
              children: [
                _ArchivedEcoGaugePanel(
                  ecoScore: impact,
                  radius: radius,
                  compact: true,
                ),
                SizedBox(width: context.cardPadding),
                Expanded(child: _buildContent(context)),
                _ViewLogButton(onPressed: onViewLog),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ArchivedEcoGaugePanel(
                  ecoScore: impact,
                  radius: radius,
                  compact: false,
                ),
                SizedBox(height: context.cardPadding),
                _buildContent(context),
                SizedBox(height: context.cardPadding),
                _ViewLogButton(onPressed: onViewLog),
              ],
            ),
    );
  }

  Widget _buildContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          dates,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.outline,
              ),
        ),
        SizedBox(height: context.cardPadding * 0.5),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.air, color: aqiColor, size: 18),
                const SizedBox(width: 6),
                Text(
                  '$aqi AQI',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.eco, color: AppColors.secondary, size: 18),
                const SizedBox(width: 6),
                Text(
                  '$impact/100 Impact',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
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

class _ViewLogButton extends StatelessWidget {
  const _ViewLogButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: AppColors.surfaceContainerHigh,
        foregroundColor: AppColors.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      child: Text(
        'VIEW LOG',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
            ),
      ),
    );
  }
}

class _LifetimePreservationCard extends StatelessWidget {
  const _LifetimePreservationCard({
    required this.preservation,
    required this.onExport,
  });

  final ArchivePreservation preservation;
  final VoidCallback onExport;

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
            AppColors.secondary.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        children: [
          Icon(Icons.eco, color: AppColors.primary, size: 40),
          SizedBox(height: context.cardPadding),
          Text(
            'Lifetime Preservation',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            preservation.message.isNotEmpty
                ? preservation.message
                : 'Complete eco-friendly trips to track your carbon preservation.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  height: 1.5,
                ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: context.cardPadding),
          FilledButton(
            onPressed: onExport,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'EXPORT FULL CARBON REPORT',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
