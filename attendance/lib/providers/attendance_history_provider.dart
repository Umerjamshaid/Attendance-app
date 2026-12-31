// ─────────────────────────────────────────────────────────────
//  SECTION 3 — PROVIDERS
//  Providers hold state for the UI.
//  They call services, store results, and notify the UI to rebuild.
//  The UI listens to providers using Consumer<T> or context.watch<T>()
// ─────────────────────────────────────────────────────────────

// ── 3A. AttendanceHistoryProvider  →  powers the History Screen

import 'package:flutter/material.dart';

import '../models/attendance_record_model.dart';
import '../services/attendance_service.dart';

class AttendanceHistoryProvider extends ChangeNotifier {
  final AttendanceService _service;
  bool _disposed = false;
  int _generation = 0;
  Future<void>? _historyFuture;
  String? _loadingUserId;
  static const _freshFor = Duration(minutes: 2);
  String? _syncedUserId;
  DateTime? _syncedAt;
  bool get usesCheckInLog => _service.backend != null;
  DateTime get _now => _service.backend?.companyNow ?? DateTime.now();
  DateTime get today => _calendarDay(_now);

  // Keep office-local date components without applying the phone time zone.
  static DateTime _calendarDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  AttendanceHistoryProvider({AttendanceService? service})
    : _service = service ?? AttendanceService();

  // ── State variables (what the UI reads)
  List<AttendanceRecord> _records = [];
  bool _isLoading = false;
  String? _error;

  // ── Getters (UI reads these, never the private vars directly)
  List<AttendanceRecord> get records => _records;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isDemoMode => _service.isDemoMode;

  // ── Computed stats (derived from records, no extra storage needed)
  int get presentCount => usesCheckInLog
      ? _records
            .map(
              (r) =>
                  '${r.timestamp.year}-${r.timestamp.month}-${r.timestamp.day}',
            )
            .toSet()
            .length
      : _records.where((r) => r.isPresent).length;
  int get absentCount => _records.where((r) => !r.isPresent).length;
  int get totalCount => _records.length;

