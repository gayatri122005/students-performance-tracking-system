import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';

import '../models/user_model.dart';
import '../services/app_cache_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';

class AuthController extends ChangeNotifier {
  static const Duration _signInTimeout = Duration(seconds: 20);
  static const Duration _registrationTimeout = Duration(seconds: 10);
  static const Duration _firestoreTimeout = Duration(seconds: 10);
  static const Duration _quickCheckTimeout = Duration(seconds: 6);

  final AuthService _auth = AuthService();
  final FirestoreService _firestore = FirestoreService();
  final AppCacheService _cache = AppCacheService.instance;

  fb.User? _user;
  AppUser? _profile;
  bool? _hasCompletedQuestionSeriesCache;
  bool _busy = false;
  String? _error;
  Future<bool>? _hasCompletedInFlight;
  StreamSubscription<fb.User?>? _sub;

  fb.User? get user => _user;
  AppUser? get profile => _profile;
  bool get busy => _busy;
  String? get error => _error;

  void init() {
    _user = _auth.currentUser;
    if (_user != null) {
      unawaited(_restoreCachedProfileForUser(_user!.uid));
    }
    _sub?.cancel();
    _sub = _auth.authStateChanges().listen((u) {
      _user = u;
      _hasCompletedQuestionSeriesCache = null;
      if (u == null) {
        _profile = null;
      } else {
        unawaited(_restoreCachedProfileForUser(u.uid));
      }
      _error = null;
      notifyListeners();
    });
  }

  Future<void> loadProfile({bool force = false}) async {
    final uid = _user?.uid;
    if (uid == null) return;
    if (!force && _profile != null) return;

    try {
      final doc = await _firestore.getUserDoc(uid);
      if (!doc.exists) {
        _profile = null;
        _hasCompletedQuestionSeriesCache = false;
        await _cache.clearUserProfile(uid);
        return;
      }
      final data = doc.data()!;
      _profile = AppUser.fromMap(data);
      _hasCompletedQuestionSeriesCache = _initialAssessmentCompleted(data);
      await _cache.cacheUserProfile(uid, data);
      await _cache.setCachedAssessmentCompleted(
        uid,
        _hasCompletedQuestionSeriesCache ?? false,
      );
    } catch (e) {
      debugPrint('Failed to load profile from Firestore for uid=$uid: $e');
      final cachedProfile = _cache.getCachedUserProfile(uid);
      if (cachedProfile != null) {
        _profile = AppUser.fromMap(cachedProfile);
        _hasCompletedQuestionSeriesCache =
            _cache.getCachedAssessmentCompleted(uid) ?? false;
        return;
      }
      rethrow;
    }
  }

