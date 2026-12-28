import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/office_check_in_activity.dart';
import '../services/company_backend.dart';

/// The selected office's inbox and its device-local read marker.
class AdminActivityProvider extends ChangeNotifier {
  AdminActivityProvider(this.backend, {String? viewer, String? office})
    : _key = backend.isPreview || viewer == null || office == null
          ? null
          : 'admin_activity_read:$viewer:$office' {
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _startLive();
        unawaited(refresh());
      },
      onHide: _stopLive,
    );
    unawaited(refresh());
    _startLive();
  }

  final CompanyBackend backend;
  final String? _key;
  late final AppLifecycleListener _lifecycle;
  List<OfficeCheckInActivity> _rows = const [];
  Object? _error;
  Future<void>? _pending;
  bool _disposed = false;
  bool _saving = false;
  bool _markerLoaded = false;
  int _readAt = -1;
  String _readId = '';
  final _arrivals = StreamController<OfficeCheckInActivity>.broadcast();
  // A null signal (subscription or own check-in) only refreshes the inbox.
  final _signals = <String?, int>{};
  // The retry budget limits traffic, not eligibility for a banner. Reconcile
  // unresolved IDs on any successful read, including manual reconnection.
  final _awaiting = <String>{};
  static const _retrySeconds = [1, 2, 4, 8];
  final _announced = <String>{};
  StreamSubscription<String?>? _live;
  Timer? _liveTimer;
  Timer? _retryTimer;
  int _liveGeneration = 0;

  bool get loading => _pending != null;
  bool get hasUnread => _rows.any(isUnread);
  bool get saving => _saving;
  List<OfficeCheckInActivity> get rows => _rows;
  Object? get error => _error;
  Stream<OfficeCheckInActivity> get arrivals => _arrivals.stream;

  void _startLive() {
    if (_key == null || _live != null || _disposed) return;
    _live = backend.checkInActivitySignals.listen(
      (id) {
        if (id != null && !_announced.contains(id)) {
          _awaiting.add(id);
          if (_awaiting.length > 30) _awaiting.remove(_awaiting.first);
        }
        _signals.putIfAbsent(id, () => 0);
        // The authorized feed returns at most 30 rows.
        if (_signals.length > 31) _signals.remove(_signals.keys.first);
        _scheduleLiveRefresh();
      },
      onError: (Object _) {
        // Manual refresh and resume remain available if Realtime is unavailable.
      },
    );
  }

  void _stopLive() {
    _liveGeneration++;
    _liveTimer?.cancel();
    _liveTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _signals.clear();
    _awaiting.clear();
    final live = _live;
    _live = null;
    if (live != null) unawaited(live.cancel());
  }

  void _scheduleLiveRefresh([
    Duration delay = const Duration(milliseconds: 250),
  ]) {
    _retryTimer?.cancel();
    _retryTimer = null;
    final generation = _liveGeneration;
    _liveTimer ??= Timer(delay, () async {
      // A read already in flight may have missed the newly committed rows.
      await _pending;
      if (generation != _liveGeneration) return;
      final batch = Map.of(_signals);
      _signals.clear();
      await refresh();
      if (generation != _liveGeneration) return;
      if (_error == null) {
        batch.remove(null);
        batch.removeWhere((id, _) => !_awaiting.contains(id));
      }
      _liveTimer = null;
      if (_error is CompanyAccessException) {
        _signals.clear();
        return;
      }
      // A broadcast can beat the read replica. Retry missing IDs as well as
      // failed reads, but let fresh signals bypass the backoff.
      final fresh = _signals.isNotEmpty;
      var wait = _retrySeconds.last;
      for (final entry in batch.entries) {
        final attempt = entry.value;
        if (attempt >= _retrySeconds.length) continue;
        _signals.putIfAbsent(entry.key, () => attempt + 1);
        if (_retrySeconds[attempt] < wait) wait = _retrySeconds[attempt];
      }
      if (fresh) {
        _scheduleLiveRefresh();
      } else if (_signals.isNotEmpty) {
        _retryTimer = Timer(
          Duration(seconds: wait),
          () => _scheduleLiveRefresh(Duration.zero),
        );
      }
    });
  }

  bool isUnread(OfficeCheckInActivity row) {
    final at = row.receivedAt.microsecondsSinceEpoch;
    return at > _readAt || (at == _readAt && row.id.compareTo(_readId) > 0);
  }

  Future<void> refresh() {
    if (_disposed) return Future.value();
    final pending = _pending;
    if (pending != null) return pending;
    final request = _pending = _load();
    notifyListeners();
    return request;
  }

  Future<void> _load() async {
    try {
      final result = await Future.sync(backend.checkInActivity);
      if (_disposed) return;
      if (!_markerLoaded && _key != null) {
        final prefs = await SharedPreferences.getInstance();
        if (_disposed) return;
        final marker = prefs.getString(_key)?.split('|');
        if (marker != null && marker.length == 2) {
          _readAt = int.tryParse(marker.first) ?? -1;
          _readId = marker.last;
        }
      }
      _markerLoaded = true;
      _rows = List.unmodifiable(result);
      _error = null;
      for (final row in _rows.reversed) {
        if (!_awaiting.remove(row.id)) continue;
        _signals.remove(row.id);
        if (isUnread(row) && _announced.add(row.id)) {
          if (_announced.length > 60) _announced.remove(_announced.first);
          _arrivals.add(row);
        }
      }
      if (_signals.isEmpty) {
        _retryTimer?.cancel();
        _retryTimer = null;
      }
    } catch (failure) {
      if (_disposed) return;
      if (failure is CompanyAccessException) {
        _awaiting.clear();
        _signals.clear();
        _retryTimer?.cancel();
        _retryTimer = null;
      }
      _rows = const [];
      _error = failure;
    } finally {
      _pending = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> markAllRead() async {
    if (_disposed || _saving || !hasUnread) return true;
    // The RPC orders by the same timestamp and id pair, newest first.
    final latest = _rows.first;
    final at = latest.receivedAt.microsecondsSinceEpoch;
    _saving = true;
    notifyListeners();
    try {
      if (_key != null) {
        final prefs = await SharedPreferences.getInstance();
        if (_disposed || !await prefs.setString(_key, '$at|${latest.id}')) {
          return false;
        }
      }
      _readAt = at;
      _readId = latest.id;
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopLive();
    unawaited(_arrivals.close());
    _lifecycle.dispose();
    super.dispose();
  }
}