  int get currentStreak {
    if (_records.isEmpty) return 0;
    final presentDays =
        _records
            .where((r) => r.isPresent)
            .map(
              (r) => DateTime(
                r.timestamp.year,
                r.timestamp.month,
                r.timestamp.day,
              ),
            )
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a)); // sorted descending (newest first)

    if (presentDays.isEmpty) return 0;

    final today = DateTime(_now.year, _now.month, _now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    // If neither today nor yesterday has a present record, the streak has been broken.
    if (!presentDays.contains(today) && !presentDays.contains(yesterday)) {
      return 0;
    }

    int streak = 0;
    DateTime currentDay = presentDays.contains(today) ? today : yesterday;

    while (presentDays.contains(currentDay)) {
      streak++;
      currentDay = currentDay.subtract(const Duration(days: 1));
    }

    return streak;
  }

  double get monthlyRate {
    if (_records.isEmpty) return 0.0;
    final now = _now;
    final presentThisMonth = _records
        .where(
          (r) =>
              r.isPresent &&
              r.timestamp.year == now.year &&
              r.timestamp.month == now.month,
        )
        .map(
          (r) => DateTime(r.timestamp.year, r.timestamp.month, r.timestamp.day),
        )
        .toSet()
        .length;

    if (now.day == 0) return 0.0;
    final rate = presentThisMonth / now.day;
    return rate.clamp(0.0, 1.0);
  }

  int get presentThisMonthCount {
    final now = _now;
    return _records
        .where(
          (r) =>
              r.isPresent &&
              r.timestamp.year == now.year &&
              r.timestamp.month == now.month,
        )
        .map(
          (r) => DateTime(r.timestamp.year, r.timestamp.month, r.timestamp.day),
        )
        .toSet()
        .length;
  }

  // ── Records grouped by date, ready for the UI to display
  //    Returns: [ AttendanceGroup(date: 'Wed, Apr 22', records: [...]), ... ]
  List<AttendanceGroup> get groups {
    final grouped = <DateTime, List<AttendanceRecord>>{};
    for (final record in _records) {
      (grouped[_calendarDay(record.timestamp)] ??= []).add(record);
    }
    final year = today.year;
    return [
      for (final entry in grouped.entries)
        AttendanceGroup(
          day: entry.key,
          date: _formatDateKey(entry.key, year),
          records: entry.value,
        ),
    ];
  }

  String _formatDateKey(DateTime date, int currentYear) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final label =
        '${days[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
    return date.year == currentYear ? label : '$label, ${date.year}';
  }

  // Add this inside AttendanceHistoryProvider
  Future<bool> markAttendanceNow({
    required String userId,
    required bool isPresent,
    required String device,
  }) async {
    _retireHistoryLoad();
    // 1. Create the new record locally (The "Optimistic" part)
    final newRecord = AttendanceRecord(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      userId: userId,
      isPresent: isPresent,
      timestamp: DateTime.now(),
      device: device,
    );

    // 2. Inject it at the TOP of the list so it shows first
    _records.insert(0, newRecord);

    // 3. Tell the UI to rebuild instantly with the new stat counts and list
    notifyListeners();

    // 4. Send it to the backend silently
    try {
      await _service.submitAttendance(
        userId: userId,
        isPresent: isPresent,
        device: device,
      );
      return true;
    } catch (e) {
      // If the internet fails, you would handle offline storage here.
      // For now, if it fails, we remove the fake record and notify UI.

      _records.removeWhere((r) => r.id == newRecord.id);
      _error = 'Failed to submit attendance. Connection lost.';
      notifyListeners();
      return false;
    }
  }

  // Inside AttendanceHistoryProvider class
  Future<void> addRecordOptimistically(AttendanceRecord record) async {
    _retireHistoryLoad();
    // 1. Insert at the beginning of the list (index 0)
    _records.insert(0, record);

    // 2. Notify all listeners (like the HistoryScreen) to rebuild
    notifyListeners();
  }

  void acceptSubmittedRecord(AttendanceRecord record) {
    if (_disposed) return;
    _retireHistoryLoad();
    _records.removeWhere((r) => r.id == record.id);
    _records.insert(0, record);
    _error = null;
    notifyListeners();
  }

  // ── Actions (UI calls these)
  void _retireHistoryLoad() {
    ++_generation;
    _historyFuture = null;
    _loadingUserId = null;
    _isLoading = false;
  }

  Future<void> loadHistory(String userId, {bool force = false}) {
    if (_disposed) return Future<void>.value();
    final pending = _historyFuture;
    if (pending != null && _loadingUserId == userId) return pending;
    // An empty response is also a successful sync. Never reuse yesterday's
    // result across an office-local midnight, even inside the freshness window.
    final synced = _syncedAt;
    if (!force && _syncedUserId == userId && synced != null) {
      final now = _now;
      if (!now.isBefore(synced) &&
          now.difference(synced) < _freshFor &&
          DateUtils.isSameDay(now, synced)) {
        return Future<void>.value();
      }
    }

    final generation = ++_generation;
    _syncedAt = null;
    _isLoading = true;
    _error = null;
    // Clear old records so they don't show briefly for the new user
    if (_records.any((record) => record.userId != userId)) _records = [];
    late final Future<void> request;
    request = Future<void>.microtask(() => _loadHistory(userId, generation))
        .whenComplete(() {
          if (identical(_historyFuture, request)) {
            _historyFuture = null;
            _loadingUserId = null;
          }
        });
    _historyFuture = request;
    _loadingUserId = userId;
    notifyListeners();
    return request;
  }

  Future<void> _loadHistory(String userId, int generation) async {
    if (_disposed || generation != _generation) return;
    try {
      final remoteRecords = await _service.getUserAttendance(userId);
      if (_disposed || generation != _generation) return;
      _records = remoteRecords.toList();
      _syncedUserId = userId;
      _syncedAt = _now;
    } catch (e) {
      if (!_disposed && generation == _generation) {
        _error = 'Failed to load attendance. Try again.';
      }
    } finally {
      if (!_disposed && generation == _generation) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  // Check if the user has already checked in today
  bool get isPresentToday {
    if (_records.isEmpty) return false;
    final now = _now;
    return _records.any(
      (r) =>
          r.isPresent &&
          r.timestamp.year == now.year &&
          r.timestamp.month == now.month &&
          r.timestamp.day == now.day,
    );
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
