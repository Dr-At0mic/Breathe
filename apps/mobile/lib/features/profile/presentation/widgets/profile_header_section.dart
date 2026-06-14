import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/safe_network_image.dart';
import '../../../../core/utils/avatar_debug_log.dart';
import '../../../../core/utils/avatar_display_url.dart';
import '../../../../core/utils/responsive.dart';

/// Hero profile section with avatar, name, email, and optional badges.
class ProfileHeaderSection extends StatelessWidget {
  const ProfileHeaderSection({
    super.key,
    required this.userName,
    required this.userEmail,
    this.avatarUrl,
    this.badges = const [],
    this.onEditTap,
  });

  final String? avatarUrl;
  final String userName;
  final String userEmail;
  final List<String> badges;
  final VoidCallback? onEditTap;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatar(context, radius, isWide),
              const SizedBox(width: 40),
              Expanded(
                child: _buildProfileInfo(context, isWide),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildAvatar(context, radius, isWide),
            const SizedBox(height: 24),
            _buildProfileInfo(context, isWide),
          ],
        );
      },
    );
  }

  Widget _buildProfileInfo(BuildContext context, bool isWide) {
    return Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          userName,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onSurface,
              ),
          textAlign: isWide ? TextAlign.left : TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          userEmail,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
          textAlign: isWide ? TextAlign.left : TextAlign.center,
        ),
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: badges.map((b) => _BadgeChip(label: b)).toList(),
          ),
        ],
      ],
    );
  }

  static const _networkHeaders = {
    'User-Agent': 'Breathe-Mobile/1.0 (Flutter; profile image)',
  };

  Widget _buildAvatar(BuildContext context, double radius, bool isWide) {
    final size = isWide ? 128.0 : 96.0;
    final displayUrl = avatarUrlForDisplay(avatarUrl);
    logAvatarDebug(
      'ProfileHeader build: prop avatarUrl="$avatarUrl" → displayUrl=${displayUrl ?? "null"}',
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: AppColors.surfaceContainerLowest,
              width: 4,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: displayUrl != null
              ? SafeNetworkImage(
                  uri: displayUrl,
                  fit: BoxFit.cover,
                  headers: _networkHeaders,
                  errorBuilder: (context, error, stackTrace) {
                    logAvatarDebug(
                      'SafeNetworkImage FAILED url="$displayUrl"\n'
                      '  error=$error',
                    );
                    return _buildPlaceholder();
                  },
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                  loadingProgress.expectedTotalBytes!
                              : null,
                        ),
                      ),
                    );
                  },
                )
              : _buildPlaceholder(),
        ),
        Positioned(
          bottom: -4,
          right: -4,
          child: Material(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onEditTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.background, width: 4),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.edit,
                  size: 20,
                  color: AppColors.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: AppColors.surfaceContainerHigh,
      child: Icon(
        Icons.person,
        size: 48,
        color: AppColors.outlineVariant,
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.secondaryContainer,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.secondary,
            ),
      ),
    );
  }
}
