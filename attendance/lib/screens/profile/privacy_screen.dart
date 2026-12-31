import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_toast.dart';
import 'settings_layout.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  late var _permissions = _readPermissions();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshPermissions);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<List<PermissionStatus>> _readPermissions() => Future.wait([
    Permission.locationWhenInUse.status,
    Permission.camera.status,
  ]);

  void _refreshPermissions() => setState(() {
    _permissions = _readPermissions();
  });

  void _feedback(String message) {
    if (!mounted) return;
    AppToast.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPermissions() async {
    try {
      if (await openAppSettings()) return;
    } catch (_) {
      // The platform may not provide an app settings destination.
    }
    _feedback('Could not open device settings.');
  }

  String _permissionLabel(
    AsyncSnapshot<List<PermissionStatus>> snapshot,
    int index,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return 'Checking access...';
    }
    if (!snapshot.hasData) return 'Status unavailable';
    return switch (snapshot.data![index]) {
      PermissionStatus.granted => 'Allowed',
      PermissionStatus.limited => 'Limited access',
      PermissionStatus.restricted => 'Restricted',
      PermissionStatus.provisional => 'Provisionally allowed',
      PermissionStatus.denied ||
      PermissionStatus.permanentlyDenied => 'Not allowed',
    };
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return SettingsLayout(
      title: 'Privacy & security',
      children: [
        FutureBuilder(
          future: _permissions,
          builder: (context, snapshot) => SettingsSection(
            title: 'Device access',
            rows: [
              _PermissionRow(
                AppIcons.currentLocation,
                'Location',
                _permissionLabel(snapshot, 0),
              ),
              _PermissionRow(
                AppIcons.camera,
                'Camera',
                _permissionLabel(snapshot, 1),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _openPermissions,
                    icon: const Icon(AppIcons.settings, size: 19),
                    label: const Text(
                      'Open system settings',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SettingsSection(
          title: 'Your check-in data',
          rows: [
            const _PolicyRow(
              AppIcons.moodSmile,
              'Check-in photo',
              'You take a photo when you check in. It helps your office verify who submitted the record. It is not used for advertising or profiling.',
            ),
            const _PolicyRow(
              AppIcons.mapPin,
              'Location at check-in',
              'Your office receives your location with the check-in. The app checks the location for accuracy and signs of a simulated position. It does not track you in the background.',
            ),
            const _PolicyRow(
              AppIcons.cloudCheck,
              'What gets sent?',
              'Your employee ID, check-in time, device details, photo and location go to your office’s attendance service.',
            ),
            _PolicyRow(
              AppIcons.shieldLock,
              'Who can see it?',
              auth.isPublicBuild
                  ? 'Active admins in your office can review your photo and precise location. A photo link can stay valid for up to one minute.'
                  : 'Your organization controls access to attendance records. Ask your administrator who can review your submissions.',
            ),
            _PolicyRow(
              AppIcons.clock,
              'How long is it kept?',
              auth.isPublicBuild
                  ? 'Your office plan sets how long photos and precise locations are kept. Scheduled cleanup removes expired evidence. Basic check-in history remains.'
                  : 'Your organization sets the retention period. Ask your administrator when photos and location data are removed.',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            auth.isPreview ? 'Demo mode does not upload attendance data.' : 'Contact your office administrator to review, correct or request deletion of a record.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow(this.icon, this.label, this.status);

  final IconData icon;
  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            Icon(icon, size: 21),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text(label, style: theme.textTheme.bodyLarge),
                  Text(
                    status,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PolicyRow extends StatelessWidget {
  const _PolicyRow(this.icon, this.title, this.details);

  final IconData icon;
  final String title;
  final String details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      expansionAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      textColor: theme.colorScheme.onSurface,
      iconColor: theme.colorScheme.tertiary,
      leading: Icon(icon, size: 21),
      title: Text(title, style: theme.textTheme.bodyLarge),
      children: [
        Text(
          details,
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.45,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