  Future<void> signIn(String email, String password) async {
    _setBusy(true);
    try {
      _error = null;
      await _auth
          .signInWithEmail(email, password)
          .timeout(
            _signInTimeout,
            onTimeout: () => throw TimeoutException('Sign in timed out'),
          );
      _user = _auth.currentUser;
      if (_user == null) throw Exception('Login failed');

      // Try to fetch profile, but do not block successful auth on transient Firestore issues.
      try {
        await loadProfile(force: true).timeout(
          _firestoreTimeout,
          onTimeout: () => throw TimeoutException('Profile loading timed out'),
        );
      } on FirebaseException catch (e) {
        if (_isTransientFirestoreError(e)) {
          _profile = _buildFallbackProfile(_user!);
          _hasCompletedQuestionSeriesCache = null;
        } else {
          rethrow;
        }
      } on TimeoutException {
        _profile = _buildFallbackProfile(_user!);
        _hasCompletedQuestionSeriesCache = null;
      }

      _profile ??= _buildFallbackProfile(_user!);
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> registerBasicProfile(
    AppUser userProfile, {
    required String password,
  }) async {
    _setBusy(true);
    fb.User? createdUser;
    var shouldRollbackCreatedUser = false;
    var shouldSignOutRecoveredUser = false;
    var profileSaved = false;
    try {
      _error = null;
      fb.UserCredential cred;
      try {
        cred = await _auth
            .registerWithEmail(userProfile.email, password)
            .timeout(
              _registrationTimeout,
              onTimeout: () => throw TimeoutException('Registration timed out'),
            );
        shouldRollbackCreatedUser = true;
      } on fb.FirebaseAuthException catch (e) {
        if (e.code != 'email-already-in-use') {
          rethrow;
        }
        cred = await _recoverExistingAuthAccount(
          email: userProfile.email,
          password: password,
        );
        shouldSignOutRecoveredUser = true;
      }
      final uid = cred.user?.uid;
      if (uid == null) throw Exception('Failed to create user');
      createdUser = cred.user;

      // Single lightweight write: basic profile only
      final profileWithDocuments = userProfile.copyWith(uid: uid);
      final now = DateTime.now().toIso8601String();
      try {
        await _firestore.ensureAcademicReferenceDataSeeded();
      } catch (e) {
        debugPrint('Failed to seed academic reference data during sign-up: $e');
        // Reference data seeding is best-effort and should not block sign-up.
      }
      await _firestore
          .upsertUserDoc(uid, {
            ...profileWithDocuments.toMap(),
            'assessmentCompleted': false,
            'hasCompletedInitialAssessment': false,
            'createdAt': now,
            'updatedAt': now,
          })
          .timeout(
            _firestoreTimeout,
            onTimeout: () => throw TimeoutException('Saving profile timed out'),
          );
      profileSaved = true;
      shouldRollbackCreatedUser = false;

      // Require explicit sign-in after registration
      await _auth.signOut().timeout(
        _registrationTimeout,
        onTimeout: () => throw TimeoutException('Sign out timed out'),
      );
      await _resetRegistrationState(uid);
    } catch (e) {
      if (profileSaved && createdUser != null) {
        await _bestEffortSignOut();
        await _resetRegistrationState(createdUser.uid);
        if (e is TimeoutException) {
          return;
        }
      } else if (shouldRollbackCreatedUser && createdUser != null) {
        await _deleteCreatedUserWithRetry(createdUser);
        try {
          await _auth.signOut();
        } catch (e) {
          debugPrint('Best-effort sign out failed: $e');
        }
      } else if (shouldSignOutRecoveredUser) {
        try {
          await _auth.signOut();
        } catch (e) {
          debugPrint('Best-effort operation failed: $e');
        }
      }
      _error = e.toString();
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<fb.UserCredential> _recoverExistingAuthAccount({
    required String email,
    required String password,
  }) async {
    late final fb.UserCredential cred;
    try {
      cred = await _auth
          .signInWithEmail(email, password)
          .timeout(
            _registrationTimeout,
            onTimeout: () => throw TimeoutException('Sign in timed out'),
          );
    } on fb.FirebaseAuthException catch (e) {
      if (_isExistingAccountCredentialError(e.code)) {
        throw _emailAlreadyInUseException();
      }
      rethrow;
    }

    final uid = cred.user?.uid;
    if (uid == null) {
      await _auth.signOut();
      throw _emailAlreadyInUseException();
    }

    try {
      final existingDoc = await _firestore
          .getUserDoc(uid)
          .timeout(_firestoreTimeout);
      if (existingDoc.exists) {
        await _auth.signOut();
        throw _emailAlreadyInUseException();
      }
      // Auth exists but profile doc is missing; caller continues normal register flow.
      return cred;
    } catch (e) {
      debugPrint('Auth operation failed: $e');
      await _auth.signOut();
      rethrow;
    }
  }

  bool _isExistingAccountCredentialError(String code) {
    return code == 'invalid-credential' ||
        code == 'invalid-login-credentials' ||
        code == 'wrong-password' ||
        code == 'user-not-found';
  }

  fb.FirebaseAuthException _emailAlreadyInUseException() {
    return fb.FirebaseAuthException(
      code: 'email-already-in-use',
      message: 'This email is already registered. Please sign in instead.',
    );
  }

  Future<void> _deleteCreatedUserWithRetry(fb.User user) async {
    const attempts = 3;
    for (var i = 0; i < attempts; i++) {
      try {
        await user.delete();
        return;
      } catch (e) {
        debugPrint('Retry loop failed: $e');
        if (i == attempts - 1) return;
        await Future<void>.delayed(Duration(milliseconds: 300 * (i + 1)));
      }
    }
  }

  Future<bool> hasCompletedQuestionSeries() async {
    if (_hasCompletedQuestionSeriesCache != null) {
      return _hasCompletedQuestionSeriesCache!;
    }
    if (_hasCompletedInFlight != null) {
      return _hasCompletedInFlight!;
    }

    final uid = _user?.uid ?? _auth.currentUser?.uid;
    if (uid == null) {
      return false;
    }

    _hasCompletedInFlight = _resolveCompletionStatus(uid);
    try {
      return await _hasCompletedInFlight!;
    } finally {
      _hasCompletedInFlight = null;
    }
  }

  Future<bool> _resolveCompletionStatus(String uid) async {
    try {
      final doc = await _firestore
          .getUserDoc(uid)
          .timeout(
            _quickCheckTimeout,
            onTimeout: () =>
                throw TimeoutException('Checking profile timed out'),
          );
      final data = doc.data();
      final hasCompleted = _initialAssessmentCompleted(data);
      _hasCompletedQuestionSeriesCache = hasCompleted;
      await _cache.setCachedAssessmentCompleted(uid, hasCompleted);
      if (hasCompleted) {
        return true;
      }
    } catch (e) {
      debugPrint('Cache access failed: $e');
      final cached = _cache.getCachedAssessmentCompleted(uid);
      if (cached != null) {
        _hasCompletedQuestionSeriesCache = cached;
        return cached;
      }
      // Fall back to assessment history.
    }

    try {
      final hasHistory = await _firestore
          .hasUserAssessment(uid)
          .timeout(
            _quickCheckTimeout,
            onTimeout: () =>
                throw TimeoutException('Checking history timed out'),
          );
      _hasCompletedQuestionSeriesCache = hasHistory;
      await _cache.setCachedAssessmentCompleted(uid, hasHistory);
      return hasHistory;
    } catch (e) {
      debugPrint('Cache access failed: $e');
      final cached = _cache.getCachedAssessmentCompleted(uid);
      _hasCompletedQuestionSeriesCache = cached ?? false;
      return cached ?? false;
    }
  }

  bool _initialAssessmentCompleted(Map<String, dynamic>? data) {
    if (data == null) {
      return false;
    }
    return data['hasCompletedInitialAssessment'] == true ||
        data['assessmentCompleted'] == true;
  }

  void markQuestionSeriesCompletedLocal() {
    _hasCompletedQuestionSeriesCache = true;
    final uid = _user?.uid;
    if (uid != null) {
      unawaited(_cache.setCachedAssessmentCompleted(uid, true));
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    final uid = _user?.uid;
    await _auth.signOut();
    if (uid != null) {
      await _cache.clearUserProfile(uid);
    }
    _user = null;
    _profile = null;
    _hasCompletedQuestionSeriesCache = null;
    notifyListeners();
  }

  Future<void> _resetRegistrationState(String uid) async {
    await _cache.clearUserProfile(uid);
    _user = null;
    _profile = null;
    _hasCompletedQuestionSeriesCache = false;
  }

  Future<void> _bestEffortSignOut() async {
    try {
      await _auth.signOut();
    } catch (e) {
      debugPrint('Best-effort operation failed: $e');
    }
  }

  void _setBusy(bool v) {
    _busy = v;
    notifyListeners();
  }

  bool _isTransientFirestoreError(FirebaseException e) {
    return e.plugin == 'cloud_firestore' &&
        (e.code == 'unavailable' ||
            e.code == 'deadline-exceeded' ||
            e.message?.toLowerCase().contains('client is offline') == true);
  }

  AppUser _buildFallbackProfile(fb.User user) {
    final email = user.email ?? '';
    final inferredFirstName = email.contains('@')
        ? email.split('@').first
        : 'User';
    return AppUser(
      uid: user.uid,
      firstName: inferredFirstName,
      lastName: '',
      email: email,
      mobile: '',
    );
  }

  Future<void> _restoreCachedProfileForUser(String uid) async {
    if (_profile != null) {
      return;
    }
    final cachedProfile = _cache.getCachedUserProfile(uid);
    if (cachedProfile == null) {
      return;
    }
    _profile = AppUser.fromMap(cachedProfile);
    _hasCompletedQuestionSeriesCache =
        _cache.getCachedAssessmentCompleted(uid) ?? false;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

extension _AppUserCopy on AppUser {
  AppUser copyWith({
    String? uid,
    String? firstName,
    String? middleName,
    String? lastName,
    String? email,
    String? mobile,
    String? course,
    String? classLevel,
    double? sscPercentage,
    double? hscPercentage,
  }) {
    return AppUser(
      uid: uid ?? this.uid,
      firstName: firstName ?? this.firstName,
      middleName: middleName ?? this.middleName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      mobile: mobile ?? this.mobile,
      course: course ?? this.course,
      classLevel: classLevel ?? this.classLevel,
      sscPercentage: sscPercentage ?? this.sscPercentage,
      hscPercentage: hscPercentage ?? this.hscPercentage,
    );
  }
}
