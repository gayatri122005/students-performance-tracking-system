import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/user_model.dart';
import '../services/app_cache_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../theme/app_ui.dart';
import 'edit_profile_screen.dart';

class ProfileScreenSimple extends StatefulWidget {
  const ProfileScreenSimple({super.key});

  @override
  State<ProfileScreenSimple> createState() => _ProfileScreenSimpleState();
}

class _ProfileScreenSimpleState extends State<ProfileScreenSimple> {
  final _auth = AuthService();
  final _firestore = FirestoreService();

  AppUser? _user;
  Map<String, dynamic> _currentSelection = const <String, dynamic>{};
  Map<String, dynamic>? _pendingEmailChange;
  bool _loading = true;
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
          _loading = false;
          _error = 'Not authenticated';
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
        // Best-effort sync to keep Firestore email aligned with Auth.
      }
      final doc = await _firestore
          .getUserDocOptimized(uid)
          .timeout(const Duration(seconds: 8));
      if (!doc.exists) {
        setState(() {
          _loading = false;
          _error = 'Profile not found';
        });
        return;
      }

      final data = doc.data()!;
      await AppCacheService.instance.cacheUserProfile(uid, data);
      setState(() {
        _user = AppUser.fromMap(data);
        _currentSelection = _firestore.resolveCurrentSelectionFromUserData(
          data,
        );
        _pendingEmailChange = _firestore.pendingEmailChangeFromUserData(data);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      debugPrint('Profile load failed: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Could not load profile. Pull to refresh.';
      });
    }
  }

  Future<void> _navigateEdit() async {
    final updated = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    if (updated == true && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
      await _loadProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Profile',
      actions: [
        IconButton(
          icon: const Icon(Icons.edit, color: Colors.white),
          tooltip: 'Edit Profile',
          onPressed: _loading || _user == null ? null : _navigateEdit,
        ),
      ],
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_error!),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _loading = true;
                          _error = null;
                        });
                        _loadProfile();
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : _buildProfileView(),
    );
  }

  Widget _buildProfileView() {
    final user = _user!;
    final selectedClass = _currentSelection['selectedClass']?.toString();
    final selectedSemester = _currentSelection['selectedSemester'];
    final selectedSubjects =
        (_currentSelection['subjects'] as List?)?.cast<String>() ??
        const <String>[];
    final pendingEmail = _pendingEmailChange?['email']?.toString();

    return ListView(
      children: [
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Profile Overview',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Editable details can be changed from the edit screen. Academic details stay read-only to preserve data integrity.',
                style: TextStyle(color: AppUiColors.body, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (pendingEmail != null && pendingEmail.trim().isNotEmpty) ...[
          AppSurfaceCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.mark_email_unread_outlined,
                  color: AppUiColors.primaryBlue,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Email Change Pending Verification',
                        style: TextStyle(
                          color: AppUiColors.title,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your current profile email stays active until $pendingEmail is verified from the link sent by Firebase.',
                        style: const TextStyle(
                          color: AppUiColors.body,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        _ProfileSectionCard(
          title: 'Editable Information',
          subtitle:
              'These details can be updated from the edit profile screen.',
          children: [
            _ProfileFieldTile(label: 'Name', value: user.firstName),
            _ProfileFieldTile(
              label: 'Middle Name',
              value: _valueOrDash(user.middleName),
            ),
            _ProfileFieldTile(label: 'Last Name', value: user.lastName),
            _ProfileFieldTile(label: 'Mobile Number', value: user.mobile),
            _ProfileFieldTile(label: 'Email', value: user.email),
          ],
        ),
        const SizedBox(height: 12),
        _ProfileSectionCard(
          title: 'Academic Information',
          subtitle:
              'These details are view-only and managed elsewhere in the app.',
          children: [
            _ProfileFieldTile(
              label: 'Course / Field',
              value: AcademicCatalog.courseLabel(user.course),
              isReadOnly: true,
            ),
            _ProfileFieldTile(
              label: 'Current Class',
              value: _valueOrDash(user.classLevel ?? selectedClass),
              isReadOnly: true,
            ),
            _ProfileFieldTile(
              label: 'HSC Marks',
              value: _scoreOrDash(user.hscPercentage),
              isReadOnly: true,
            ),
            _ProfileFieldTile(
              label: 'SSC Marks',
              value: _scoreOrDash(user.sscPercentage),
              isReadOnly: true,
            ),
            _ProfileFieldTile(
              label: 'Current Class Level',
              value: selectedClass == null
                  ? '-'
                  : '${AcademicCatalog.classLevelLabel(selectedClass)} ($selectedClass)',
              isReadOnly: true,
            ),
            _ProfileFieldTile(
              label: 'Current Semester Subjects',
              value: selectedSemester == null
                  ? 'No semester selected yet'
                  : selectedSubjects.isEmpty
                  ? 'Semester $selectedSemester selected, but no subjects are active yet'
                  : 'Semester $selectedSemester: ${selectedSubjects.join(', ')}',
              isReadOnly: true,
            ),
          ],
        ),
      ],
    );
  }

  String _valueOrDash(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? '-' : trimmed;
  }

  String _scoreOrDash(double? value) {
    return value == null ? '-' : value.toStringAsFixed(2);
  }
}

class _ProfileSectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;

  const _ProfileSectionCard({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: AppUiColors.body)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _ProfileFieldTile extends StatelessWidget {
  final String label;
  final String value;
  final bool isReadOnly;

  const _ProfileFieldTile({
    required this.label,
    required this.value,
    this.isReadOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isReadOnly ? const Color(0xFFF6F7FB) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isReadOnly ? const Color(0xFFD9DFEB) : AppUiColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppUiColors.body,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isReadOnly
                      ? const Color(0xFFE9EDF5)
                      : const Color(0xFFEAF1FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isReadOnly ? 'Read only' : 'Editable',
                  style: TextStyle(
                    color: isReadOnly
                        ? const Color(0xFF475467)
                        : AppUiColors.primaryBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
