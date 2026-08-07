import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../services/app_cache_service.dart';

class AppConnectivityController extends ChangeNotifier {
  AppConnectivityController({AppCacheService? cache})
    : _cache = cache ?? AppCacheService.instance;

  final AppCacheService _cache;
  final Connectivity _connectivity = Connectivity();

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _initialized = false;
  bool _checking = true;
  bool _isOnline = true;
  DateTime? _lastCheckedAt;

  bool get initialized => _initialized;
  bool get checking => _checking;
  bool get isOnline => _isOnline;
  bool get isOffline => _initialized && !_isOnline;
  DateTime? get lastCheckedAt => _lastCheckedAt;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    final cachedOnline = _cache.getLastKnownOnline();
    if (cachedOnline != null) {
      _isOnline = cachedOnline;
      _checking = false;
      notifyListeners();
    }

    await refreshStatus();
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      _updateFromResults(results);
    });

    _initialized = true;
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    _checking = true;
    notifyListeners();
    try {
      final results = await _connectivity.checkConnectivity();
      await _updateFromResults(results, notify: false);
    } catch (e) {
      debugPrint('Connectivity check failed: $e');
      _isOnline = _cache.getLastKnownOnline() ?? _isOnline;
    } finally {
      _initialized = true;
      _checking = false;
      _lastCheckedAt = DateTime.now();
      notifyListeners();
    }
  }

  Future<void> _updateFromResults(
    List<ConnectivityResult> results, {
    bool notify = true,
  }) async {
    final hasConnection = results.any(
      (result) => result != ConnectivityResult.none,
    );
    final changed = _isOnline != hasConnection;
    _isOnline = hasConnection;
    _lastCheckedAt = DateTime.now();
    await _cache.setLastKnownOnline(hasConnection);
    if (notify && (changed || !_initialized)) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
