import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../models/employees_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/company_backend.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/user-profile/profile_menu_item.dart';
import 'account_edit_screen.dart';
import 'profile_photo_editor.dart';

Future<T?> _editorSheet<T>(
  BuildContext context,
  Widget child, {
  bool allowDrag = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    // Drag dismissal pops directly, bypassing the editors' PopScope guards.
    enableDrag: allowDrag,
    showDragHandle: allowDrag,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 260),
            reverseDuration: Duration(milliseconds: 220),
          ),
    builder: (_) => child,
  );
}

enum _Action { name, description, photo }

Future<void> showProfileOptions(BuildContext context, Employee user) async {
  final action = await _editorSheet<_Action>(
    context,
    Builder(
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProfileMenuItem(
                icon: AppIcons.idBadge2,
                title: 'Display name',
                onTap: () => Navigator.pop(sheet, _Action.name),
              ),
              ProfileMenuItem(
                icon: AppIcons.edit,
                title: 'Profile description',
                onTap: () => Navigator.pop(sheet, _Action.description),
              ),
              ProfileMenuItem(
                icon: AppIcons.camera,
                title: 'Profile photo',
                onTap: () => Navigator.pop(sheet, _Action.photo),
              ),
            ],
          ),
        ),
      ),
    ),
    allowDrag: true,
  );
  if (!context.mounted || action == null) return;
  if (action == _Action.photo) {
    await showProfilePhoto(context, user);
  } else {
    await showProfileField(
      context,
      user,
      action == _Action.name ? ProfileField.name : ProfileField.description,
    );
  }
}

Future<void> showProfileField(
  BuildContext context,
  Employee user,
  ProfileField field,
) async {
  final auth = context.read<AuthProvider>();
  final scope = auth.officeScopeKey;
  final name = field == ProfileField.name;
  final title = name ? 'Display name' : 'Profile description';
  final saved = await _editorSheet<bool>(
    context,
    AccountEditScreen(
      title: title,
      label: name ? 'Your name' : 'A little about you',
      initialValue: name ? user.name : user.headline ?? '',
      profileField: field,
      onSave: (value) async {
        if (auth.officeScopeKey != scope ||
            auth.currentUser?.id != user.id ||
            auth.isPreview) {
          throw const CompanyException('Profile editing is unavailable.');
        }
        await auth.updateProfile(
          name: name ? value : null,
          headline: name ? null : value,
        );
      },
    ),
  );
  if (saved == true && context.mounted) {
    AppToast.of(context).showSnackBar(
      const SnackBar(content: Text('Profile saved.')),
      kind: ToastKind.success,
    );
  }
}

Future<void> showProfilePhoto(BuildContext context, Employee user) async {
  final profile = context.read<ProfileProvider>();
  if (profile.backend?.isPreview ?? false) {
    AppToast.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profile editing is unavailable in the preview.'),
      ),
    );
    return;
  }
  final saved = await _editorSheet<bool>(
    context,
    ProfilePhotoEditor(
      profile: profile,
      user: user,
      active: () =>
          context.mounted &&
          identical(context.read<ProfileProvider>(), profile) &&
          context.read<AuthProvider?>()?.currentUser?.id == user.id,
    ),
  );
  if (saved == true && context.mounted) {
    AppToast.of(context).showSnackBar(
      const SnackBar(content: Text('Profile photo saved.')),
      kind: ToastKind.success,
    );
  }
}
