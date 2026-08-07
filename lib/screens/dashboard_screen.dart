import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../services/assessment_recommendation_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../theme/app_ui.dart';
import '../widgets/dashboard_analytics_section.dart';
import 'study_resources_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _firestore = FirestoreService();
  final _auth = AuthService();
  String? _uid;
  bool _savingClassLevel = false;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void initState() {
    super.initState();
    _uid = _auth.currentUser?.uid;
  }

  Future<void> _refreshDashboard() async {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _navigateAuthorized(String routeName) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      _showMessage('Please sign in first.');
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/signin');
      }
      return;
    }
    try {
      final doc = await _firestore
          .getUserDocOptimized(uid)
          .timeout(const Duration(seconds: 8));
      if (!doc.exists) {
        _showMessage('User profile not found. Access denied.');
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pushNamed(routeName);
    } on TimeoutException {
      _showMessage('Could not verify your profile right now. Please retry.');
    } on FirebaseException catch (e) {
      debugPrint('Firebase error on dashboard: $e');
      _showMessage('Could not verify your profile right now. Please retry.');
    } catch (_) {
      _showMessage('Something went wrong while opening this screen.');
    }
  }

  Future<bool> _hasAuthorizedUser() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      _showMessage('Please sign in first.');
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/signin');
      }
      return false;
    }
    try {
      final doc = await _firestore
          .getUserDocOptimized(uid)
          .timeout(const Duration(seconds: 8));
      if (!doc.exists) {
        _showMessage('User profile not found. Access denied.');
        return false;
      }
      return true;
    } on TimeoutException {
      _showMessage('Could not verify your profile right now. Please retry.');
      return false;
    } on FirebaseException catch (e) {
      debugPrint('Firebase error on dashboard: $e');
      _showMessage('Could not verify your profile right now. Please retry.');
      return false;
    } catch (_) {
      _showMessage('Something went wrong while opening this screen.');
      return false;
    }
  }

  Future<void> _openDrawerPage(
    Widget page, {
    bool requiresInternet = false,
    String? offlineMessage,
    String offlineKey = 'drawer_navigation',
  }) async {
    Navigator.of(context).pop();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    final allowed = await _hasAuthorizedUser();
    if (!allowed || !mounted) return;
    if (requiresInternet) {
      final canProceed = await NetworkGuardService.requireInternet(
        context,
        message:
            offlineMessage ?? 'Internet connection is required to proceed.',
        dedupeKey: offlineKey,
      );
      if (!canProceed || !mounted) {
        return;
      }
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Set<String> _completedSemesterIds(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final completed = <String>{};
    for (final doc in docs) {
      if (doc.data()['step2_completed'] == true) {
        completed.add(doc.id);
      }
    }
    return completed;
  }

  Future<void> _handleSidebarClassSelection({
    required String uid,
    required Map<String, dynamic>? userData,
    required String classLevel,
    required Set<String> completedSemesterIds,
  }) async {
    if (_savingClassLevel) return;

    final blockedReason = _firestore.validateClassSelectionChange(
      classLevel: classLevel,
      completedSemesterIds: completedSemesterIds,
    );
    if (blockedReason != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(blockedReason)));
      return;
    }

    setState(() => _savingClassLevel = true);
    try {
      final canUpdate = await NetworkGuardService.requireInternet(
        context,
        message:
            'Internet connection is required to update your current class.',
        dedupeKey: 'update_current_class',
      );
      if (!canUpdate) {
        return;
      }

      await _firestore.updateActiveClassSelection(
        uid: uid,
        userData: userData,
        classLevel: classLevel,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Current class level set to $classLevel.')),
      );
    } catch (e) {
      debugPrint('Dashboard operation failed: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update current class level. Please retry.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _savingClassLevel = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid ?? _auth.currentUser?.uid;

    return AppScreenShell(
      title: 'Dashboard',
      subtitle: 'Live analytics for your active class scope',
      showBackButton: false,
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              color: AppUiColors.primaryBlue,
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 18),
              child: uid == null
                  ? const Text(
                      'Guest User',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      stream: _firestore.userDoc(uid).snapshots(),
                      builder: (context, snapshot) {
                        final userData = snapshot.data?.data();
                        final currentSelection = _firestore
                            .resolveCurrentSelectionFromUserData(userData);
                        final currentClass = currentSelection['selectedClass']
                            ?.toString();
                        final name = userData == null
                            ? 'User'
                            : _fullNameFromData(userData);

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Logged in as',
                              style: TextStyle(color: Color(0xFFDCE7FF)),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Current class scope: ${currentClass ?? '-'}',
                              style: const TextStyle(color: Color(0xFFDCE7FF)),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            const ListTile(
              title: Text(
                'Dashboard',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('Dashboard'),
              onTap: () => Navigator.of(context).pop(),
            ),
            if (uid != null)
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _firestore.userDoc(uid).snapshots(),
                builder: (context, snapshot) {
                  final userData = snapshot.data?.data();
                  final currentSelection = _firestore
                      .resolveCurrentSelectionFromUserData(userData);
                  final currentClass = currentSelection['selectedClass']
                      ?.toString();
                  final semesters = AcademicCatalog.getAvailableSemesters(
                    currentClass,
                  );

                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _firestore.academicProgressStream(uid),
                    builder: (context, progressSnapshot) {
                      final completedSemesterIds = _completedSemesterIds(
                        progressSnapshot.data?.docs ??
                            const <
                              QueryDocumentSnapshot<Map<String, dynamic>>
                            >[],
                      );

                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(height: 1),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                const Icon(
                                  Icons.school_outlined,
                                  color: AppUiColors.primaryBlue,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'Class Selection',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: ['FY', 'SY', 'TY'].map((level) {
                                final isSelected = currentClass == level;
                                return ChoiceChip(
                                  label: Text(level),
                                  selected: isSelected,
                                  onSelected: _savingClassLevel
                                      ? null
                                      : (_) => _handleSidebarClassSelection(
                                          uid: uid,
                                          userData: userData,
                                          classLevel: level,
                                          completedSemesterIds:
                                              completedSemesterIds,
                                        ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'This active class is used across subjects, assessments, predictions, and analytics.',
                              style: TextStyle(color: AppUiColors.body),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Current scope: ${currentClass ?? '-'} (${AcademicCatalog.classLevelLabel(currentClass)})',
                              style: const TextStyle(
                                color: AppUiColors.title,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (semesters.isEmpty)
                              const Text(
                                'Select FY, SY, or TY above to activate a class scope.',
                                style: TextStyle(color: AppUiColors.body),
                              )
                            else
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: semesters
                                    .map(
                                      (semester) =>
                                          Chip(label: Text('Sem $semester')),
                                    )
                                    .toList(),
                              ),
                            const SizedBox(height: 14),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.calendar_view_week_rounded,
                              ),
                              title: const Text('Semester Selection'),
                              subtitle: Text(
                                currentClass == null
                                    ? 'Select a class first to unlock semesters.'
                                    : 'Choose from Sem ${semesters.join(', Sem ')} for the active class.',
                              ),
                              enabled:
                                  !_savingClassLevel && currentClass != null,
                              onTap: !_savingClassLevel && currentClass != null
                                  ? () => _navigateAuthorized(
                                      '/semester-selection',
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            const Divider(height: 1),
            const ListTile(
              title: Text(
                'Assessments',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_rounded),
              title: const Text('Recommended Assessments'),
              onTap: () => _openDrawerPage(const StudyResourcesScreen()),
            ),
            if (uid != null)
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _firestore.userDoc(uid).snapshots(),
                builder: (context, userDocSnapshot) {
                  final currentSelection = _firestore
                      .resolveCurrentSelectionFromUserData(
                        userDocSnapshot.data?.data(),
                      );
                  final currentClass = currentSelection['selectedClass']
                      ?.toString();

                  if (currentClass == null) {
                    return const SizedBox.shrink();
                  }

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: Column(
                      children: [
                        ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: const Icon(Icons.chevron_right_rounded),
                          title: const Text(
                            'Based on Previous Performance',
                            style: TextStyle(fontSize: 14),
                          ),
                          subtitle: const Text(
                            'Use past scores, prediction signals, and trend changes',
                            style: TextStyle(fontSize: 12),
                          ),
                          onTap: () => _openDrawerPage(
                            const StudyResourcesScreen(
                              initialSectionId: AssessmentRecommendationService
                                  .previousPerformanceSectionId,
                            ),
                          ),
                        ),
                        ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: const Icon(Icons.chevron_right_rounded),
                          title: const Text(
                            'Improve Weak Areas',
                            style: TextStyle(fontSize: 14),
                          ),
                          subtitle: const Text(
                            'Focus on topics that need reinforcement',
                            style: TextStyle(fontSize: 12),
                          ),
                          onTap: () => _openDrawerPage(
                            const StudyResourcesScreen(
                              initialSectionId: AssessmentRecommendationService
                                  .weakAreasSectionId,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            const Divider(height: 1),
            const ListTile(
              title: Text(
                'History',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('History'),
              onTap: () => _navigateAuthorized('/history'),
            ),
            const Divider(height: 1),
            const ListTile(
              title: Text(
                'Analytics',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (uid == null)
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Notifications'),
                onTap: () => _navigateAuthorized('/notifications'),
              )
            else
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _firestore.userNotificationsStream(uid),
                builder: (context, snapshot) {
                  final unreadCount =
                      (snapshot.data?.docs ??
                              const <
                                QueryDocumentSnapshot<Map<String, dynamic>>
                              >[])
                          .where((doc) => doc.data()['isRead'] != true)
                          .length;
                  return ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('Notifications'),
                    trailing: unreadCount == 0
                        ? null
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppUiColors.primaryBlue,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                    onTap: () => _navigateAuthorized('/notifications'),
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.analytics_outlined),
              title: const Text('Performance'),
              onTap: () => _navigateAuthorized('/performance'),
            ),
            ListTile(
              leading: const Icon(Icons.summarize_outlined),
              title: const Text('Report'),
              onTap: () => _navigateAuthorized('/report'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.person_outline_rounded),
              title: const Text('Profile'),
              onTap: () => _navigateAuthorized('/profile'),
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Logout'),
              onTap: () async {
                await _auth.signOut();
                if (!mounted) return;
                Navigator.of(this.context).pushReplacementNamed('/signin');
              },
            ),
          ],
        ),
      ),
      child: uid == null
          ? const Center(child: Text('Not logged in'))
          : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _firestore.userDoc(uid).snapshots(),
              builder: (context, userSnapshot) {
                if (userSnapshot.connectionState == ConnectionState.waiting &&
                    !userSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final userData = userSnapshot.data?.data();
                final currentSelection = _firestore
                    .resolveCurrentSelectionFromUserData(userData);

                return RefreshIndicator(
                  onRefresh: _refreshDashboard,
                  child: ListView(
                    children: [
                      DashboardAnalyticsSection(
                        uid: uid,
                        firestore: _firestore,
                        currentSelection: currentSelection,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  String _fullNameFromData(Map<String, dynamic> data) {
    final first = data['firstName']?.toString() ?? '';
    final last = data['lastName']?.toString() ?? '';
    final fullName = '$first $last'.trim();
    return fullName.isEmpty ? 'User' : fullName;
  }
}
