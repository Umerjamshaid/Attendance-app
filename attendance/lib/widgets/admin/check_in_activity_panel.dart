import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:portal_labs/portal_labs.dart' as portal;
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../config/app_theme.dart';
import '../../providers/admin_activity_provider.dart';
import '../../services/company_backend.dart';
import '../user-profile/profile_menu_item.dart';
import '../user-profile/profile_section_card.dart';

/// The dashboard previews unread rows; the inbox owns the read action.
class CheckInActivityPanel extends StatelessWidget {
  const CheckInActivityPanel({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final feed = context.watch<AdminActivityProvider?>();
    if (feed == null || feed.error is CompanyAccessException) {
      return const SizedBox.shrink();
    }
    if (feed.error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          ProfileUi.gutter,
          12,
          ProfileUi.gutter,
          0,
        ),
        child: FilledButton.tonalIcon(
          onPressed: feed.loading ? null : feed.refresh,
          icon: const Icon(AppIcons.refresh, size: 18),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          label: Text(
            feed.loading
                ? 'Syncing check-ins'
                : 'Check-ins unavailable. Tap to retry',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (!feed.hasUnread) return const SizedBox.shrink();
    final unread = feed.rows.where(feed.isUnread).toList();
    final colors = context.colors;
    final time = DateFormat.jm();
    final date = DateFormat.MMMd();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ProfileUi.gutter,
        12,
        ProfileUi.gutter,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The package header has a fixed height and a plural-only title.
          if (unread.length == 1 ||
              constraints.maxWidth < 316 ||
              MediaQuery.textScalerOf(context).scale(18) > 20 ||
              MediaQuery.disableAnimationsOf(context) ||
              MediaQuery.accessibleNavigationOf(context)) {
            final latest = unread.first;
            return Material(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(ProfileUi.cardRadius),
              clipBehavior: Clip.antiAlias,
              child: ProfileMenuItem(
                icon: AppIcons.bell,
                title: unread.length == 1
                    ? '${latest.employeeName} checked in'
                    : '${unread.length} unread check-ins',
                subtitle: unread.length == 1
                    ? '${date.format(latest.receivedAt)} · ${time.format(latest.receivedAt)}'
                    : 'Latest: ${latest.employeeName}',
                onTap: onOpen,
              ),
            );
          }

          // Bound the preview: Portal Labs staggers each tile by 0.1.
          const limit = 5;
          final accent = Color.alphaBlend(
            colors.primary.withValues(alpha: .68),
            Colors.black,
          );
          return portal.CollapsibleNotificationPanel(
            headerIcon: AppIcons.bell,
            collapsedSubtitle: unread.length > limit
                ? 'Latest of ${unread.length} unread'
                : 'Unread check-ins',
            style: portal.CollapsibleNotificationPanelStyle(
              backgroundColor: colors.surfaceContainerLow,
              titleColor: colors.onSurface,
              subtitleColor: colors.onSurface,
              descriptionColor: colors.onSurface,
              dividerColor: colors.outlineVariant,
              borderRadius: ProfileUi.cardRadius,
              iconGradientColors: [
                accent,
                Color.lerp(accent, Colors.black, .24)!,
              ],
              boxShadow: const [],
            ),
            items: [
              for (final row in unread.take(limit))
                portal.NotificationItem(
                  id: row.id,
                  icon: AppIcons.circleCheck,
                  title: time.format(row.receivedAt),
                  timestamp: date.format(row.receivedAt),
                  description: row.employeeName,
                ),
            ],
            onItemTap: (_) => onOpen(),
          );
        },
      ),
    );
  }
}
