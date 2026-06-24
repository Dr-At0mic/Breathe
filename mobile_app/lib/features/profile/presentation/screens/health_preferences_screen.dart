import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/health_preferences.dart';
import '../../../../data/repositories/user_repository.dart';

/// Health preferences from `GET`/`PATCH` `/users/me/health-preferences`.
class HealthPreferencesScreen extends StatefulWidget {
  const HealthPreferencesScreen({super.key, this.initial});

  final HealthPreferences? initial;

  @override
  State<HealthPreferencesScreen> createState() =>
      _HealthPreferencesScreenState();
}

class _HealthPreferencesScreenState extends State<HealthPreferencesScreen> {
  late bool _pollenEnabled;
  late bool _asthmaEnabled;
  late bool _uvEnabled;
  late bool _pm25Enabled;
  late bool _auraFromServer;

  bool _loading = true;
  bool _saving = false;

  /// Intro copy ("Personalized care" / tailoring alerts) — shown by default; help icon toggles.
  bool _introHeroVisible = true;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _pollenEnabled = i?.pollen ?? false;
    _asthmaEnabled = i?.asthmaFriendly ?? false;
    _uvEnabled = i?.uv ?? false;
    _pm25Enabled = i?.pm25 ?? false;
    _auraFromServer = i?.auraInsightEnabled ?? true;
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final h = await sl<UserRepository>().getHealthPreferences();
      if (!mounted) return;
      setState(() {
        _pollenEnabled = h.pollen;
        _asthmaEnabled = h.asthmaFriendly;
        _uvEnabled = h.uv;
        _pm25Enabled = h.pm25;
        _auraFromServer = h.auraInsightEnabled;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load health preferences')),
        );
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await sl<UserRepository>().patchHealthPreferences(
        HealthPreferences(
          pollen: _pollenEnabled,
          asthmaFriendly: _asthmaEnabled,
          uv: _uvEnabled,
          pm25: _pm25Enabled,
          auraInsightEnabled: _auraFromServer,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preferences updated')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
            if (_loading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.horizontalPadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: context.verticalSpacing),
                      if (_introHeroVisible) ...[
                        const _HeroSection(),
                        SizedBox(height: context.verticalSpacing),
                      ],
                      _PreferencesList(
                        pollenEnabled: _pollenEnabled,
                        asthmaEnabled: _asthmaEnabled,
                        uvEnabled: _uvEnabled,
                        pm25Enabled: _pm25Enabled,
                        onPollenChanged: (v) =>
                            setState(() => _pollenEnabled = v),
                        onAsthmaChanged: (v) =>
                            setState(() => _asthmaEnabled = v),
                        onUvChanged: (v) => setState(() => _uvEnabled = v),
                        onPm25Changed: (v) => setState(() => _pm25Enabled = v),
                      ),
                      SizedBox(height: context.verticalSpacing),
                      _AuraInsightCard(
                        enabled: _auraFromServer,
                        onChanged: (v) => setState(() => _auraFromServer = v),
                      ),
                      SizedBox(height: context.verticalSpacing),
                      _UpdateButton(
                        onPressed: _saving ? null : _save,
                        busy: _saving,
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
        'Health Preferences',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
      ),
      centerTitle: true,
      actions: [
        IconButton(
          tooltip: _introHeroVisible
              ? 'Hide introduction'
              : 'Show introduction',
          onPressed: () {
            setState(() => _introHeroVisible = !_introHeroVisible);
          },
          icon: Icon(
            _introHeroVisible ? Icons.help : Icons.help_outline,
            color: _introHeroVisible ? AppColors.primary : AppColors.tertiary,
          ),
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
          'PERSONALIZED CARE',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.tertiary,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
                fontSize: 10,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tailor your atmospheric alerts.',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onSurface,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'Select the environmental factors that impact your well-being. '
          'The app will use these for recommendations and notifications when you are signed in.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
                height: 1.5,
              ),
        ),
      ],
    );
  }
}

