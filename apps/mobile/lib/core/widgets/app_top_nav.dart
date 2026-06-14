import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/responsive.dart';

/// Shared top navigation bar for Home, Trips, and Profile screens.
class AppTopNav extends StatelessWidget {
  const AppTopNav({
    super.key,
    this.location = 'New York, NY',
    this.onNotificationsTap,
  });

  final String location;
  final VoidCallback? onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      floating: true,
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleSpacing: context.horizontalPadding,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.location_on, color: AppColors.primary, size: 24),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              location,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: EdgeInsets.only(right: context.horizontalPadding * 0.5),
          child: IconButton(
            onPressed: onNotificationsTap,
            icon: Icon(Icons.notifications_outlined, color: AppColors.outline),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.all(8),
            ),
          ),
        ),
      ],
    );
  }
}
