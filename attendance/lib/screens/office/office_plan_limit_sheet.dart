import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_icons.dart';
import '../../config/backend_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/office_provider.dart';
import '../../services/company_backend.dart';
import '../profile/settings_sheets.dart';

Future<void> showOfficePlanLimitSheet(
  BuildContext context,
  OfficePlanLimit limit, {
  required String scopeKey,
  int? capacity,
  String? planOfficeId,
}) async {
  // Failed mutations follow the active office; a Plan route follows its own office.
  bool sameScope(AuthProvider auth) =>
      (planOfficeId == null ? auth.officeScopeKey : auth.accountScopeKey) ==
      scopeKey;
  final auth = context.read<AuthProvider>();
  if (!sameScope(auth) || ModalRoute.isCurrentOf(context) == false) return;
  final target = planOfficeId ?? auth.currentUser?.organizationId;
  await showSettingsSheet<void>(context, (context) {
    final matches = context.select(sameScope);
    final owner = context.select(
      (OfficeProvider? offices) =>
          target != null && offices?.ownedOffice(target) != null,
    );
    final allowed = matches && (planOfficeId == null || owner);
    final url = allowed && owner ? BackendConfig.officeUpgradePage : null;
    final detail = !allowed
        ? 'Office access changed. Go back and try again.'
        : [
            limit.message,
            if (owner && capacity != null)
              switch (limit) {
                OfficePlanLimit.employees =>
                  'Employee seats allowed: $capacity.',
                OfficePlanLimit.admins => 'Admin seats allowed: $capacity.',
                OfficePlanLimit.offices => 'Office allowance: $capacity.',
              },
            if (owner)
              switch (limit) {
                OfficePlanLimit.employees =>
                  'Free an active employee seat before adding another.',
                OfficePlanLimit.admins => 'An admin seat must be available before you can assign this role.',
                OfficePlanLimit.offices =>
                  'Use the office switcher to access an existing office.',
              }
            else if (limit != OfficePlanLimit.offices)
              'Ask the office owner about available seats.',
          ].join(' ');
    return SettingsSheetBody(
      title: allowed ? 'Plan limit reached' : 'Office access changed',
      detail: detail,
      leading: SvgPicture.asset(
        'assets/cards/credit-card-front-2.svg',
        width: 48,
        height: 48,
        excludeFromSemantics: true,
      ),
      actions: [
        if (url != null) _UpgradeButton(url: url),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  });
}

class _UpgradeButton extends StatefulWidget {
  const _UpgradeButton({required this.url});
  final Uri url;

  @override
  State<_UpgradeButton> createState() => _UpgradeButtonState();
}

class _UpgradeButtonState extends State<_UpgradeButton> {
  bool _opening = false;
  bool _failed = false;

  Future<void> _open() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _failed = false;
    });
    var opened = false;
    try {
      opened = await launchUrl(
        widget.url,
        mode: LaunchMode.externalApplication,
      );
    } on Exception {
      // The browser can be unavailable or restricted on this device.
    }
    if (!mounted) return;
    setState(() {
      _opening = false;
      _failed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: _opening ? null : _open,
        icon: const Icon(AppIcons.arrowRight, size: 18),
        label: const Text('View upgrade options'),
      ),
      if (_failed)
        Semantics(
          liveRegion: true,
          child: const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Could not open the upgrade page.'),
          ),
        ),
    ],
  );
}
