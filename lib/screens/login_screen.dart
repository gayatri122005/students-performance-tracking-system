import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:provider/provider.dart';
import '../state/auth_controller.dart';
import '../theme/app_ui.dart';
import 'dart:async';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _initializedFromArgs = false;

  bool _loading = false;
  String? _error;

  void _setLoading(bool value) {
    if (!mounted) return;
    setState(() => _loading = value);
  }

  void _setError(String? value) {
    if (!mounted) return;
    setState(() => _error = value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedFromArgs) {
      return;
    }
    _initializedFromArgs = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.trim().isNotEmpty) {
      _emailCtrl.text = args.trim().toLowerCase();
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final email = _emailCtrl.text.trim().toLowerCase();
      final password = _passwordCtrl.text;
      // Authenticate securely; minimal profile doc fetch (lazy) happens in controller
      await context.read<AuthController>().signIn(email, password);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login successful! Welcome back.')),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/gate');
    } on TimeoutException {
      _setError('Request timed out. Please try again.');
    } on fb.FirebaseAuthException catch (e) {
      _setError(_mapAuthError(e));
    } on FirebaseException catch (e) {
      _setError(_mapFirestoreError(e));
    } on Exception catch (e) {
      _setError(_mapGenericError(e.toString()));
    } catch (e) {
      _setError(_mapGenericError(e.toString()));
    } finally {
      _setLoading(false);
    }
  }

  String _mapAuthError(fb.FirebaseAuthException e) {
    switch (e.code) {
      case 'network-request-failed':
        return 'Network issue detected. Please check your connection and try again.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Invalid email or password.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'user-disabled':
        return 'This account is disabled. Contact support.';
      default:
        return e.message ?? 'Login failed. Please try again.';
    }
  }

  String _mapFirestoreError(FirebaseException e) {
    if (e.plugin == 'cloud_firestore') {
      switch (e.code) {
        case 'unavailable':
        case 'deadline-exceeded':
          return 'Service is temporarily unavailable. Please try again in a moment.';
        case 'permission-denied':
          return 'You do not have permission to access this account data.';
      }
    }
    return _mapGenericError(e.toString());
  }

  String _mapGenericError(String raw) {
    final message = raw.replaceFirst('Exception: ', '');
    final lowered = message.toLowerCase();
    if (lowered.contains('client is offline')) {
      return 'Unable to reach the server right now. Please retry.';
    }
    if (lowered.contains('timed out')) {
      return 'Request timed out. Please try again.';
    }
    return 'Login failed. $message';
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Sign In',
      subtitle: 'Continue your performance journey',
      child: Form(
        key: _formKey,
        child: ListView(
          children: [
            AppSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Welcome !',
                    style: TextStyle(
                      color: AppUiColors.title,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Sign in with your registered email and password.',
                    style: TextStyle(color: AppUiColors.body, fontSize: 15),
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email *',
                      hintText: 'Enter your email',
                    ),
                    keyboardType: TextInputType.emailAddress,
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (value.isEmpty) return 'Enter email';
                      if (!_emailRegex.hasMatch(value)) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _passwordCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Password *',
                      hintText: 'Enter your password',
                    ),
                    obscureText: true,
                    validator: (v) =>
                        (v == null || v.isEmpty) ? 'Enter password' : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null)
              AppSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFB42318),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : _login,
                child: _loading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    : const Text('Login'),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/signup'),
                child: const Text('Don\'t have an account? Register here'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
