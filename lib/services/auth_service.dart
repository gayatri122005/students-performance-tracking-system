import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  static bool _persistenceConfigured = false;

  String _normalizeEmail(String email) => email.trim().toLowerCase();

  User? get currentUser => _auth.currentUser;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<void> ensurePersistenceConfigured() async {
    if (_persistenceConfigured) {
      return;
    }

    if (kIsWeb) {
      await _auth.setPersistence(Persistence.LOCAL);
    }

    _persistenceConfigured = true;
  }

  Future<UserCredential> signInWithEmail(String email, String password) {
    return _auth.signInWithEmailAndPassword(
      email: _normalizeEmail(email),
      password: password,
    );
  }

  Future<UserCredential> registerWithEmail(String email, String password) {
    return _auth.createUserWithEmailAndPassword(
      email: _normalizeEmail(email),
      password: password,
    );
  }

  Future<User?> loginWithEmailPassword(String email, String password) async {
    final cred = await signInWithEmail(email, password);
    return cred.user;
  }

  Future<User?> registerWithEmailPassword(String email, String password) async {
    final cred = await registerWithEmail(email, password);
    return cred.user;
  }

  Future<User> requireCurrentUser({
    bool reload = false,
    bool refreshToken = false,
  }) async {
    var user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-signed-in',
        message: 'Your session has expired. Please sign in again.',
      );
    }

    if (reload) {
      await user.reload();
      user = _auth.currentUser;
    }

    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-signed-in',
        message: 'Your session has expired. Please sign in again.',
      );
    }

    if (refreshToken) {
      await user.getIdToken(true);
      user = _auth.currentUser ?? user;
    }

    return user;
  }

  Future<void> signOut() => _auth.signOut();
}
