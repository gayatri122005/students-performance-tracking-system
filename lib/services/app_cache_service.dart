import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppCacheService {
  AppCacheService._internal();

  static final AppCacheService instance = AppCacheService._internal();

  static const _lastKnownOnlineKey = 'app.last_known_online';
  static const _lastBootstrapAtKey = 'app.last_bootstrap_at';
  static const _profilePrefix = 'app.cached_profile.';
  static const _assessmentCompletedPrefix = 'app.assessment_completed.';

  SharedPreferences? _prefs;

  Future<void> initialize() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  SharedPreferences? get _store => _prefs;

  bool? getLastKnownOnline() => _store?.getBool(_lastKnownOnlineKey);

  Future<void> setLastKnownOnline(bool value) async {
    await _store?.setBool(_lastKnownOnlineKey, value);
  }

  String? getLastBootstrapAt() => _store?.getString(_lastBootstrapAtKey);

  Future<void> setLastBootstrapAt(String isoTimestamp) async {
    await _store?.setString(_lastBootstrapAtKey, isoTimestamp);
  }

  Map<String, dynamic>? getCachedUserProfile(String uid) {
    final raw = _store?.getString('$_profilePrefix$uid');
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (e) {
      debugPrint('JSON decode failed: $e');
      return null;
    }
    return null;
  }

  Future<void> cacheUserProfile(
    String uid,
    Map<String, dynamic> profile,
  ) async {
    await _store?.setString('$_profilePrefix$uid', jsonEncode(profile));
  }

  Future<void> clearUserProfile(String uid) async {
    await _store?.remove('$_profilePrefix$uid');
    await _store?.remove('$_assessmentCompletedPrefix$uid');
  }

  bool? getCachedAssessmentCompleted(String uid) =>
      _store?.getBool('$_assessmentCompletedPrefix$uid');

  Future<void> setCachedAssessmentCompleted(String uid, bool value) async {
    await _store?.setBool('$_assessmentCompletedPrefix$uid', value);
  }
}
