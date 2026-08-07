import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/user_model.dart';
import '../services/app_cache_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../theme/app_ui.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _firestore = FirestoreService();
  final _auth = AuthService();
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _middleNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  AppUser? _currentUser;
  Map<String, dynamic> _currentSelection = const <String, dynamic>{};
  Map<String, dynamic>? _pendingEmailChange;
  bool _loading = false;
  bool _loadingProfile = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) {
        setState(() {
          _error = 'Not authenticated';
          _loadingProfile = false;
        });
        return;
      }
      try {
        await _firestore.synchronizeUserEmailWithAuth(
          uid: uid,
          authEmail: _auth.currentUser?.email,
        );
      } catch (e) {
        debugPrint('Email sync failed: $e');
        // Best-effort email sync.
      }
      final doc = await _firestore
          .getUserDocOptimized(uid)
          .timeout(const Duration(seconds: 8));
      if (!doc.exists) {
        setState(() {
          _error = 'Profile not found';
          _loadingProfile = false;
        });
        return;
      }

      final data = doc.data()!;
      await AppCacheService.instance.cacheUserProfile(uid, data);
      final user = AppUser.fromMap(data);
      setState(() {
        _currentUser = user;
        _currentSelection = _firestore.resolveCurrentSelectionFromUserData(
          data,
        );
        _pendingEmailChange = _firestore.pendingEmailChangeFromUserData(data);
        _firstNameCtrl.text = user.firstName;
        _middleNameCtrl.text = user.middleName ?? '';
        _lastNameCtrl.text = user.lastName;
        _mobileCtrl.text = user.mobile;
        _emailCtrl.text = user.email;
        _loadingProfile = false;
        _error = null;
      });
    } on FirebaseException {
      setState(() {
        _error = 'Failed to load profile data.';
        _loadingProfile = false;
      });
    } on TimeoutException {
      setState(() {
        _error = 'Loading took too long. Please retry.';
        _loadingProfile = false;
      });
    } catch (e) {
      debugPrint('Profile operation failed: $e');
      setState(() {
        _error = 'Unable to load profile.';
        _loadingProfile = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final canSave = await NetworkGuardService.requireInternet(
        context,
        message: 'Internet connection is required to update your profile.',
        dedupeKey: 'profile_update',
      );
      if (!mounted) {
        return;
      }
      if (!canSave) {
        setState(() => _loading = false);
        return;
      }

      final activeUser = await _auth.requireCurrentUser(
        reload: true,
        refreshToken: true,
      );
      final newEmail = _emailCtrl.text.trim().toLowerCase();
      final currentEmail = (activeUser.email ?? _currentUser!.email)
          .trim()
          .toLowerCase();
      String? pendingEmail;

      if (newEmail != currentEmail) {
        await activeUser.verifyBeforeUpdateEmail(newEmail);
        pendingEmail = newEmail;
      }

      await _firestore
          .updateEditableProfile(
            uid: activeUser.uid,
            firstName: _firstNameCtrl.text.trim(),
            middleName: _middleNameCtrl.text,
            lastName: _lastNameCtrl.text.trim(),
            mobile: _mobileCtrl.text.trim(),
            currentEmail: currentEmail,
            pendingEmail: pendingEmail,
          )
          .timeout(const Duration(seconds: 10));

      final refreshedDoc = await _firestore.getUserDocOptimized(activeUser.uid);
      final refreshedData = refreshedDoc.data();
      if (refreshedData != null) {
        await AppCacheService.instance.cacheUserProfile(
          activeUser.uid,
          refreshedData,
        );
      }

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newEmail == currentEmail
                ? 'Profile updated successfully.'
                : 'Profile updated. Verify your new email address to finish the email change before it replaces your current email.',
          ),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.of(context).pop(true);
    } on fb.FirebaseAuthException catch (e) {
      setState(() {
        _error = _mapAuthError(e);
      });
    } on FirebaseException catch (e) {
      setState(() {
        _error = e.message ?? 'Could not update your profile right now.';
      });
    } on TimeoutException {
      setState(() {
        _error = 'Saving took too long. Please try again.';
      });
    } catch (e) {
      debugPrint('Profile operation failed: $e');
      setState(() {
        _error = 'Unable to save profile changes right now.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String _mapAuthError(fb.FirebaseAuthException error) {
    switch (error.code) {
      case 'requires-recent-login':
        return 'For security, sign in again before changing your email address.';
      case 'email-already-in-use':
        return 'That email address is already being used by another account.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'network-request-failed':
        return 'Network issue detected. Please check your connection and try again.';
      default:
        return error.message ?? 'Could not update your profile.';
    }
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _middleNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Edit Profile',
      child: _loadingProfile
          ? const Center(child: CircularProgressIndicator())
          : _currentUser == null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_error ?? 'Profile unavailable'),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _loadingProfile = true;
                        _error = null;
                      });
                      _loadProfile();
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : _buildForm(),
    );
  }

  Widget _buildForm() {
    final selectedClass = _currentSelection['selectedClass']?.toString();
    final selectedSemester = _currentSelection['selectedSemester'];
    final selectedSubjects =
        (_currentSelection['subjects'] as List?)?.cast<String>() ??
        const <String>[];
    final pendingEmail = _pendingEmailChange?['email']?.toString();

    return AppSurfaceCard(
      child: Form(
        key: _formKey,
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'Editable Information',
              style: TextStyle(
                color: AppUiColors.title,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'You can update your contact and identity details here. Academic details remain locked.',
              style: TextStyle(color: AppUiColors.body),
            ),
            if (pendingEmail != null && pendingEmail.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF1FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFD8E4FF)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppUiColors.primaryBlue,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'A verification email has already been sent to $pendingEmail. Your current email stays active until that change is confirmed.',
                        style: const TextStyle(
                          color: AppUiColors.body,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _firstNameCtrl,
              decoration: const InputDecoration(labelText: 'Name *'),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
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
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter your last name'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _mobileCtrl,
              decoration: const InputDecoration(
                labelText: 'Mobile Number (10 digits) *',
              ),
              keyboardType: TextInputType.phone,
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter mobile number';
                }
                if (!RegExp(r'^\d{10}$').hasMatch(v.trim())) {
                  return 'Mobile must be exactly 10 digits';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emailCtrl,
              decoration: const InputDecoration(labelText: 'Email *'),
              keyboardType: TextInputType.emailAddress,
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter email';
                }
                if (!RegExp(
                  r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                ).hasMatch(v.trim())) {
                  return 'Enter a valid email';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            const Text(
              'Read-Only Information',
              style: TextStyle(
                color: AppUiColors.title,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'These fields are shown for reference and cannot be edited here.',
              style: TextStyle(color: AppUiColors.body),
            ),
            const SizedBox(height: 14),
            _ReadOnlyField(
              label: 'Course / Field',
              value: AcademicCatalog.courseLabel(_currentUser!.course),
            ),
            const SizedBox(height: 12),
            _ReadOnlyField(
              label: 'Current Class',
              value: _currentUser!.classLevel ?? selectedClass ?? '-',
            ),
            const SizedBox(height: 12),
            _ReadOnlyField(
              label: 'HSC Marks',
              value: _currentUser!.hscPercentage?.toStringAsFixed(2) ?? '-',
            ),
            const SizedBox(height: 12),
            _ReadOnlyField(
              label: 'SSC Marks',
              value: _currentUser!.sscPercentage?.toStringAsFixed(2) ?? '-',
            ),
            const SizedBox(height: 12),
            _ReadOnlyField(
              label: 'Current Class Level',
              value: selectedClass == null
                  ? '-'
                  : '${AcademicCatalog.classLevelLabel(selectedClass)} ($selectedClass)',
            ),
            const SizedBox(height: 12),
            _ReadOnlyField(
              label: 'Current Semester Subjects',
              value: selectedSemester == null
                  ? 'No semester selected yet'
                  : selectedSubjects.isEmpty
                  ? 'Semester $selectedSemester selected, but no subjects are active yet'
                  : 'Semester $selectedSemester: ${selectedSubjects.join(', ')}',
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
              const SizedBox(height: 12),
            ],
            ElevatedButton(
              onPressed: _loading ? null : _save,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  final String label;
  final String value;

  const _ReadOnlyField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      enabled: false,
      maxLines: label == 'Current Semester Subjects' ? 3 : 1,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.lock_outline_rounded),
      ),
    );
  }
}
