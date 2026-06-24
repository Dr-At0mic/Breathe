import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Editorial footer with app version and encryption notice.
class ProfileFooter extends StatelessWidget {
  const ProfileFooter({
    super.key,
    this.version = 'v2.4.0',
  });

  final String version;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'AURA PURITAS PROTOCOL $version',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant.withValues(alpha: 0.4),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Breathe easy • Encryption Active • Data anonymized for scientific research',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant.withValues(alpha: 0.35),
                  fontSize: 10,
                ),
          ),
        ],
      ),
    );
  }
}
