import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';

/// Bento-style menu cards: Health Preferences, Saved Locations,
/// Notification Settings, Help & Support.
class ProfileMenuCards extends StatelessWidget {
  const ProfileMenuCards({
    super.key,
    this.onHealthPreferences,
    this.onSavedLocations,
    this.onNotificationSettings,
    this.onHelpSupport,
    this.notificationsEnabled = true,
    this.onNotificationsToggle,
    this.healthPreferenceTags = const [],
    this.notificationsSubtitle,
    required this.savedLocationsSubtitle,
    this.savedLocationBadges = const [],
  });

  final VoidCallback? onHealthPreferences;
  final VoidCallback? onSavedLocations;
  final VoidCallback? onNotificationSettings;
  final VoidCallback? onHelpSupport;
  final bool notificationsEnabled;
  final ValueChanged<bool>? onNotificationsToggle;
  /// Active health prefs from `GET /users/me/health-preferences`.
  final List<String> healthPreferenceTags;
  final String? notificationsSubtitle;
  /// From `GET /locations/saved` (count / status line).
  final String savedLocationsSubtitle;
  /// Short labels for badge row (e.g. initials), max ~3 shown in UI.
  final List<String> savedLocationBadges;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    final padding = context.cardPadding;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: _HealthPreferencesCard(
                      radius: radius,
                      padding: padding,
                      onTap: onHealthPreferences,
                      tags: healthPreferenceTags,
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: _SavedLocationsCard(
                      radius: radius,
                      padding: padding,
                      subtitle: savedLocationsSubtitle,
                      badgeLabels: savedLocationBadges,
                      onTap: onSavedLocations,
                    ),
                  ),
                ],
              )
            else
              _HealthPreferencesCard(
                radius: radius,
                padding: padding,
                onTap: onHealthPreferences,
                tags: healthPreferenceTags,
              ),
            if (isWide) const SizedBox(height: 24),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _NotificationSettingsCard(
                      radius: radius,
                      padding: padding,
                      onTap: onNotificationSettings,
                      enabled: notificationsEnabled,
                      onToggle: onNotificationsToggle,
                      subtitle: notificationsSubtitle,
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: _HelpSupportCard(
                      radius: radius,
                      padding: padding,
                      onTap: onHelpSupport,
                    ),
                  ),
                ],
              )
            else ...[
              const SizedBox(height: 24),
              _SavedLocationsCard(
                radius: radius,
                padding: padding,
                subtitle: savedLocationsSubtitle,
                badgeLabels: savedLocationBadges,
                onTap: onSavedLocations,
              ),
              const SizedBox(height: 24),
              _NotificationSettingsCard(
                radius: radius,
                padding: padding,
                onTap: onNotificationSettings,
                enabled: notificationsEnabled,
                onToggle: onNotificationsToggle,
                subtitle: notificationsSubtitle,
              ),
              const SizedBox(height: 24),
              _HelpSupportCard(
                radius: radius,
                padding: padding,
                onTap: onHelpSupport,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MenuCardBase extends StatelessWidget {
  const _MenuCardBase({
    required this.radius,
    required this.padding,
    required this.icon,
    required this.iconBgColor,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });

  final double radius;
  final double padding;
  final IconData icon;
  final Color iconBgColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: iconBgColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, size: 28, color: iconBgColor),
                  ),
                  trailing ?? const SizedBox.shrink(),
                ],
              ),
              SizedBox(height: padding * 0.75),
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onSurface,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HealthPreferencesCard extends StatelessWidget {
  const _HealthPreferencesCard({
    required this.radius,
    required this.padding,
    this.onTap,
    this.tags = const [],
  });

  final double radius;
  final double padding;
  final VoidCallback? onTap;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.health_and_safety,
                      size: 28,
                      color: AppColors.primary,
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
                ],
              ),
              SizedBox(height: padding * 0.75),
              Text(
                'Health Preferences',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onSurface,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Personalize your triggers and alerts to receive customized health advice based on air conditions.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tags.isEmpty
                    ? [
                        _TagChip(label: 'Tap to configure'),
                      ]
                    : tags.map((t) => _TagChip(label: t)).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _SavedLocationsCard extends StatelessWidget {
  const _SavedLocationsCard({
    required this.radius,
    required this.padding,
    required this.subtitle,
    this.badgeLabels = const [],
    this.onTap,
  });

  final double radius;
  final double padding;
  final String subtitle;
  final List<String> badgeLabels;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.bookmarks,
                      size: 28,
                      color: AppColors.secondary,
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
                ],
              ),
              SizedBox(height: padding * 0.75),
              Text(
                'Saved Locations',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onSurface,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
              ),
              if (badgeLabels.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 4,
                  children: badgeLabels
                      .map((c) => _ZoneBadge(label: c))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoneBadge extends StatelessWidget {
  const _ZoneBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.surfaceContainerLowest,
          width: 4,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 10,
              color: AppColors.onSurface,
            ),
      ),
    );
  }
}

class _NotificationSettingsCard extends StatelessWidget {
  const _NotificationSettingsCard({
    required this.radius,
    required this.padding,
    this.onTap,
    required this.enabled,
    this.onToggle,
    this.subtitle,
  });

  final double radius;
  final double padding;
  final VoidCallback? onTap;
  final bool enabled;
  final ValueChanged<bool>? onToggle;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.tertiary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.notifications_active,
                      size: 28,
                      color: AppColors.tertiary,
                    ),
                  ),
                  Switch.adaptive(
                    value: enabled,
                    onChanged: onToggle ?? (_) {},
                    activeTrackColor: AppColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AppColors.primary,
                  ),
                ],
              ),
              SizedBox(height: padding * 0.75),
              Text(
                'Notification Settings',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onSurface,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle ??
                    (enabled
                        ? 'Push notifications on'
                        : 'Push notifications off'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelpSupportCard extends StatelessWidget {
  const _HelpSupportCard({
    required this.radius,
    required this.padding,
    this.onTap,
  });

  final double radius;
  final double padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _MenuCardBase(
      radius: radius,
      padding: padding,
      icon: Icons.help_center,
      iconBgColor: AppColors.outlineVariant,
      title: 'Help & Support',
      subtitle: 'FAQs and 24/7 Concierge',
      onTap: onTap,
      trailing: Icon(Icons.open_in_new, color: AppColors.onSurfaceVariant, size: 20),
    );
  }
}
