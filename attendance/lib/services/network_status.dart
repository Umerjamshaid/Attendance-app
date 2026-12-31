import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Only a missing network link blocks work. A backend outage is retried
/// independently so it cannot be mistaken for a disconnected device.
class NetworkStatus extends ChangeNotifier {
  factory NetworkStatus.forBackend(Uri backend) {
    final connectivity = Connectivity();
    bool hasLink(List<ConnectivityResult> results) =>
        results.any((result) => result != ConnectivityResult.none);
    return NetworkStatus(
      links: connectivity.onConnectivityChanged.map(hasLink),
      checkLink: () async => hasLink(await connectivity.checkConnectivity()),
      probe: () async {
        final client = http.Client();
        try {
          final request = http.Request(
            'HEAD',
            backend.resolve('/auth/v1/health'),
          )..followRedirects = false;
          final response = await client
              .send(request)
              .timeout(const Duration(seconds: 3));
          // A gateway may require authentication for HEAD. A server outage
          // or redirect should be retried, not reported as a lost link.
          final status = response.statusCode;
          return status < 300 || (status >= 400 && status < 500);
        } finally {
          client.close();
        }
      },
    );
  }

  NetworkStatus({
    required Stream<bool> links,
    required this._checkLink,
    required this._probe,
  }) {
    _links = links.listen(_onLink, onError: (Object _) {});
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _foreground = false;
        _invalidate();
      },
      onResume: () {
        _foreground = true;
        unawaited(refresh());
      },
    );
    unawaited(refresh());
  }

  static const offlineMessage = 'Turn on your internet connection';

  final Future<bool> Function() _checkLink;
  final Future<bool> Function() _probe;
  late final StreamSubscription<bool> _links;
  late final AppLifecycleListener _lifecycle;
  bool _offline = false, _foreground = true, _disposed = false;
  int _generation = 0;
  Future<void>? _checking;
  bool _awaitingRecovery = false;
  int _recoveries = 0;
  final _random = Random();
  Timer? _retry;
  int _retryStep = 0;
  static const _retrySeconds = [2, 4, 8, 15, 30];

  bool get offline => _offline;

  /// Successful retry after a failed health check with a working transport.
  int get recoveries => _recoveries;

  void _invalidate() {
    _generation++;
    _retry?.cancel();
    _checking = null;
  }

  void _onLink(bool link) {
    if (_disposed || !_foreground) return;
    _invalidate();
    if (link) {
      unawaited(_startCheck(link: true));
      return;
    }
    // Android can briefly report no transport during a Wi-Fi/mobile handoff.
    _retry = Timer(const Duration(milliseconds: 400), refresh);
  }

  Future<void> refresh() {
    if (_disposed || !_foreground) return Future.value();
    // Concurrent RPC failures share one probe. Transport changes supersede it.
    return _checking ?? _startCheck();
  }

  Future<void> _startCheck({bool? link}) {
    _retry?.cancel();
    final generation = ++_generation;
    return _checking = _observe(generation, link).whenComplete(() {
      if (generation == _generation) _checking = null;
    });
  }

  Future<void> _observe(int generation, bool? link) async {
    if (link == null) {
      try {
        link = await _checkLink().timeout(const Duration(seconds: 2));
      } on Exception {
        link = true;
      }
    }
    if (generation != _generation) return;
    final offline = !link;
    if (_offline != offline) {
      _offline = offline;
      notifyListeners();
    }
    bool reachable = false;
    if (link) {
      try {
        reachable = await _probe();
      } on Exception {
        reachable = false;
      }
    }
    if (generation != _generation) return;
    if (reachable) {
      _retryStep = 0;
      if (_awaitingRecovery) {
        _awaitingRecovery = false;
        _recoveries++;
        notifyListeners();
      }
    } else {
      if (link) _awaitingRecovery = true;
      // Spread retries after a shared outage; stay within the 30s cap.
      final cap = _retrySeconds[_retryStep] * 1000;
      final delay = cap - _random.nextInt(cap ~/ 5);
      _retry = Timer(Duration(milliseconds: delay), refresh);
      if (_retryStep < _retrySeconds.length - 1) _retryStep++;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidate();
    unawaited(_links.cancel());
    _lifecycle.dispose();
    super.dispose();
  }
}
