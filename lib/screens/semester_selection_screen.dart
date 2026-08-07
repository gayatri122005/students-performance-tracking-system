import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/semester_prediction_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../services/semester_prediction_service.dart';
import '../theme/app_ui.dart';
import 'prediction_history_screen.dart';
import 'semester_prediction_step1_screen.dart';
import 'semester_prediction_step2_screen.dart';

class SemesterSelectionScreen extends StatefulWidget {
  final AppUser? userProfile;

  const SemesterSelectionScreen({super.key, this.userProfile});

  @override
  State<SemesterSelectionScreen> createState() =>
      _SemesterSelectionScreenState();
}

class _SemesterSelectionScreenState extends State<SemesterSelectionScreen> {
  AppUser? user;
  bool isLoading = true;
  bool _loadingProgress = false;
  String? error;

  String? _selectedCourse;
  String? _selectedClass;
  int? _selectedSemester;

  final Set<String> _completedSemesters = <String>{};
  final Map<int, SemesterPrediction> _pendingBySemester =
      <int, SemesterPrediction>{};
  final Map<int, Set<String>> _selectedSubjectsBySemester =
      <int, Set<String>>{};
  final Map<int, List<SubjectChoice>> _subjectOptionsBySemester =
      <int, List<SubjectChoice>>{};

  String _semesterDocId(String classLevel, int semester) {
    return FirestoreService().semesterDocumentId(
      classLevel: classLevel,
      semester: semester,
    );
  }

