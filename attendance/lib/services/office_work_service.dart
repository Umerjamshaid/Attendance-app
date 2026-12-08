import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

typedef WorkRow = Map<String, dynamic>;

class WorkInputError implements Exception {
  const WorkInputError(this.message);
  final String message;
}

/// Bound to the office that opened the page, including during a send or retry.
class OfficeWorkService {
  OfficeWorkService(this._db, this.office, this.user, this._validate);
  final SupabaseClient _db;
  final String office, user;
  final void Function() _validate;
  Future<T> _run<T>(Future<T> Function() request) async {
    _validate();
    final value = await request().timeout(const Duration(seconds: 20));
    _validate();
    return value;
  }

  Future<List<WorkRow>> _pages(
    Future<List<WorkRow>> Function(int, int) fetch,
  ) async {
    final rows = <WorkRow>[];
    const size = 250;
    for (var offset = 0; ; offset += size) {
      final page = await _run(() => fetch(offset, offset + size - 1));
      rows.addAll(page);
      if (page.length < size) return rows;
    }
  }

  Future<WorkRow> options() => _run(
    () => _db
        .from('office_work_options')
        .select()
        .eq('office_id', office)
        .single(),
  );
  Future<void> toggle({required bool scheduling, required bool enabled}) =>
      _run(() async {
        final table = _db.from(
          scheduling ? 'office_scheduling' : 'office_daily_updates_enabled',
        );
        if (enabled) {
          await table.insert({'organization_id': office});
        } else {
          await table.delete().eq('organization_id', office).select().single();
        }
      });
  Future<List<WorkRow>> today() => _pages(
    (start, end) => _db
        .from('office_today_schedule')
        .select()
        .eq('organization_id', office)
        .order('name')
        .order('user_id')
        .range(start, end),
  );
  Future<List<WorkRow>> week(String employee) => _run(
    () => _db
        .from('office_weekly_starts')
        .select()
        .eq('organization_id', office)
        .eq('user_id', employee)
        .order('iso_weekday'),
  );
  Future<void> setDay(String employee, int day, String? start, int grace) =>
      _run(() async {
        await _db.rpc(
          'set_weekly_start',
          params: {
            'p_office': office,
            'p_employee': employee,
            'p_weekday': day,
            'p_start': start,
            'p_grace': grace,
          },
        );
      });
  Future<List<WorkRow>> leave() => _pages(
    (start, end) => _db
        .from('office_day_leave')
        .select()
        .eq('organization_id', office)
        .order('leave_day', ascending: false)
        .order('user_id')
        .range(start, end),
  );
  Future<void> requestLeave(String date) => _run(() async {
    try {
      await _db.from('office_day_leave').insert({
        'organization_id': office,
        'leave_day': date,
      });
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const WorkInputError(
          'There is already a leave request for this date.',
        );
      }
      rethrow;
    }
  });
  Future<void> review(WorkRow row, bool approve) => _run(() async {
    await _db
        .from('office_day_leave')
        .update({'decision': approve ? 'approved' : 'declined'})
        .eq('organization_id', office)
        .eq('user_id', row['user_id'] as String)
        .eq('leave_day', row['leave_day'] as String)
        .eq('decision', 'pending')
        .select()
        .single();
  });
  Future<List<WorkRow>> updates() => _run(
    () => _db
        .from('office_daily_updates')
        .select()
        .eq('organization_id', office)
        .order('posted_at', ascending: false)
        .order('request_id')
        .limit(100),
  );
  Future<void> post(String id, String body) => _run(() async {
    try {
      await _db.from('office_daily_updates').insert({
        'organization_id': office,
        'request_id': id,
        'body': body,
      });
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
      final existing = await _db
          .from('office_daily_updates')
          .select('body')
          .eq('organization_id', office)
          .eq('author_id', user)
          .eq('request_id', id)
          .single();
      if (existing['body'] != body) rethrow;
    }
  });
  Stream<void> changes() => Stream.multi((events) {
    final channel = _db
        .channel('daily-updates:$office:$user')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'office_daily_updates',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'organization_id',
            value: office,
          ),
          callback: (_) => events.add(null),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) events.add(null);
        });
    events.onCancel = () => _db.removeChannel(channel).then((_) {});
  });
}
