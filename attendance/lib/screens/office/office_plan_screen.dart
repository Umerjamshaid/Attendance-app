import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../config/ui_tokens.dart';
import '../../models/office_plan_usage.dart';
import '../../providers/office_provider.dart';
import '../../services/company_backend.dart';
import '../profile/settings_layout.dart';
import 'office_plan_limit_sheet.dart';

class OfficePlanScreen extends StatefulWidget {
  const OfficePlanScreen({super.key, required this.officeId});
  final String officeId;

  @override
  State<OfficePlanScreen> createState() => _OfficePlanScreenState();
}

class _OfficePlanScreenState extends State<OfficePlanScreen> {
  late final String _account = context
      .read<OfficeProvider>()
      .auth
      .accountScopeKey;
  Future<OfficePlanUsage>? _load;

  void _refresh() => setState(() => _load = null);

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTypography.themeOf(context),
    child: Builder(builder: _content),
  );

  Widget _content(BuildContext context) {
    final offices = context.watch<OfficeProvider>();
    final office = offices.auth.accountScopeKey == _account
        ? offices.ownedOffice(widget.officeId)
        : null;
    if (office == null) _load = null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan & usage'),
        actions: [
          if (office != null)
            IconButton(
              tooltip: 'Refresh plan',
              onPressed: _refresh,
              icon: const Icon(AppIcons.refresh),
            ),
        ],
      ),
      body: office == null
          ? const _PlanMessage(
              text: 'Only an office owner with active admin access can view this plan.',
            )
          : FutureBuilder<OfficePlanUsage>(
              future: _load ??= offices.loadPlan(office.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Loading office plan',
                    ),
                  );
                }
                final plan = snapshot.data;
                if (plan == null) {
                  return _PlanMessage(
                    text: 'Plan details are unavailable.',
                    onRetry: _refresh,
                  );
                }
                return _PlanDetails(
                  officeName: office.name,
                  plan: plan,
                  showLimit: (limit, capacity) => showOfficePlanLimitSheet(
                    context,
                    limit,
                    capacity: capacity,
                    scopeKey: _account,
                    planOfficeId: office.id,
                  ),
                );
              },
            ),
    );
  }
}

class _PlanMessage extends StatelessWidget {
  const _PlanMessage({required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppLayout.gutter),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _PlanDetails extends StatelessWidget {
  const _PlanDetails({
    required this.officeName,
    required this.plan,
    required this.showLimit,
  });

  final String officeName;
  final OfficePlanUsage plan;
  final void Function(OfficePlanLimit, int) showLimit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final count = NumberFormat.decimalPattern(locale).format;
    final officeCap = plan.maxOfficesPerOwner;
    final status = switch (plan.status) {
      'active' => 'Active',
      'trialing' => 'Trial',
      'past_due' => 'Past due',
      'canceled' => 'Canceled',
      _ => 'Status unavailable',
    };
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Scrollbar(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              AppLayout.gutter,
              12,
              AppLayout.gutter,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: SvgPicture.asset(
                  'assets/cards/credit-card-front.svg',
                  width: 48,
                  height: 48,
                  excludeFromSemantics: true,
                ),
                title: Text(
                  '${plan.planName} plan',
                  style: theme.textTheme.titleLarge,
                ),
                subtitle: Text('$officeName\n$status'),
              ),
              const SizedBox(height: 24),
              SettingsSection(
                title: 'Active seats',
                rows: [
                  _seat(
                    context,
                    'Employees',
                    plan.activeEmployees,
                    plan.maxEmployees,
                    OfficePlanLimit.employees,
                    count,
                  ),
                  _seat(
                    context,
                    'Admins',
                    plan.activeAdmins,
                    plan.maxAdmins,
                    OfficePlanLimit.admins,
                    count,
                  ),
                ],
              ),
              SettingsSection(
                title: 'Office allowances',
                rows: [
                  SettingsRow(
                    'Offices per owner',
                    detail: officeCap == null ? 'No limit' : count(officeCap),
                  ),
                  SettingsRow(
                    'Evidence retention',
                    detail:
                        '${count(plan.evidenceRetentionDays)} days for new evidence',
                  ),
                  SettingsRow(
                    'Evidence and logo storage',
                    detail: _storageLabel(plan.storageBytes, locale),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seat(
    BuildContext context,
    String title,
    int used,
    int? cap,
    OfficePlanLimit limit,
    String Function(num) count,
  ) {
    final colors = Theme.of(context).colorScheme;
    final full = cap != null && used >= cap;
    return ListTile(
      title: Text(title),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cap == null
                ? '${count(used)} active (no limit)'
                : '${count(used)} of ${count(cap)} seats',
          ),
          if (cap != null) ...[
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: (used / cap).clamp(0.0, 1.0),
                color: full ? colors.tertiary : colors.primary,
              ),
            ),
          ],
        ],
      ),
      trailing: full ? const Icon(AppIcons.infoCircle) : null,
      onTap: full ? () => showLimit(limit, cap) : null,
    );
  }

  String _storageLabel(int bytes, String locale) {
    if (bytes < 1024) {
      return '${NumberFormat.decimalPattern(locale).format(bytes)} B';
    }
    final (scale, unit) = switch (bytes) {
      >= 1073741824 => (1073741824, 'GiB'),
      >= 1048576 => (1048576, 'MiB'),
      _ => (1024, 'KiB'),
    };
    final amount = NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 2,
    ).format(bytes / scale);
    return '$amount $unit';
  }
}