  SemesterPredictionAccessState _accessStateForSemester(int semester) {
    final classLevel = _selectedClass;
    final completed =
        classLevel != null &&
        _completedSemesters.contains(_semesterDocId(classLevel, semester));
    final classTestCompleted =
        completed || _pendingBySemester.containsKey(semester);
    return SemesterPredictionService.resolveAccessState(
      classTestCompleted: classTestCompleted,
      finalMarksCompleted: completed,
    );
  }

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        error = null;
      });
    }
    await _loadUser();
    if (!mounted || error != null) return;
    try {
      await FirestoreService().ensureAcademicReferenceDataSeeded();
    } catch (e) {
      debugPrint('Reference data seeding failed: $e');
      // Reference data can fall back to cached or bundled values.
    }
    if (!mounted) return;
    await _loadProgressAndRestoreState();
  }

  Future<void> _loadUser() async {
    try {
      if (widget.userProfile != null) {
        user = widget.userProfile;
        _selectedCourse ??= user?.course;
        _selectedClass ??= user?.classLevel;
        isLoading = false;
        if (mounted) {
          setState(() {});
        }
        return;
      }

      final uid = AuthService().currentUser?.uid;
      if (uid == null) {
        if (!mounted) return;
        setState(() {
          error = 'Not authenticated. Please sign in again.';
          isLoading = false;
        });
        return;
      }

      final userDoc = await FirestoreService()
          .getUserDocOptimized(uid)
          .timeout(const Duration(seconds: 8));
      if (!userDoc.exists) {
        if (!mounted) return;
        setState(() {
          error = 'User profile not found';
          isLoading = false;
        });
        return;
      }

      user = AppUser.fromMap(userDoc.data()!);
      final currentSelection = FirestoreService()
          .resolveCurrentSelectionFromUserData(userDoc.data());
      _selectedCourse ??=
          currentSelection['course']?.toString() ?? user?.course;
      _selectedClass ??=
          currentSelection['selectedClass']?.toString() ?? user?.classLevel;
      isLoading = false;
      if (mounted) {
        setState(() {});
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        error = 'Loading your profile timed out. Please retry.';
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Load classes failed: $e');
      if (!mounted) return;
      setState(() {
        error = 'Could not load your academic profile. Please retry.';
        isLoading = false;
      });
    }
  }

  Future<void> _loadProgressAndRestoreState() async {
    final uid = AuthService().currentUser?.uid;
    if (uid == null || !mounted) return;

    setState(() => _loadingProgress = true);
    try {
      final progress = await FirestoreService()
          .fetchAcademicProgressBySemester(uid)
          .timeout(const Duration(seconds: 8));

      _completedSemesters.clear();
      _pendingBySemester.clear();

      progress.forEach((docId, data) {
        final semester = _toInt(data['selected_semester']);
        if (semester == null) return;
        final prediction = SemesterPrediction.fromAcademicProgress(
          data,
          semesterDocId: docId,
        );
        if (data['step2_completed'] == true) {
          _completedSemesters.add(docId);
        } else if (data['step1_completed'] == true) {
          _pendingBySemester[semester] = prediction;
        }
      });

      final userDoc = await FirestoreService()
          .getUserDocOptimized(uid)
          .timeout(const Duration(seconds: 8));
      final data = userDoc.data() ?? {};
      final currentSelection = FirestoreService()
          .resolveCurrentSelectionFromUserData(data);
      final state = Map<String, dynamic>.from(
        data['semesterSelectionState'] as Map? ?? const <String, dynamic>{},
      );
      final restoredCourse = state['selectedCourse'] as String?;
      final restoredClass = state['selectedClass'] as String?;
      final restoredSemester = _toInt(state['selectedSemester']);
      final currentCourse = currentSelection['course']?.toString();
      final currentClass = currentSelection['selectedClass']?.toString();
      final currentSemester = _toInt(currentSelection['selectedSemester']);
      final restoredSubjectsRaw =
          (state['selectedSubjectsBySemester'] as Map<String, dynamic>?) ?? {};
      final validSemesters = SemesterPredictionService.getAvailableSemesters(
        currentClass ?? restoredClass ?? _selectedClass,
      ).toSet();

      _selectedCourse = currentCourse ?? restoredCourse ?? user?.course;
      _selectedClass = currentClass ?? restoredClass ?? user?.classLevel;
      final effectiveSemester = currentSemester ?? restoredSemester;
      if (effectiveSemester != null &&
          SemesterPredictionService.getAvailableSemesters(
            _selectedClass,
          ).contains(effectiveSemester)) {
        _selectedSemester = effectiveSemester;
      } else {
        _selectedSemester = null;
      }

      _selectedSubjectsBySemester.clear();
      restoredSubjectsRaw.forEach((semKey, value) {
        final sem = int.tryParse(semKey);
        if (sem == null || !validSemesters.contains(sem)) return;
        if (value is List) {
          _selectedSubjectsBySemester[sem] = value.map((e) => '$e').toSet();
        }
      });

      if (!mounted) return;
      setState(() {});
      if (_selectedCourse != null &&
          _selectedClass != null &&
          _selectedSemester != null) {
        await _loadSubjectOptionsForSemester(_selectedSemester!);
      }
    } catch (e) {
      debugPrint('History restore failed: $e');
      // Keep default runtime state if history restore fails.
    } finally {
      if (mounted) {
        setState(() => _loadingProgress = false);
      }
    }
  }

  Future<void> _persistSelectionState() async {
    final uid = AuthService().currentUser?.uid;
    if (uid == null) return;

    final selectedSubjectsBySemester = <String, List<String>>{};
    _selectedSubjectsBySemester.forEach((semester, subjects) {
      selectedSubjectsBySemester['$semester'] = subjects.toList();
    });

    try {
      await FirestoreService().upsertUserDoc(uid, {
        'semesterSelectionState': {
          'selectedCourse': _selectedCourse,
          'selectedClass': _selectedClass,
          'selectedSemester': _selectedSemester,
          'selectedSubjectsBySemester': selectedSubjectsBySemester,
          'updatedAt': DateTime.now().toIso8601String(),
        },
      });
    } catch (e) {
      debugPrint('Selection sync failed: $e');
      // Keep local in-memory state even when remote sync is unavailable.
    }
  }

  Future<void> _showRuleDialog(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _onSemesterSelected(int semester) async {
    final selectionError = SemesterPredictionService.validateSemesterSelection(
      classLevel: _selectedClass,
      semester: semester,
      completedSemesterIds: _completedSemesters,
    );
    if (selectionError != null) {
      await _showRuleDialog('Selection Restricted', selectionError);
      return;
    }

    final defaults =
        SemesterPredictionService.getDefaultSelectedSubjectsForSemester(
          semester,
          course: _selectedCourse,
        );

    setState(() {
      _selectedSemester = semester;
      _selectedSubjectsBySemester.putIfAbsent(semester, () => defaults.toSet());
      _selectedSubjectsBySemester[semester]!.addAll(defaults);
    });
    final uid = AuthService().currentUser?.uid;
    if (uid != null && _selectedClass != null) {
      try {
        await FirestoreService().updateCurrentSelection(
          uid: uid,
          course: _selectedCourse,
          classLevel: _selectedClass!,
          semester: semester,
          subjects: _selectedSubjectsBySemester[semester]!.toList(),
        );
      } catch (_) {
        // Keep the current local selection even if remote sync is offline.
      }
    }
    await _loadSubjectOptionsForSemester(semester);
    await _persistSelectionState();

    if (!mounted) return;
    final accessState = _accessStateForSemester(semester);
    if (accessState.isSemesterLocked) {
      await _showRuleDialog(
        'Prediction Already Completed',
        'You have already completed predictions for this semester',
      );
      return;
    }
    if (accessState.hasPendingFinalMarks) {
      await _showRuleDialog(
        'Class Test Already Saved',
        'Class Test Prediction is already completed for this semester. Continue with Final Marks Prediction.',
      );
    }
  }

  Future<void> _loadSubjectOptionsForSemester(int semester) async {
    final course = _selectedCourse;
    final classLevel = _selectedClass;
    if (course == null || classLevel == null) return;

    try {
      final options = await FirestoreService().fetchSubjectChoices(
        course: course,
        classLevel: classLevel,
        semester: semester,
      );
      if (!mounted) return;
      setState(() {
        _subjectOptionsBySemester[semester] = options;
      });
    } catch (e) {
      debugPrint('Load classes failed: $e');
      if (!mounted) return;
      setState(() {
        _subjectOptionsBySemester[semester] =
            SemesterPredictionService.getSubjectOptionsForSemester(
              semester,
              course: course,
            );
      });
    }
  }

  void _toggleElectiveSubject(int semester, String subject, bool checked) {
    final set = _selectedSubjectsBySemester.putIfAbsent(
      semester,
      () => SemesterPredictionService.getDefaultSelectedSubjectsForSemester(
        semester,
        course: _selectedCourse,
      ).toSet(),
    );
    setState(() {
      if (checked) {
        set.add(subject);
      } else {
        set.remove(subject);
      }
    });
    final uid = AuthService().currentUser?.uid;
    final classLevel = _selectedClass;
    if (uid != null && classLevel != null) {
      unawaited(
        _syncCurrentSelection(
          uid: uid,
          classLevel: classLevel,
          semester: semester,
          subjects: set.toList(),
        ),
      );
    }
    unawaited(_persistSelectionState());
  }

  Future<void> _syncCurrentSelection({
    required String uid,
    required String classLevel,
    required int semester,
    required List<String> subjects,
  }) async {
    try {
      await FirestoreService().updateCurrentSelection(
        uid: uid,
        course: _selectedCourse,
        classLevel: classLevel,
        semester: semester,
        subjects: subjects,
      );
    } catch (e) {
      debugPrint('Save selection failed: $e');
      // Selection sync is best-effort; offline users should keep working locally.
    }
  }

  Future<Set<String>?> _validateSelectionAndPrepareSubjects() async {
    final course = _selectedCourse;
    final classLevel = _selectedClass;
    final semester = _selectedSemester;
    if (course == null || classLevel == null || semester == null) {
      await _showRuleDialog(
        'Incomplete Selection',
        'Please complete your course, class, and semester selection first.',
      );
      return null;
    }

    final selectedSubjects =
        _selectedSubjectsBySemester[semester] ??
        SemesterPredictionService.getDefaultSelectedSubjectsForSemester(
          semester,
          course: course,
        ).toSet();
    final electives = SemesterPredictionService.getElectiveSubjectsForSemester(
      semester,
      course: course,
    );
    if (electives.isNotEmpty &&
        !electives.any((s) => selectedSubjects.contains(s))) {
      await _showRuleDialog(
        'Elective Required',
        'Please select at least one elective subject for Semester $semester.',
      );
      return null;
    }
    return selectedSubjects;
  }

  Future<bool> _ensureAcademicMetadata(
    String course,
    String classLevel,
    int semester,
    Set<String> selectedSubjects,
  ) async {
    final uid = AuthService().currentUser?.uid;
    if (uid != null) {
      try {
        await FirestoreService().ensureAcademicProgressSelection(
          uid: uid,
          course: course,
          classLevel: classLevel,
          semester: semester,
          subjects: selectedSubjects.toList(),
        );
      } catch (e) {
        debugPrint('Load classes failed: $e');
        if (!mounted) return true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not sync class/semester metadata. Continuing with prediction.',
            ),
          ),
        );
      }
    }
    return true;
  }

  Future<void> _openStep2Pending(SemesterPrediction pendingPrediction) async {
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Continue Final Prediction'),
        content: const Text(
          'Class Test prediction is already locked for this semester. Continue with Final Semester Marks Prediction.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SemesterPredictionStep2ActualScreen(
            prediction: pendingPrediction,
          ),
        ),
      );
      await _loadProgressAndRestoreState();
    }
  }

  Future<void> _onPredict() async {
    final course = _selectedCourse;
    final classLevel = _selectedClass;
    final semester = _selectedSemester;
    if (course == null || classLevel == null || semester == null) {
      await _showRuleDialog(
        'Incomplete Selection',
        'Please complete your course, class, and semester selection first.',
      );
      return;
    }

    final accessState = _accessStateForSemester(semester);
    if (!accessState.canSubmitClassTest) {
      await _showRuleDialog(
        'Prediction Restricted',
        accessState.isSemesterLocked
            ? 'You have already completed predictions for this semester'
            : 'Class Test Prediction is already completed for this semester.',
      );
      return;
    }

    final selectedSubjects = await _validateSelectionAndPrepareSubjects();
    if (selectedSubjects == null) return;
    if (!mounted) return;

    final canProceed = await NetworkGuardService.requireInternet(
      context,
      message:
          'Internet connection is required to start class test prediction.',
      dedupeKey: 'class_test_prediction_start',
    );
    if (!mounted) return;
    if (!canProceed) {
      return;
    }

    final semesterDocId = _semesterDocId(classLevel, semester);
    if (_completedSemesters.contains(semesterDocId)) {
      await _showRuleDialog(
        'Prediction Already Completed',
        'You have already completed predictions for this semester',
      );
      return;
    }

    final metadataOk = await _ensureAcademicMetadata(
      course,
      classLevel,
      semester,
      selectedSubjects,
    );
    if (!metadataOk) return;

    if (mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SemesterPredictionStep1Screen(
            course: course,
            classLevel: classLevel,
            semester: semester,
            selectedSubjects: selectedSubjects.toList(),
          ),
        ),
      );
      await _loadProgressAndRestoreState();
    }
  }

  Future<void> _onDirectFinalPredict() async {
    final course = _selectedCourse;
    final classLevel = _selectedClass;
    final semester = _selectedSemester;
    if (course == null || classLevel == null || semester == null) {
      await _showRuleDialog(
        'Incomplete Selection',
        'Please complete your course, class, and semester selection first.',
      );
      return;
    }

    final accessState = _accessStateForSemester(semester);
    if (!accessState.canSubmitFinalMarks) {
      await _showRuleDialog(
        'Prediction Already Completed',
        'You have already completed predictions for this semester',
      );
      return;
    }

    final selectedSubjects = await _validateSelectionAndPrepareSubjects();
    if (selectedSubjects == null) return;
    if (!mounted) return;

    final canProceed = await NetworkGuardService.requireInternet(
      context,
      message:
          'Internet connection is required to start final marks prediction.',
      dedupeKey: 'final_prediction_start',
    );
    if (!mounted) return;
    if (!canProceed) {
      return;
    }

    final semesterDocId = _semesterDocId(classLevel, semester);
    if (_completedSemesters.contains(semesterDocId)) {
      await _showRuleDialog(
        'Prediction Already Completed',
        'You have already completed predictions for this semester',
      );
      return;
    }

    final pendingPrediction = _pendingBySemester[semester];
    if (pendingPrediction != null) {
      await _openStep2Pending(pendingPrediction);
      return;
    }

    final metadataOk = await _ensureAcademicMetadata(
      course,
      classLevel,
      semester,
      selectedSubjects,
    );
    if (!metadataOk) return;

    final uid = AuthService().currentUser?.uid;
    if (uid == null) {
      await _showRuleDialog('Not Authenticated', 'Please sign in again.');
      return;
    }

    try {
      await FirestoreService().ensureAcademicProgressSelection(
        uid: uid,
        course: course,
        classLevel: classLevel,
        semester: semester,
        subjects: selectedSubjects.toList(),
      );
      final pending =
          SemesterPredictionService.createDirectFinalPendingPrediction(
            uid: uid,
            course: course,
            classLevel: classLevel,
            semester: semester,
            selectedSubjects: selectedSubjects.toList(),
          );
      _pendingBySemester[semester] = pending;
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              SemesterPredictionStep2ActualScreen(prediction: pending),
        ),
      );
      await _loadProgressAndRestoreState();
    } on FirebaseException catch (e) {
      debugPrint('Firebase error in semester selection: $e');
      await _showRuleDialog(
        'Save Failed',
        'Could not initialize direct final prediction. Please retry.',
      );
    } catch (_) {
      await _showRuleDialog(
        'Save Failed',
        'Could not initialize direct final prediction. Please retry.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const AppScreenShell(
        title: 'Semester Prediction',
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (error != null) {
      return AppScreenShell(
        title: 'Semester Prediction',
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 44, color: Colors.red),
              const SizedBox(height: 10),
              Text(error!),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: _loadInitial,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final classLevel = _selectedClass;
    final semesters = SemesterPredictionService.getAvailableSemesters(
      classLevel,
    );
    final accessState = _selectedSemester == null
        ? null
        : _accessStateForSemester(_selectedSemester!);

    return AppScreenShell(
      title: 'Semester Prediction',
      subtitle: 'Use the active class from the dashboard sidebar',
      child: ListView(
        children: [
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Academic Context',
                  style: TextStyle(
                    color: AppUiColors.title,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text('Course: ${AcademicCatalog.courseLabel(_selectedCourse)}'),
                const SizedBox(height: 6),
                Text(
                  'Current Class Level: ${_selectedClass ?? '-'} (${AcademicCatalog.classLevelLabel(_selectedClass)})',
                ),
                const SizedBox(height: 6),
                const Text(
                  'Change the active class from the dashboard sidebar. This screen only uses the current class scope.',
                  style: TextStyle(color: AppUiColors.body),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Available Semesters',
                  style: TextStyle(
                    color: AppUiColors.title,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (classLevel == null)
                  const Text(
                    'Select your class from the dashboard sidebar to view semesters.',
                    style: TextStyle(color: AppUiColors.body),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: semesters.map((sem) {
                      final selected = _selectedSemester == sem;
                      final completed = _completedSemesters.contains(
                        _semesterDocId(classLevel, sem),
                      );
                      final pending = _pendingBySemester.containsKey(sem);
                      return FilterChip(
                        selected: selected,
                        label: Text(
                          'Sem $sem${completed
                              ? ' (Done)'
                              : pending
                              ? ' (Step2 Pending)'
                              : ''}',
                        ),
                        onSelected: (_) => _onSemesterSelected(sem),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_selectedSemester != null) _buildSubjectsCard(_selectedSemester!),
          if (_selectedSemester != null) const SizedBox(height: 12),
          if (_selectedSemester != null)
            ElevatedButton(
              onPressed:
                  _loadingProgress ||
                      accessState == null ||
                      !accessState.canSubmitClassTest
                  ? null
                  : _onPredict,
              child: const Text('Class Test Prediction'),
            ),
          if (_selectedSemester != null) const SizedBox(height: 8),
          if (_selectedSemester != null)
            OutlinedButton(
              onPressed:
                  _loadingProgress ||
                      accessState == null ||
                      !accessState.canSubmitFinalMarks
                  ? null
                  : _onDirectFinalPredict,
              child: const Text('Final Marks Prediction'),
            ),
          if (_selectedSemester != null && accessState?.warningMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      accessState!.warningMessage!,
                      style: const TextStyle(
                        color: AppUiColors.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (accessState.isSemesterLocked) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'View Prediction History to review the saved semester record instead of creating another one.',
                        style: TextStyle(color: AppUiColors.body),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PredictionHistoryScreen(),
                            ),
                          );
                        },
                        child: const Text('View Existing Predictions'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_loadingProgress) ...[
            const SizedBox(height: 10),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }

  Widget _buildSubjectsCard(int semester) {
    final options =
        _subjectOptionsBySemester[semester] ??
        SemesterPredictionService.getSubjectOptionsForSemester(
          semester,
          course: _selectedCourse,
        );
    final selected = _selectedSubjectsBySemester.putIfAbsent(
      semester,
      () => SemesterPredictionService.getDefaultSelectedSubjectsForSemester(
        semester,
        course: _selectedCourse,
      ).toSet(),
    );

    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Subjects for Semester $semester',
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Non-elective subjects are auto-selected. Choose elective subjects as needed.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 10),
          ...options.map((option) {
            final isSelected = selected.contains(option.name);
            final isLocked = !option.isElective;
            return CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: isSelected,
              onChanged: isLocked
                  ? null
                  : (v) => _toggleElectiveSubject(
                      semester,
                      option.name,
                      v == true,
                    ),
              title: Text(option.name),
              subtitle: option.isElective
                  ? const Text('Elective')
                  : const Text('Core (auto-selected)'),
            );
          }),
        ],
      ),
    );
  }

  int? _toInt(dynamic value) {
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '');
  }
}
