import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';

/// Log Out card with destructive styling.
/// Securely end session action.
class ProfileLogoutCard extends StatelessWidget {
  const ProfileLogoutCard({
    super.key,
    this.onLogout,
  });

  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final radius = context.cardRadius * 1.5;
    return Material(
      color: AppColors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onLogout,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.all(context.cardPadding * 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.logout,
                  size: 28,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Log Out',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.error,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Securely end your session',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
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
