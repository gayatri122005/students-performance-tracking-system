import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:provider/provider.dart';
import '../models/academic_catalog.dart';
import '../models/user_model.dart';
import '../state/auth_controller.dart';
import '../theme/app_ui.dart';
import 'dart:async';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _middleNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _sscMarksCtrl = TextEditingController();
  final _hscMarksCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _loading = false;
  String? _error;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _selectedCourse;

  void _setLoading(bool value) {
    if (!mounted) return;
    setState(() => _loading = value);
  }

  void _setError(String? value) {
    if (!mounted) return;
    setState(() => _error = value);
  }

  void _clearError() {
    if (_error == null || !mounted) return;
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _middleNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    _sscMarksCtrl.dispose();
    _hscMarksCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  String? _validateMarks(String? v, String label) {
    if (v == null || v.trim().isEmpty) return 'Enter $label percentage';
    final cleaned = v.trim();
    final parsed = double.tryParse(cleaned);
    if (parsed == null) return 'Enter a valid number for $label';
    if (parsed < 0 || parsed > 100) return '$label percentage must be 0-100';
    final parts = cleaned.split('.');
    final decimalPart = parts.length > 1 ? parts[1] : '';
    if (decimalPart.length > 2) {
      return '$label percentage can have up to 2 decimal places';
    }
    return null;
  }

  Future<void> _register() async {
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
      final appUser = AppUser(
        uid: '',
        firstName: _firstNameCtrl.text.trim(),
        middleName: _middleNameCtrl.text.trim().isEmpty
            ? null
            : _middleNameCtrl.text.trim(),
        lastName: _lastNameCtrl.text.trim(),
        email: email,
        mobile: _mobileCtrl.text.trim(),
        course: _selectedCourse,
        sscPercentage: double.parse(_sscMarksCtrl.text.trim()),
        hscPercentage: double.parse(_hscMarksCtrl.text.trim()),
      );

      // Auth + one lightweight Firestore write via controller
      await context.read<AuthController>().registerBasicProfile(
        appUser,
        password: password,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Registration successful! Please sign in to start your basic assessment.',
          ),
          backgroundColor: Colors.green,
          duration: Duration(milliseconds: 1200),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil('/signin', (route) => false);
    } on TimeoutException {
      _setError(
        'Registration took longer than 10 seconds. Please check your connection and try again.',
      );
    } on fb.FirebaseAuthException catch (e) {
      debugPrint(
        'FirebaseAuthException during register: ${e.code} ${e.message}',
      );
      if (e.code == 'email-already-in-use' ||
          e.code == 'credential-already-in-use') {
        if (mounted) {
          await _showEmailExistsDialog(_emailCtrl.text.trim().toLowerCase());
        }
        return;
      }
      _setError(_mapAuthError(e));
    } on FirebaseException catch (e) {
      debugPrint(
        'FirebaseException during register: ${e.plugin} ${e.code} ${e.message}',
      );
      _setError(_mapFirestoreError(e));
    } catch (e, st) {
      debugPrint('Registration error: $e\n$st');
      _setError(_mapGenericError(e.toString()));
    } finally {
      _setLoading(false);
    }
  }

  String _mapAuthError(fb.FirebaseAuthException e) {
    switch (e.code) {
      case 'network-request-failed':
        return 'Network issue detected. Please check your connection and try again.';
      case 'email-already-in-use':
      case 'credential-already-in-use':
        return 'This email is already registered. Please sign in instead.';
      case 'invalid-credential':
      case 'invalid-login-credentials':
        return 'This email is already registered or the supplied credentials are invalid. Please sign in instead or use a different email.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'operation-not-allowed':
        return 'Email/password sign-up is disabled in Firebase Authentication. Enable the Email/Password provider in Firebase console.';
      case 'invalid-api-key':
      case 'api-key-not-valid':
        return 'Firebase API key is invalid for this build. Verify lib/firebase_options.dart and the Android Firebase config files.';
      case 'app-not-authorized':
        return 'This app is not authorized for the configured Firebase project. Verify applicationId, google-services.json, and firebase_options.dart.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      default:
        return e.message ?? 'Registration failed. Please try again.';
    }
  }

  String _mapFirestoreError(FirebaseException e) {
    if (e.plugin == 'cloud_firestore') {
      switch (e.code) {
        case 'unavailable':
        case 'deadline-exceeded':
          return 'Unable to save your profile right now. Please check your connection and try again.';
        case 'permission-denied':
          return 'Permission denied while saving your profile. Please contact support.';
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
    return 'Registration failed. $message';
  }

  Future<void> _showEmailExistsDialog(String email) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Account Already Exists'),
          content: const Text(
            'An account with this email already exists. Sign in to continue.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                if (mounted) {
                  setState(() => _error = null);
                }
                Navigator.of(context).pushNamedAndRemoveUntil(
                  '/signin',
                  (route) => false,
                  arguments: email,
                );
              },
              child: const Text('Go to Sign In'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Create Account',
      subtitle: 'Set up your user profile',
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          children: [
            AppSurfaceCard(
              child: Column(
                children: [
                  TextFormField(
                    controller: _firstNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'First Name *',
                    ),
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _clearError(),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter first name'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _middleNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Middle Name (optional)',
                    ),
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _lastNameCtrl,
                    decoration: const InputDecoration(labelText: 'Last Name *'),
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _clearError(),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter last name'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _emailCtrl,
                    decoration: const InputDecoration(labelText: 'Email *'),
                    keyboardType: TextInputType.emailAddress,
                    onChanged: (_) => _clearError(),
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (value.isEmpty) return 'Enter email';
                      if (!_emailRegex.hasMatch(value)) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _mobileCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number (10 digits) *',
                    ),
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => _clearError(),
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (value.isEmpty) return 'Enter mobile number';
                      if (!RegExp(r'^\d{10}$').hasMatch(value)) {
                        return 'Mobile must be exactly 10 digits';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _sscMarksCtrl,
                    decoration: const InputDecoration(
                      labelText: 'SSC Percentage *',
                      hintText: 'Example: 87.50',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => _clearError(),
                    validator: (v) => _validateMarks(v, 'SSC'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _hscMarksCtrl,
                    decoration: const InputDecoration(
                      labelText: 'HSC Percentage *',
                      hintText: 'Example: 78.25',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => _clearError(),
                    validator: (v) => _validateMarks(v, 'HSC'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCourse,
                    decoration: const InputDecoration(
                      labelText: 'Course / Field *',
                    ),
                    items: AcademicCatalog.courses
                        .map(
                          (course) => DropdownMenuItem<String>(
                            value: course.code,
                            child: Text('${course.label} (${course.code})'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      _clearError();
                      setState(() => _selectedCourse = value);
                    },
                    validator: (value) =>
                        value == null ? 'Select your course' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordCtrl,
                    decoration: InputDecoration(
                      labelText: 'Password *',
                      hintText: 'Minimum 6 characters',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                    obscureText: _obscurePassword,
                    onChanged: (_) => _clearError(),
                    validator: (v) {
                      final value = v ?? '';
                      if (value.isEmpty) return 'Enter password';
                      if (value.length < 6) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmPasswordCtrl,
                    decoration: InputDecoration(
                      labelText: 'Confirm Password *',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () => setState(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        ),
                      ),
                    ),
                    obscureText: _obscureConfirmPassword,
                    onChanged: (_) => _clearError(),
                    validator: (v) {
                      if (v == null || v.isEmpty) {
                        return 'Confirm your password';
                      }
                      if (v != _passwordCtrl.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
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
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _loading ? null : _register,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(Colors.white),
                      ),
                    )
                  : const Text('Register'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _loading
                  ? null
                  : () => Navigator.of(context).pushReplacementNamed('/signin'),
              child: const Text('Already have an account? Sign In'),
            ),
          ],
        ),
      ),
    );
  }
}