class _PreferencesList extends StatelessWidget {
  const _PreferencesList({
    required this.pollenEnabled,
    required this.asthmaEnabled,
    required this.uvEnabled,
    required this.pm25Enabled,
    required this.onPollenChanged,
    required this.onAsthmaChanged,
    required this.onUvChanged,
    required this.onPm25Changed,
  });

  final bool pollenEnabled;
  final bool asthmaEnabled;
  final bool uvEnabled;
  final bool pm25Enabled;
  final ValueChanged<bool> onPollenChanged;
  final ValueChanged<bool> onAsthmaChanged;
  final ValueChanged<bool> onUvChanged;
  final ValueChanged<bool> onPm25Changed;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return Column(
      children: [
        _PreferenceCard(
          icon: Icons.grass,
          iconBgColor: AppColors.primaryContainer,
          iconColor: AppColors.primary,
          title: 'Pollen',
          subtitle:
              'Receive alerts when tree or grass pollen counts exceed safe thresholds.',
          enabled: pollenEnabled,
          onChanged: onPollenChanged,
          radius: radius,
        ),
        const SizedBox(height: 16),
        _PreferenceCard(
          icon: Icons.monitor_heart_outlined,
          iconBgColor: AppColors.tertiaryContainer,
          iconColor: AppColors.tertiary,
          title: 'Asthma friendly',
          subtitle:
              'Extra guidance when air quality may affect sensitive airways.',
          enabled: asthmaEnabled,
          onChanged: onAsthmaChanged,
          radius: radius,
        ),
        const SizedBox(height: 16),
        _PreferenceCard(
          icon: Icons.wb_sunny_outlined,
          iconBgColor: AppColors.secondaryContainer,
          iconColor: AppColors.secondary,
          title: 'UV exposure',
          subtitle:
              'Real-time alerts for high UV indices to protect skin and eye health.',
          enabled: uvEnabled,
          onChanged: onUvChanged,
          radius: radius,
        ),
        const SizedBox(height: 16),
        _PreferenceCard(
          icon: Icons.cloud,
          iconBgColor: AppColors.errorContainer.withValues(alpha: 0.3),
          iconColor: AppColors.error,
          title: 'PM2.5',
          subtitle:
              'Notifications for fine particulate matter above recommended limits.',
          enabled: pm25Enabled,
          onChanged: onPm25Changed,
          radius: radius,
        ),
      ],
    );
  }
}

class _PreferenceCard extends StatelessWidget {
  const _PreferenceCard({
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onChanged,
    required this.radius,
  });

  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool enabled;
  final ValueChanged<bool> onChanged;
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
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconBgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 24),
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
          Switch.adaptive(
            value: enabled,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary.withValues(alpha: 0.5),
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

class _AuraInsightCard extends StatelessWidget {
  const _AuraInsightCard({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return Container(
      padding: EdgeInsets.all(context.cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.auto_awesome, color: AppColors.primary, size: 24),
          ),
          SizedBox(width: context.cardPadding),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aura Insight',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.onSurface,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  enabled
                      ? 'Richer air-quality tips (when your backend supports LLM/cache). '
                          'Includes smart alert suppression in safe zones.'
                      : 'Standard template guidance only (`insights.source`: aura_off). '
                          'No LLM enrichment for this account.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        height: 1.45,
                      ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: enabled,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary.withValues(alpha: 0.5),
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

class _UpdateButton extends StatelessWidget {
  const _UpdateButton({required this.onPressed, required this.busy});

  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        padding: const EdgeInsets.symmetric(vertical: 20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.onPrimary,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Text(
            'Update my preferences',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onPrimary,
                ),
          ),
          if (!busy) ...[
            const SizedBox(width: 8),
            Icon(Icons.check_circle, color: AppColors.onPrimary, size: 20),
          ],
        ],
      ),
    );
  }
}
