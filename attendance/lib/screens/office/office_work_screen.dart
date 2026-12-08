import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../../services/office_work_service.dart';
import '../../models/attendance_report.dart' show reportDay;
import '../profile/settings_sheets.dart';

const _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

class OfficeWorkScreen extends StatefulWidget {
  const OfficeWorkScreen({super.key, required this.work, required this.scope});
  final OfficeWorkService work;
  final String scope;
  @override
  State<OfficeWorkScreen> createState() => _OfficeWorkScreenState();
}

class _OfficeWorkScreenState extends State<OfficeWorkScreen>
    with WidgetsBindingObserver {
  late final AuthProvider _auth;
  final draft = TextEditingController();
  String? attempt, attemptText, employee, error, notice;
  String? weekLoadedFor;
  bool feed = false, busy = false, loading = false, again = false, sent = false;
  WorkRow? options;
  List<WorkRow> roster = [], week = [], leaves = [], posts = [];
  Timer? timer;
  StreamSubscription<void>? subscription;
  OfficeWorkService get api => widget.work;
  bool get current => mounted && _auth.officeScopeKey == widget.scope;
  bool get admin => _auth.currentUser?.isAdmin == true;
  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>()..addListener(_scopeChanged);
    WidgetsBinding.instance.addObserver(this);
    refresh();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (current &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true) {
        refresh();
      }
    });
  }

  void _scopeChanged() {
    if (current) return;
    subscription?.cancel();
    subscription = null;
    draft.clear();
    attempt = attemptText = employee = notice = weekLoadedFor = null;
    options = null;
    roster = week = leaves = posts = [];
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && current) refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth.removeListener(_scopeChanged);
    timer?.cancel();
    subscription?.cancel();
    draft.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (!current) return;
    if (loading) {
      again = true;
      return;
    }
    loading = true;
    try {
      final opt = await api.options();
      if (!current) return;
      final chat = opt['daily_updates'] == true,
          scheduling = opt['scheduling'] == true;
      final members = scheduling ? await api.today() : <WorkRow>[];
      final selected = employee;
      final person = members.any((r) => r['user_id'] == selected)
          ? selected
          : api.user;
      final shifts = scheduling ? await api.week(person!) : <WorkRow>[];
      final requests = scheduling ? await api.leave() : <WorkRow>[];
      final messages = chat ? await api.updates() : <WorkRow>[];
      if (!current) return;
      if (employee != selected) {
        again = true;
        return;
      }
      setState(() {
        options = opt;
        roster = members;
        employee = person;
        weekLoadedFor = scheduling ? person : null;
        week = shifts;
        leaves = requests;
        posts = messages;
        error = null;
        if (!scheduling) feed = chat;
        if (!chat) {
          feed = false;
          draft.clear();
          attempt = null;
        }
      });
      if (chat) {
        subscription ??= api.changes().listen((_) {
          if (current) refresh();
        });
      } else {
        await subscription?.cancel();
        subscription = null;
      }
    } catch (_) {
      if (current) {
        setState(() {
          options = null;
          roster = [];
          week = [];
          leaves = [];
          posts = [];
          error = 'Could not load this office. Check your connection and try again.';
        });
      }
    } finally {
      loading = false;
      if (again) {
        again = false;
        if (current) unawaited(refresh());
      }
    }
  }

  Future<void> act(Future<void> Function() task, {String? success}) async {
    if (busy || !current) return;
    setState(() {
      busy = true;
      notice = null;
      sent = false;
    });
    try {
      await task();
      if (!current) return;
      if (success != null) setState(() => notice = success);
      await refresh();
    } on WorkInputError catch (e) {
      if (current) setState(() => notice = e.message);
    } catch (_) {
      if (current) {
        setState(() => notice = 'Not confirmed. Refresh and try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final text = draft.text.trim();
    if (text.isEmpty) return;
    if (attemptText != text || attempt == null) {
      attempt = const Uuid().v4();
      attemptText = text;
    }
    await act(() async {
      await api.post(attempt!, text);
      if (current) {
        draft.clear();
        attempt = null;
        setState(() => sent = true);
      }
    }, success: 'Update posted');
  }

  Future<void> edit(int day, WorkRow? row) async {
    final who = employee!;
    final decision = await showSettingsSheet<_DayEdit>(
      context,
      (_) => _DayEditor(day: day, row: row),
    );
    if (!current || decision == null) return;
    await act(
      () => api.setDay(who, day, decision.start, decision.grace),
      success: 'Weekly schedule saved',
    );
  }

  Future<void> request() async {
    final today = DateTime.parse(options!['office_today'] as String);
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      currentDate: today,
      initialDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (current && picked != null) {
      await act(
        () => api.requestLeave(reportDay(picked)),
        success: 'Leave requested',
      );
    }
  }

  String name(dynamic id) =>
      roster.where((r) => r['user_id'] == id).firstOrNull?['name'] as String? ??
      'Office member';

  Widget _feedback(BuildContext context) => ListTile(
    leading: sent && !MediaQuery.disableAnimationsOf(context)
        ? ClipOval(
            child: Image.asset(
              'assets/motion/update_sent.webp',
              key: ValueKey(attemptText),
              width: 36,
              height: 36,
              excludeFromSemantics: true,
            ),
          )
        : null,
    title: Semantics(liveRegion: true, child: Text(notice!)),
  );
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final valid = auth.officeScopeKey == widget.scope;
    final opt = options;
    final scheduling = opt?['scheduling'] == true,
        chat = opt?['daily_updates'] == true;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          valid
              ? auth.currentUser?.officeName ?? 'Office workspace'
              : 'Office workspace',
        ),
        actions: [
          if (valid)
            IconButton(
              tooltip: 'Refresh workspace',
              onPressed: refresh,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: !valid
            ? const Center(child: Text('Office changed. Return to Settings.'))
            : opt == null
            ? Center(
                child: error == null
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(error!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: refresh,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (opt['owner'] == true)
                    ExpansionTile(
                      title: const Text('Office features'),
                      initiallyExpanded: !chat && !scheduling,
                      children: [
                        SwitchListTile(
                          title: const Text('Weekly scheduling'),
                          value: scheduling,
                          onChanged: busy
                              ? null
                              : (v) => act(
                                  () =>
                                      api.toggle(scheduling: true, enabled: v),
                                ),
                        ),
                        SwitchListTile(
                          title: const Text('Daily updates'),
                          value: chat,
                          onChanged: busy
                              ? null
                              : (v) => act(
                                  () =>
                                      api.toggle(scheduling: false, enabled: v),
                                ),
                        ),
                      ],
                    ),
                  if (!chat && !scheduling)
                    const ListTile(
                      leading: Icon(Icons.check_circle_outline),
                      title: Text('Check-in only'),
                    ),
                  if (chat && scheduling)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Schedule')),
                          ButtonSegment(
                            value: true,
                            label: Text('Daily updates'),
                          ),
                        ],
                        selected: {feed},
                        onSelectionChanged: busy
                            ? null
                            : (v) => setState(() {
                                feed = v.single;
                                notice = null;
                                sent = false;
                              }),
                      ),
                    ),
                  if ((!feed || !chat) && notice != null) _feedback(context),
                  if (feed && chat) ...[
                    TextField(
                      controller: draft,
                      enabled: !busy,
                      minLines: 2,
                      maxLines: 5,
                      maxLength: 2000,
                      decoration: const InputDecoration(
                        labelText: 'Daily update',
                        hintText: 'What did you finish today?',
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: draft,
                        builder: (_, value, _) => FilledButton.icon(
                          onPressed: busy || value.text.trim().isEmpty
                              ? null
                              : send,
                          icon: const Icon(Icons.send_outlined),
                          label: const Text('Post update'),
                        ),
                      ),
                    ),
                    if (notice != null) _feedback(context),
                    if (posts.isEmpty)
                      const ListTile(title: Text('No updates yet')),
                    for (final p in posts)
                      ListTile(
                        title: Text(p['author_name'] as String),
                        subtitle: SelectableText(p['body'] as String),
                        isThreeLine: true,
                        leading: const Icon(Icons.chat_bubble_outline),
                        trailing: Tooltip(
                          message: p['posted_at'] as String,
                          child: Text(
                            MaterialLocalizations.of(context).formatShortDate(
                              DateTime.parse(p['posted_at'] as String)
                                  .toLocal(),
                            ),
                          ),
                        ),
                      ),
                  ],
                  if (!feed && scheduling) ...[
                    Text(
                      'Today',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    for (final r in roster)
                      ListTile(
                        title: Text(r['name'] as String),
                        subtitle: Text(r['status'] as String),
                      ),
                    const Divider(),
                    Text(
                      'Weekly schedule',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (admin && roster.isNotEmpty)
                      DropdownButton<String>(
                        isExpanded: true,
                        value: employee,
                        items: [
                          for (final r in roster)
                            DropdownMenuItem(
                              value: r['user_id'] as String,
                              child: Text(r['name'] as String),
                            ),
                        ],
                        onChanged: busy
                            ? null
                            : (id) async {
                                if (id == null) return;
                                setState(() {
                                  employee = id;
                                  week = [];
                                  weekLoadedFor = null;
                                });
                                await refresh();
                              },
                      ),
                    for (var i = 1; i <= 7; i++)
                      Builder(
                        builder: (_) {
                          final row = week
                              .where((r) => r['iso_weekday'] == i)
                              .firstOrNull;
                          return ListTile(
                            title: Text(_days[i - 1]),
                            subtitle: Text(
                              row == null
                                  ? 'Not scheduled'
                                  : '${row['starts_at'].toString().substring(0, 5)} · ${row['grace_minutes']} min grace',
                            ),
                            trailing: admin
                                ? const Icon(Icons.edit_outlined)
                                : null,
                            onTap: admin && !busy && weekLoadedFor == employee
                                ? () => edit(i, row)
                                : null,
                          );
                        },
                      ),
                    const Divider(),
                    Text(
                      'Leave requests',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton(
                        onPressed: busy ? null : request,
                        child: const Text('Request a day off'),
                      ),
                    ),
                    for (final l in leaves)
                      ListTile(
                        title: Text(
                          '${name(l['user_id'])} · ${l['leave_day']}',
                        ),
                        subtitle: Text(l['decision'] as String),
                        trailing:
                            admin &&
                                l['user_id'] != api.user &&
                                l['decision'] == 'pending'
                            ? PopupMenuButton<bool>(
                                enabled: !busy,
                                tooltip: 'Review leave',
                                onSelected: (approve) =>
                                    act(() => api.review(l, approve)),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: true,
                                    child: Text('Approve'),
                                  ),
                                  PopupMenuItem(
                                    value: false,
                                    child: Text('Decline'),
                                  ),
                                ],
                              )
                            : null,
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}

typedef _DayEdit = ({String? start, int grace});

class _DayEditor extends StatefulWidget {
  const _DayEditor({required this.day, this.row});
  final int day;
  final WorkRow? row;
  @override
  State<_DayEditor> createState() => _DayEditorState();
}

class _DayEditorState extends State<_DayEditor> {
  late final parts = (widget.row?['starts_at'] as String? ?? '09:00').split(
    ':',
  );
  late TimeOfDay time = TimeOfDay(
    hour: int.parse(parts[0]),
    minute: int.parse(parts[1]),
  );
  late final grace = TextEditingController(
    text: (widget.row?['grace_minutes'] ?? 0).toString(),
  );
  bool invalid = false;
  @override
  void dispose() {
    grace.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsSheetBody(
    title: _days[widget.day - 1],
    detail: 'Repeats weekly in office time',
    leading: const Icon(Icons.calendar_month_outlined),
    actions: [
      OutlinedButton(
        onPressed: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: time,
          );
          if (mounted && picked != null) setState(() => time = picked);
        },
        child: Text(time.format(context)),
      ),
      TextField(
        controller: grace,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Grace period (minutes)',
          errorText: invalid ? 'Enter 0 to 1439 minutes' : null,
        ),
      ),
      FilledButton(
        onPressed: () {
          final n = int.tryParse(grace.text.trim());
          if (n == null || n < 0 || n >= 1440) {
            setState(() => invalid = true);
            return;
          }
          Navigator.pop(context, (
            start:
                '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
            grace: n,
          ));
        },
        child: const Text('Save day'),
      ),
      if (widget.row != null)
        TextButton(
          onPressed: () =>
              Navigator.pop(context, (start: null as String?, grace: 0)),
          child: const Text('Remove scheduled day'),
        ),
    ],
  );
}
