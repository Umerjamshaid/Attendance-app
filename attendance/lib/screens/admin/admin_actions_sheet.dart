import 'package:attendance/config/app_icons.dart';
import 'package:attendance/config/app_theme.dart';
import 'package:attendance/widgets/user-profile/profile_menu_item.dart';
import 'package:attendance/widgets/user-profile/profile_section_card.dart';
import 'package:flutter/material.dart';

Future<void> showAdminActionsSheet(
  BuildContext context, {
  VoidCallback? onEmployees,
  VoidCallback? onReports,
  VoidCallback? onAudit,
}) async {
  if (onEmployees == null && onReports == null && onAudit == null) return;
  final action = await showModalBottomSheet<VoidCallback>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(ProfileUi.sheetRadius),
      ),
    ),
    builder: (sheet) => Scrollbar(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(sheet).bottom + 8,
        ),
        child: ProfileSectionCard(
          label: 'Admin tools',
          children: [
            if (onEmployees != null)
              ProfileMenuItem(
                icon: AppIcons.users,
                title: 'Manage employees',
                subtitle: 'Invite, remove and review staff',
                onTap: () => Navigator.pop(sheet, onEmployees),
              ),
            if (onReports != null)
              ProfileMenuItem(
                icon: AppIcons.download,
                title: 'Attendance reports',
                subtitle: 'Export your office records',
                onTap: () => Navigator.pop(sheet, onReports),
              ),
            if (onAudit != null)
              ProfileMenuItem(
                icon: AppIcons.history,
                title: 'Audit log',
                subtitle: 'Access, roles and office settings',
                onTap: () => Navigator.pop(sheet, onAudit),
              ),
          ],
        ),
      ),
    ),
  );
  if (context.mounted) action?.call();
}
