import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/assessment_launch_config.dart';
import '../models/assessment_defaults.dart';
import '../models/academic_catalog.dart';
import '../models/app_notification_model.dart';
import '../models/question_model.dart';
import 'academic_metrics_service.dart';
import 'performance_analytics_service.dart';
import '../utils/question_bank.dart';
import 'semester_prediction_service.dart';
import 'smart_notification_service.dart';

class FirestoreService {
  FirestoreService._internal();
  static final FirestoreService _instance = FirestoreService._internal();
  factory FirestoreService() => _instance;

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> usersRef() =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> assessmentsRef() =>
      _db.collection('assessments');
  CollectionReference<Map<String, dynamic>> assessmentResultsRef() =>
      _db.collection('assessment_results');
  CollectionReference<Map<String, dynamic>> resultsRef() =>
      _db.collection('results');
  CollectionReference<Map<String, dynamic>> predictionsRef() =>
      _db.collection('predictions');
  CollectionReference<Map<String, dynamic>> careerInsightsRef() =>
      _db.collection('career_insights');
  CollectionReference<Map<String, dynamic>> userPerformanceRef() =>
      _db.collection('user_performance');
  CollectionReference<Map<String, dynamic>> userAssessmentsMirrorRef() =>
      _db.collection('user_assessments');
  CollectionReference<Map<String, dynamic>> userAttemptsRef() =>
      _db.collection('user_attempts');
  CollectionReference<Map<String, dynamic>> recommendedAssessmentsRef() =>
      _db.collection('recommended_assessments');
  CollectionReference<Map<String, dynamic>> coursesRef() =>
      _db.collection('courses');
  CollectionReference<Map<String, dynamic>> classLevelsRef() =>
      _db.collection('class_levels');
  CollectionReference<Map<String, dynamic>> subjectsRef() =>
      _db.collection('subjects');
  CollectionReference<Map<String, dynamic>> eventsRef() =>
      _db.collection('events');
  CollectionReference<Map<String, dynamic>> assessmentQuestionsRef() =>
      _db.collection('assessment_questions');
  CollectionReference<Map<String, dynamic>> legacyQuestionsRef() =>
      _db.collection('questions');
  CollectionReference<Map<String, dynamic>> performanceMetricsRef() =>
      _db.collection('performance_metrics');

  Map<String, dynamic> _ownerFields(
    String uid, {
    bool includeStudentId = false,
  }) => {'uid': uid, 'userId': uid, if (includeStudentId) 'studentId': uid};

  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      usersRef().doc(uid);

  CollectionReference<Map<String, dynamic>> userResultsRef(String uid) =>
      userDoc(uid).collection('results');
  CollectionReference<Map<String, dynamic>> userPredictionsRef(String uid) =>
      userDoc(uid).collection('predictions');
  CollectionReference<Map<String, dynamic>> userCareerInsightsRef(String uid) =>
      userDoc(uid).collection('career_insights');
  CollectionReference<Map<String, dynamic>> userPerformanceProfileRef(
    String uid,
  ) => userDoc(uid).collection('user_performance');
  CollectionReference<Map<String, dynamic>> userAssessmentAttemptsRef(
    String uid,
  ) => userDoc(uid).collection('user_assessments');
  CollectionReference<Map<String, dynamic>> userAttemptsHistoryRef(
    String uid,
  ) => userDoc(uid).collection('user_attempts');
  CollectionReference<Map<String, dynamic>> userRecommendedAssessmentsRef(
    String uid,
  ) => userDoc(uid).collection('recommended_assessments');
  CollectionReference<Map<String, dynamic>> academicProgressRef(String uid) =>
      userDoc(uid).collection('academic_progress');
  CollectionReference<Map<String, dynamic>> predictionHistoryRef(String uid) =>
      userDoc(uid).collection('prediction_history');
  CollectionReference<Map<String, dynamic>> userNotificationsRef(String uid) =>
      userDoc(uid).collection('notifications');
  CollectionReference<Map<String, dynamic>> userPerformanceMetricsRef(
    String uid,
  ) => userDoc(uid).collection('performance_metrics');
  CollectionReference<Map<String, dynamic>> assessmentHistoryRef(String uid) =>
      userDoc(uid).collection('assessment_history');

  DocumentReference<Map<String, dynamic>> academicProgressDoc(
    String uid,
    String semesterDocId,
  ) => academicProgressRef(uid).doc(semesterDocId);

  DocumentReference<Map<String, dynamic>> classBenchmarkDoc(
    String classLevel,
  ) => performanceMetricsRef().doc('benchmark_$classLevel');

  String semesterDocumentId({
    required String classLevel,
    required int semester,
  }) => '${classLevel}_Sem$semester';

  String careerInsightDocumentId({String? classLevel}) =>
      AcademicCatalog.normalizeClassLevel(classLevel) ?? 'GENERAL';

  Future<void> ensureAcademicReferenceDataSeeded() async {
    final batch = _db.batch();
    final now = DateTime.now().toIso8601String();

    for (var index = 0; index < AcademicCatalog.courses.length; index++) {
      final course = AcademicCatalog.courses[index];
      batch.set(coursesRef().doc(course.code), {
        'code': course.code,
        'name': course.label,
        'sortOrder': index + 1,
        'isActive': true,
        'seedSource': 'client_catalog_seed',
        'updatedAt': now,
      }, SetOptions(merge: true));
    }

    for (var index = 0; index < AcademicCatalog.classLevels.length; index++) {
      final level = AcademicCatalog.classLevels[index];
      batch.set(classLevelsRef().doc(level.code), {
        'code': level.code,
        'name': level.label,
        'semesters': level.semesters,
        'sortOrder': index + 1,
        'isActive': true,
        'seedSource': 'client_catalog_seed',
        'updatedAt': now,
      }, SetOptions(merge: true));
    }

    for (final subject in AcademicCatalog.buildSubjectSeedDocuments()) {
      final docId = subject['id'] as String;
      batch.set(subjectsRef().doc(docId), {
        ...subject,
        'seedSource': 'client_catalog_seed',
        'updatedAt': now,
      }, SetOptions(merge: true));
    }

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        rethrow;
      }
    }
  }

  Future<void> ensureAssessmentQuestionBankSeeded() async {
    final batch = _db.batch();
    final now = DateTime.now().toIso8601String();

    for (final question in questionBank) {
      batch.set(assessmentQuestionsRef().doc(question.id), {
        ...question.toMap(),
        'questionId': question.id,
        'question': question.text,
        'course': question.course ?? 'GENERAL',
        'classLevel': question.classLevel ?? 'ALL',
        'subject': question.subject ?? question.category,
        'topic': question.topic ?? question.category,
        'performanceLevel':
            question.performanceLevel ??
            _defaultQuestionPerformanceLevel(question),
        'isWeakAreaFocused':
            question.isWeakAreaFocused || _defaultWeakAreaFocus(question),
        'isActive': question.isActive,
        'seedSource': 'client_question_bank_seed',
        'updatedAt': now,
      }, SetOptions(merge: true));
    }

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        rethrow;
      }
    }
  }

  Future<List<SubjectChoice>> fetchSubjectChoices({
    required String course,
    required String classLevel,
    required int semester,
  }) async {
    final normalizedCourse = AcademicCatalog.normalizeCourseOrDefault(course);
    final normalizedClassLevel =
        AcademicCatalog.normalizeClassLevel(classLevel) ?? classLevel;

    try {
      final snapshot = await subjectsRef()
          .where('course', isEqualTo: normalizedCourse)
          .where('classLevel', isEqualTo: normalizedClassLevel)
          .where('semester', isEqualTo: semester)
          .get(const GetOptions(source: Source.serverAndCache));

      if (snapshot.docs.isNotEmpty) {
        final docs =
            snapshot.docs.map((doc) => {...doc.data(), 'id': doc.id}).toList()
              ..sort((a, b) {
                final orderA = (a['sortOrder'] as num?)?.toInt() ?? 0;
                final orderB = (b['sortOrder'] as num?)?.toInt() ?? 0;
                if (orderA != orderB) {
                  return orderA.compareTo(orderB);
                }
                return (a['name']?.toString() ?? '').compareTo(
                  b['name']?.toString() ?? '',
                );
              });

        return docs
            .map(
              (doc) => SubjectChoice(
                name: doc['name']?.toString() ?? '',
                isElective: doc['isElective'] == true,
              ),
            )
            .where((subject) => subject.name.trim().isNotEmpty)
            .toList();
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' && e.code != 'unavailable') {
        rethrow;
      }
    }

    return AcademicCatalog.getSubjectOptions(
      course: normalizedCourse,
      semester: semester,
    );
  }

  Future<void> createUserDoc(String uid, Map<String, dynamic> data) {
    return userDoc(uid).set(data);
  }

  Future<void> upsertUserDoc(String uid, Map<String, dynamic> data) {
    return userDoc(uid).set(data, SetOptions(merge: true));
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> getUserDoc(String uid) {
    return getUserDocOptimized(uid);
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> getUserDocOptimized(
    String uid, {
    bool forceServer = false,
  }) async {
    final ref = userDoc(uid);

    if (!forceServer) {
      try {
        final cached = await ref.get(const GetOptions(source: Source.cache));
        if (cached.exists) {
          return cached;
        }
      } on FirebaseException {
        // Fall back to serverAndCache below.
      }
    }

    return ref.get(const GetOptions(source: Source.serverAndCache));
  }

  Future<void> updateEditableProfile({
    required String uid,
    required String firstName,
    required String? middleName,
    required String lastName,
    required String mobile,
    required String currentEmail,
    String? pendingEmail,
  }) {
    final now = DateTime.now().toIso8601String();
    return userDoc(uid).set({
      'firstName': firstName.trim(),
      'middleName': _cleanOptionalText(middleName),
      'lastName': lastName.trim(),
      'mobile': mobile.trim(),
      'email': _normalizeEmail(currentEmail),
      'pendingEmailChange': _normalizeEmail(pendingEmail) == null
          ? FieldValue.delete()
          : {
              'email': _normalizeEmail(pendingEmail),
              'requestedAt': now,
              'status': 'verification_sent',
            },
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  Future<void> synchronizeUserEmailWithAuth({
    required String uid,
    required String? authEmail,
    Map<String, dynamic>? userData,
  }) async {
    final normalizedAuthEmail = _normalizeEmail(authEmail);
    if (normalizedAuthEmail == null) {
      return;
    }

    final data = userData ?? (await getUserDocOptimized(uid)).data();
    final normalizedStoredEmail = _normalizeEmail(data?['email']?.toString());
    final pendingEmailChange = pendingEmailChangeFromUserData(data);
    final normalizedPendingEmail = _normalizeEmail(
      pendingEmailChange?['email']?.toString(),
    );
    final shouldSync =
        normalizedStoredEmail != normalizedAuthEmail ||
        normalizedPendingEmail == normalizedAuthEmail;

    if (!shouldSync) {
      return;
    }

    await userDoc(uid).set({
      'email': normalizedAuthEmail,
      'pendingEmailChange': FieldValue.delete(),
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Map<String, dynamic>? pendingEmailChangeFromUserData(
    Map<String, dynamic>? data,
  ) {
    final raw = data?['pendingEmailChange'];
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  Map<String, dynamic> resolveCurrentSelectionFromUserData(
    Map<String, dynamic>? data,
  ) {
    final userData = data ?? const <String, dynamic>{};
    final selection = Map<String, dynamic>.from(
      userData['currentSelection'] as Map? ?? const <String, dynamic>{},
    );
    final academicContext = Map<String, dynamic>.from(
      userData['academicContext'] as Map? ?? const <String, dynamic>{},
    );

    final course = AcademicCatalog.normalizeCourseOrDefault(
      selection['course']?.toString() ??
          userData['course']?.toString() ??
          academicContext['course']?.toString(),
    );
    final classLevel = AcademicCatalog.normalizeClassLevel(
      selection['selectedClass']?.toString() ??
          userData['classLevel']?.toString() ??
          academicContext['classLevel']?.toString(),
    );
    final selectedSemester = _toInt(selection['selectedSemester']);
    final hasValidSemester =
        classLevel != null &&
        selectedSemester != null &&
        AcademicCatalog.isSemesterValidForClass(classLevel, selectedSemester);
    final subjects = _normalizeSubjectsList(selection['subjects']);

    return {
      'course': course,
      'selectedClass': classLevel,
      'selectedSemester': hasValidSemester ? selectedSemester : null,
      'subjects': hasValidSemester ? subjects : const <String>[],
      'semesterId': hasValidSemester
          ? selection['semesterId']?.toString() ??
                semesterDocumentId(
                  classLevel: classLevel,
                  semester: selectedSemester,
                )
          : null,
    };
  }

  String? validateClassSelectionChange({
    required String classLevel,
    required Set<String> completedSemesterIds,
  }) {
    final normalizedClassLevel =
        AcademicCatalog.normalizeClassLevel(classLevel) ?? classLevel;
    if (normalizedClassLevel == 'SY' &&
        !_hasCompletedRequiredSemesters(completedSemesterIds, [1, 2])) {
      return 'Complete FY predictions for Semester 1 and 2 before selecting SY.';
    }
    if (normalizedClassLevel == 'TY' &&
        !_hasCompletedRequiredSemesters(completedSemesterIds, [1, 2, 3, 4])) {
      return 'Complete FY and SY predictions before selecting TY.';
    }
    return null;
  }

  Future<void> updateActiveClassSelection({
    required String uid,
    Map<String, dynamic>? userData,
    required String classLevel,
  }) async {
    final currentSelection = resolveCurrentSelectionFromUserData(userData);
    final currentCourse =
        currentSelection['course']?.toString() ??
        AcademicCatalog.normalizeCourseOrDefault(
          userData?['course']?.toString(),
        );

    await updateCurrentSelection(
      uid: uid,
      course: currentCourse,
      classLevel: classLevel,
    );
  }

  Future<void> updateCurrentSelection({
    required String uid,
    String? course,
    required String classLevel,
    int? semester,
    List<String>? subjects,
  }) async {
    final normalizedCourse = AcademicCatalog.normalizeCourseOrDefault(course);
    final normalizedClassLevel =
        AcademicCatalog.normalizeClassLevel(classLevel) ?? classLevel;
    final normalizedSemester =
        semester != null &&
            AcademicCatalog.isSemesterValidForClass(
              normalizedClassLevel,
              semester,
            )
        ? semester
        : null;
    final normalizedSubjects = normalizedSemester == null
        ? const <String>[]
        : _normalizeSubjectsList(subjects);
    final now = DateTime.now().toIso8601String();
    final semesterSelectionState = <String, dynamic>{
      'selectedCourse': normalizedCourse,
      'selectedClass': normalizedClassLevel,
      'selectedSemester': normalizedSemester,
      'selectedSubjectsBySemester': normalizedSemester == null
          ? <String, List<String>>{}
          : <String, List<String>>{'$normalizedSemester': normalizedSubjects},
      'updatedAt': now,
    };

    await userDoc(uid).set({
      ...(<String, dynamic>{'course': normalizedCourse}),
      'classLevel': normalizedClassLevel,
      'academicContext': {
        'course': normalizedCourse,
        'classLevel': normalizedClassLevel,
        'updatedAt': now,
      },
      'currentSelection': {
        'course': normalizedCourse,
        'selectedClass': normalizedClassLevel,
        'selectedSemester': normalizedSemester,
        'subjects': normalizedSubjects,
        'semesterId': normalizedSemester == null
            ? null
            : semesterDocumentId(
                classLevel: normalizedClassLevel,
                semester: normalizedSemester,
              ),
        'updatedAt': now,
      },
      'semesterSelectionState': {...semesterSelectionState},
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  bool _hasCompletedRequiredSemesters(
    Set<String> completedSemesterIds,
    List<int> semesters,
  ) {
    for (final semester in semesters) {
      final semesterId = semesterDocumentId(
        classLevel: AcademicCatalog.classLevelForSemester(semester),
        semester: semester,
      );
      if (!completedSemesterIds.contains(semesterId)) {
        return false;
      }
    }
    return true;
  }

  Query<Map<String, dynamic>> userAssessmentsQuery(String uid) =>
      userResultsRef(uid);

  Query<Map<String, dynamic>> studyResourcesQuery(String uid) =>
      assessmentsRef().where('uid', isEqualTo: uid);

  CollectionReference<Map<String, dynamic>> userAssessmentsRef(String uid) =>
      userResultsRef(uid);

  Future<bool> hasUserAssessment(String uid) async {
    final snap = await userAssessmentsQuery(uid).limit(1).get();
    return snap.docs.isNotEmpty;
  }

  Future<AssessmentQuestionLoadResult> fetchAssessmentQuestions({
    required String uid,
    required String course,
    String? classLevel,
    List<String> selectedSubjects = const <String>[],
    AssessmentLaunchConfig? launchConfig,
  }) async {
    final normalizedCourse = AcademicCatalog.normalizeCourseOrDefault(course);
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      classLevel,
    );
    final restrictToBasic = launchConfig?.isInitialAssessment ?? false;
    final focusAreas = _normalizeStringList(launchConfig?.focusAreas);
    final preferredSubjects = _normalizeStringList(
      launchConfig?.preferredSubjects.isNotEmpty == true
          ? launchConfig?.preferredSubjects
          : selectedSubjects,
    );
    final preferredDifficulties = _normalizeStringList(
      launchConfig?.preferredDifficulties,
    );
    final analysisTags = _normalizeStringList(launchConfig?.analysisTags);
    final desiredCount = math.max(
      AssessmentDefaults.minimumQuestionCount,
      launchConfig?.questionCount ?? AssessmentDefaults.defaultQuestionCount,
    );
    final allCourseCandidates = questionBankForCourse(normalizedCourse);
    final fallbackCandidates = allCourseCandidates
        .where(
          (question) => restrictToBasic
              ? AssessmentDefaults.isBasicDifficulty(question.difficulty)
              : !AssessmentDefaults.isBasicDifficulty(question.difficulty),
        )
        .toList(growable: false);
    final basicQuestionIds = allCourseCandidates
        .where(
          (question) =>
              AssessmentDefaults.isBasicDifficulty(question.difficulty),
        )
        .map((question) => question.id)
        .toSet();
    var recentlySeenQuestionIds = <String>{};
    var attemptedQuestionIds = <String>{};
    var recentAssessmentRecords = <Map<String, dynamic>>[];
    var academicProgressRecords = <Map<String, dynamic>>[];
    var performanceRecords = <Map<String, dynamic>>[];
    var selectionProfile = const _QuestionSelectionProfile(
      weakSubjects: <String>[],
      averageSubjects: <String>[],
      strongSubjects: <String>[],
      weakTopics: <String>[],
      averageTopics: <String>[],
      strongTopics: <String>[],
    );

    try {
      final recentAttemptSnapshot = await userAssessmentAttemptsRef(uid)
          .orderBy('timestamp', descending: true)
          .limit(8)
          .get(const GetOptions(source: Source.serverAndCache));
      recentAssessmentRecords = recentAttemptSnapshot.docs
          .map((doc) => doc.data())
          .toList();

      if (recentAssessmentRecords.length < 8) {
        final recentResultSnapshot = await userAssessmentsQuery(uid)
            .orderBy('timestamp', descending: true)
            .limit(8)
            .get(const GetOptions(source: Source.serverAndCache));
        recentAssessmentRecords = [
          ...recentAssessmentRecords,
          ...recentResultSnapshot.docs.map((doc) => doc.data()),
        ];
      }

      recentlySeenQuestionIds = _extractQuestionIdsFromRecords(
        recentAssessmentRecords,
      );
      attemptedQuestionIds = await _fetchAttemptedQuestionIds(uid);
      academicProgressRecords = (await academicProgressRef(
        uid,
      ).get()).docs.map((doc) => {...doc.data(), 'id': doc.id}).toList();
      performanceRecords = await _fetchUserPerformanceRecords(
        uid: uid,
        normalizedClassLevel: normalizedClassLevel,
        normalizedCourse: normalizedCourse,
      );
      selectionProfile = _buildQuestionSelectionProfile(
        normalizedCourse: normalizedCourse,
        normalizedClassLevel: normalizedClassLevel,
        recentAssessmentRecords: recentAssessmentRecords,
        academicProgressRecords: academicProgressRecords,
        performanceRecords: performanceRecords,
        preferredSubjects: preferredSubjects,
        focusAreas: focusAreas,
      );

      final firestoreQuestions = await _fetchQuestionsFromCollections(
        normalizedCourse: normalizedCourse,
        normalizedClassLevel: normalizedClassLevel,
        desiredCount: desiredCount,
        restrictToBasic: restrictToBasic,
        weakSubjects: selectionProfile.weakSubjects,
        averageSubjects: selectionProfile.averageSubjects,
        strongSubjects: selectionProfile.strongSubjects,
      );

      final avoidQuestionIds = launchConfig?.avoidRecentlySeenQuestions == false
          ? <String>{if (!restrictToBasic) ...basicQuestionIds}
          : <String>{
              ...recentlySeenQuestionIds,
              ...attemptedQuestionIds,
              if (!restrictToBasic) ...basicQuestionIds,
            };

      if (firestoreQuestions.isNotEmpty) {
        final combinedCandidates = _mergeQuestionCandidates(
          firestoreQuestions,
          fallbackCandidates,
        );
        final selected = _selectAssessmentQuestions(
          candidates: combinedCandidates,
          desiredCount: desiredCount,
          focusAreas: focusAreas,
          preferredSubjects: preferredSubjects,
          preferredDifficulties: preferredDifficulties,
          analysisTags: analysisTags,
          avoidQuestionIds: avoidQuestionIds,
          prioritizeWeakAreas: launchConfig?.isWeakAreaFocused ?? false,
          selectionProfile: selectionProfile,
        );
        if (selected.isNotEmpty) {
          final firestoreQuestionIds = firestoreQuestions
              .map((question) => question.id)
              .toSet();
          final usedFallbackQuestions = selected.any(
            (question) => !firestoreQuestionIds.contains(question.id),
          );
          if (!restrictToBasic) {
            try {
              await _storeRecommendedAssessmentPlan(
                uid: uid,
                normalizedCourse: normalizedCourse,
                normalizedClassLevel: normalizedClassLevel,
                launchConfig: launchConfig,
                selectionProfile: selectionProfile,
                questions: selected,
              );
            } catch (e) {
              debugPrint('Recommendation logging failed: $e');
              // Recommendation logging is best-effort support data.
            }
          }
          return AssessmentQuestionLoadResult(
            questions: selected,
            source: usedFallbackQuestions
                ? 'Firestore + local fallback'
                : 'Firestore',
            usedFallback: usedFallbackQuestions,
            message: usedFallbackQuestions
                ? 'Loaded recommended questions from Firestore and filled the remaining slots from the built-in advanced bank.'
                : restrictToBasic
                ? 'Loaded the latest assessment questions from Firestore.'
                : 'Loaded a unique recommended assessment from Firestore.',
          );
        }
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' &&
          e.code != 'unavailable' &&
          e.code != 'deadline-exceeded') {
        rethrow;
      }
    }

    final fallbackQuestions = _selectAssessmentQuestions(
      candidates: fallbackCandidates,
      desiredCount: desiredCount,
      focusAreas: focusAreas,
      preferredSubjects: preferredSubjects,
      preferredDifficulties: preferredDifficulties,
      analysisTags: analysisTags,
      avoidQuestionIds: launchConfig?.avoidRecentlySeenQuestions == false
          ? <String>{if (!restrictToBasic) ...basicQuestionIds}
          : <String>{
              ...recentlySeenQuestionIds,
              ...attemptedQuestionIds,
              if (!restrictToBasic) ...basicQuestionIds,
            },
      prioritizeWeakAreas: launchConfig?.isWeakAreaFocused ?? false,
      selectionProfile: selectionProfile,
    );

    if (!restrictToBasic && fallbackQuestions.isNotEmpty) {
      try {
        await _storeRecommendedAssessmentPlan(
          uid: uid,
          normalizedCourse: normalizedCourse,
          normalizedClassLevel: normalizedClassLevel,
          launchConfig: launchConfig,
          selectionProfile: selectionProfile,
          questions: fallbackQuestions,
        );
      } catch (e) {
        debugPrint('Recommendation logging failed: $e');
        // Recommendation logging is best-effort support data.
      }
    }

    return AssessmentQuestionLoadResult(
      questions: fallbackQuestions,
      source: 'Local fallback',
      usedFallback: true,
      message: restrictToBasic
          ? 'Loaded the built-in $normalizedCourse basic assessment set for this selected course.'
          : 'Loaded a unique recommended assessment from the built-in advanced bank for $normalizedCourse.',
    );
  }

  Future<void> markAssessmentCompleted(
    String uid, {
    required Map<String, dynamic> latestAssessmentSummary,
  }) {
    return userDoc(uid).set({
      'assessmentCompleted': true,
      'hasCompletedInitialAssessment': true,
      'latestAssessmentSummary': latestAssessmentSummary,
      'latestAssessmentAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Future<void> saveAssessmentResultAndCompletion({
    required String uid,
    required String assessmentId,
    required Map<String, dynamic> assessmentData,
    required Map<String, dynamic> latestAssessmentSummary,
    required Map<String, dynamic> performanceMetrics,
    required Map<String, dynamic> classTestPrediction,
    required Map<String, dynamic> finalMarksPrediction,
    String? semesterId,
    String assessmentType = 'quiz',
  }) async {
    final assessmentDoc = assessmentsRef().doc(assessmentId);
    final compatibilityAssessmentResultDoc = assessmentResultsRef().doc(
      assessmentId,
    );
    final userResultDoc = userResultsRef(uid).doc(assessmentId);
    final assessmentHistoryDoc = assessmentHistoryRef(uid).doc(assessmentId);
    final userAssessmentAttemptDoc = userAssessmentAttemptsRef(
      uid,
    ).doc(assessmentId);
    final assessmentAttemptMirrorDoc = userAssessmentsMirrorRef().doc(
      '${uid}_$assessmentId',
    );
    final userAttemptHistoryDoc = userAttemptsHistoryRef(uid).doc(assessmentId);
    final userAttemptMirrorDoc = userAttemptsRef().doc('${uid}_$assessmentId');
    final classTestPredictionId = '${assessmentId}_class_test';
    final finalMarksPredictionId = '${assessmentId}_final_marks';
    final userClassTestPredictionDoc = userPredictionsRef(
      uid,
    ).doc(classTestPredictionId);
    final userFinalMarksPredictionDoc = userPredictionsRef(
      uid,
    ).doc(finalMarksPredictionId);
    final now = DateTime.now().toIso8601String();
    final normalizedData = {
      ...assessmentData,
      ..._ownerFields(uid, includeStudentId: true),
      'semesterId': semesterId,
      'assessmentType': assessmentType,
      'marksObtained':
          (assessmentData['percentageScore'] as num?)?.toDouble() ?? 0.0,
      'grade':
          latestAssessmentSummary['performanceLevel']?.toString() ?? 'Unrated',
      'evaluationTimestamp': assessmentData['evaluationTimestamp'] ?? now,
      'assessmentId': assessmentId,
      'createdAt': assessmentData['createdAt'] ?? now,
      'updatedAt': now,
      'status': 'completed',
    };
    final assessmentRecord = {
      ...normalizedData,
      'type': 'assessment_submission',
      'title': 'Assessment Submission',
      'responses': {
        'selectedAnswerIndexes': assessmentData['selectedAnswerIndexes'],
        'correctAnswerIndexes': assessmentData['correctAnswerIndexes'],
        'questionReview': assessmentData['questionReview'],
      },
      'performanceMetrics': performanceMetrics,
      'classTestPrediction': classTestPrediction,
      'finalMarksPrediction': finalMarksPrediction,
    };
    final resultRecord = {
      ...normalizedData,
      'assessmentId': assessmentId,
      'resultId': assessmentId,
      'type': 'assessment_result',
      'assessmentType': assessmentType,
      'score': performanceMetrics['score'] ?? normalizedData['percentageScore'],
      'performanceLevel':
          performanceMetrics['performanceLevel'] ??
          latestAssessmentSummary['performanceLevel'] ??
          'Unrated',
      'questions': assessmentData['questions'],
      'userAnswers': assessmentData['userAnswers'],
      'correctAnswers': assessmentData['correctAnswers'],
      'questionReview': assessmentData['questionReview'],
      'responses': {
        'selectedAnswerIndexes': assessmentData['selectedAnswerIndexes'],
        'correctAnswerIndexes': assessmentData['correctAnswerIndexes'],
        'questionReview': assessmentData['questionReview'],
      },
      'weakAreas':
          assessmentData['weakAreas'] ?? latestAssessmentSummary['weakAreas'],
      'strongestAreas':
          assessmentData['strongestAreas'] ??
          latestAssessmentSummary['strongestAreas'],
      'recommendationContext': assessmentData['recommendationContext'],
      'assessmentSource': assessmentData['assessmentSource'],
      'performanceMetrics': performanceMetrics,
      'classTestPrediction': classTestPrediction,
      'finalMarksPrediction': finalMarksPrediction,
      'source': 'assessment_submission',
      'sourceAssessmentPath': 'assessments/$assessmentId',
      'updatedAt': now,
      'status': 'completed',
    };

    final historyRecord = {
      ...resultRecord,
      'historyType': 'assessment_detail',
      'timestamp': resultRecord['timestamp'] ?? now,
    };
    final classTestPredictionRecord = _buildPredictionRecord(
      uid: uid,
      predictionId: classTestPredictionId,
      semesterId: semesterId,
      semester: _toInt(assessmentData['semester']),
      assessmentId: assessmentId,
      assessmentType: assessmentType,
      course: assessmentData['course']?.toString(),
      classLevel: assessmentData['classLevel']?.toString(),
      subjects: (assessmentData['subjects'] as List?)?.cast<String>(),
      prediction: classTestPrediction,
      performanceMetrics: performanceMetrics,
      status: 'generated',
      createdAt: now,
    );
    final finalMarksPredictionRecord = _buildPredictionRecord(
      uid: uid,
      predictionId: finalMarksPredictionId,
      semesterId: semesterId,
      semester: _toInt(assessmentData['semester']),
      assessmentId: assessmentId,
      assessmentType: assessmentType,
      course: assessmentData['course']?.toString(),
      classLevel: assessmentData['classLevel']?.toString(),
      subjects: (assessmentData['subjects'] as List?)?.cast<String>(),
      prediction: finalMarksPrediction,
      performanceMetrics: performanceMetrics,
      status: 'generated',
      createdAt: now,
    );
    final userSummaryUpdate = {
      'assessmentCompleted': true,
      'hasCompletedInitialAssessment': true,
      if (assessmentData['course'] != null) 'course': assessmentData['course'],
      if (assessmentData['classLevel'] != null ||
          latestAssessmentSummary['classLevel'] != null)
        'classLevel':
            assessmentData['classLevel'] ??
            latestAssessmentSummary['classLevel'],
      'latestAssessmentSummary': latestAssessmentSummary,
      'latestAssessmentAt': now,
      'latestResultRef': {
        'resultId': assessmentId,
        'assessmentId': assessmentId,
        'collection': 'users/$uid/results',
        'path': 'users/$uid/results/$assessmentId',
        'updatedAt': now,
      },
      'latestPredictionRefs': {
        'classTest': 'users/$uid/predictions/$classTestPredictionId',
        'finalMarks': 'users/$uid/predictions/$finalMarksPredictionId',
        'updatedAt': now,
      },
      'updatedAt': now,
    };
    final assessmentAttemptRecord = _buildUserAssessmentAttemptRecord(
      uid: uid,
      assessmentId: assessmentId,
      assessmentData: assessmentData,
      assessmentType: assessmentType,
      semesterId: semesterId,
      timestamp: now,
    );
    final userAttemptRecord = _buildUserAttemptRecord(
      uid: uid,
      assessmentId: assessmentId,
      assessmentData: assessmentData,
      assessmentType: assessmentType,
      semesterId: semesterId,
      timestamp: now,
    );

    final primaryBatch = _db.batch();
    primaryBatch.set(assessmentDoc, assessmentRecord, SetOptions(merge: true));
    primaryBatch.set(
      compatibilityAssessmentResultDoc,
      normalizedData,
      SetOptions(merge: true),
    );
    primaryBatch.set(userResultDoc, resultRecord, SetOptions(merge: true));
    primaryBatch.set(
      assessmentHistoryDoc,
      historyRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(
      userAssessmentAttemptDoc,
      assessmentAttemptRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(
      assessmentAttemptMirrorDoc,
      assessmentAttemptRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(
      userAttemptHistoryDoc,
      userAttemptRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(
      userAttemptMirrorDoc,
      userAttemptRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(
      userClassTestPredictionDoc,
      classTestPredictionRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(
      userFinalMarksPredictionDoc,
      finalMarksPredictionRecord,
      SetOptions(merge: true),
    );
    primaryBatch.set(userDoc(uid), userSummaryUpdate, SetOptions(merge: true));

    try {
      await primaryBatch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        rethrow;
      }

      final fallbackBatch = _db.batch();
      fallbackBatch.set(userResultDoc, {
        ...resultRecord,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      fallbackBatch.set(assessmentHistoryDoc, {
        ...historyRecord,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      fallbackBatch.set(userAssessmentAttemptDoc, {
        ...assessmentAttemptRecord,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      fallbackBatch.set(userAttemptHistoryDoc, {
        ...userAttemptRecord,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      fallbackBatch.set(userClassTestPredictionDoc, {
        ...classTestPredictionRecord,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      fallbackBatch.set(userFinalMarksPredictionDoc, {
        ...finalMarksPredictionRecord,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      fallbackBatch.set(userDoc(uid), {
        ...userSummaryUpdate,
        'latestAssessmentStorageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
      await fallbackBatch.commit();
    }

    try {
      await _syncUserPerformanceProfiles(
        uid: uid,
        assessmentId: assessmentId,
        assessmentData: assessmentData,
        timestamp: now,
      );
    } catch (e) {
      debugPrint('Performance snapshot write failed: $e');
      // User performance snapshots are best-effort support data.
    }

    try {
      await syncSmartNotificationsForUser(uid);
    } catch (e) {
      debugPrint('Smart notifications sync failed: $e');
      // Smart notifications are best-effort and should not block writes.
    }
  }

  Map<String, dynamic> _buildUserAssessmentAttemptRecord({
    required String uid,
    required String assessmentId,
    required Map<String, dynamic> assessmentData,
    required String assessmentType,
    required String? semesterId,
    required String timestamp,
  }) {
    final attemptedQuestionIds = <String>{
      ..._normalizeStringList(assessmentData['questionsAttempted']),
      ..._extractQuestionIdsFromRecords([assessmentData]),
      ..._normalizeStringList(
        (assessmentData['questions'] as Iterable?)?.map(
          (item) => (item as Map?)?['questionId'],
        ),
      ),
    }.toList();

    return {
      ..._ownerFields(uid, includeStudentId: true),
      'assessmentId': assessmentId,
      'course': AcademicCatalog.normalizeCourse(
        assessmentData['course']?.toString(),
      ),
      'classLevel': AcademicCatalog.normalizeClassLevel(
        assessmentData['classLevel']?.toString(),
      ),
      'semesterId': semesterId ?? assessmentData['semesterId'],
      'semester': _toInt(assessmentData['semester']),
      'assessmentType': assessmentType,
      'questionsAttempted': attemptedQuestionIds,
      'questionCount': attemptedQuestionIds.length,
      'percentageScore':
          (assessmentData['percentageScore'] as num?)?.toDouble() ??
          (assessmentData['score'] as Map?)?['percentage'],
      'performanceLevel':
          assessmentData['performanceLevel']?.toString() ??
          (assessmentData['performanceAnalysis'] as Map?)?['performanceLevel']
              ?.toString(),
      'timestamp':
          assessmentData['timestamp'] ??
          assessmentData['submittedAt'] ??
          timestamp,
      'createdAt': assessmentData['createdAt'] ?? timestamp,
      'updatedAt': timestamp,
      'status': 'completed',
    };
  }

  Map<String, dynamic> _buildUserAttemptRecord({
    required String uid,
    required String assessmentId,
    required Map<String, dynamic> assessmentData,
    required String assessmentType,
    required String? semesterId,
    required String timestamp,
  }) {
    final attemptedQuestionIds = <String>{
      ..._normalizeStringList(assessmentData['questionsAttempted']),
      ..._extractQuestionIdsFromRecords([assessmentData]),
    }.toList();
    final recommendationContextRaw = assessmentData['recommendationContext'];
    final recommendationContext = recommendationContextRaw is Map
        ? Map<String, dynamic>.from(recommendationContextRaw)
        : null;
    final recommendationType = _recommendedAssessmentTypeFromEntryPoint(
      recommendationContext?['entryPointId']?.toString(),
    );

    return {
      ..._ownerFields(uid, includeStudentId: true),
      'assessmentId': assessmentId,
      'assessmentType': assessmentType,
      'recommendationType': recommendationType,
      'semesterId': semesterId ?? assessmentData['semesterId'],
      'course': AcademicCatalog.normalizeCourse(
        assessmentData['course']?.toString(),
      ),
      'classLevel': AcademicCatalog.normalizeClassLevel(
        assessmentData['classLevel']?.toString(),
      ),
      'questionsAttempted': attemptedQuestionIds,
      'questionCount': attemptedQuestionIds.length,
      'createdAt': assessmentData['createdAt'] ?? timestamp,
      'updatedAt': timestamp,
      'timestamp':
          assessmentData['timestamp'] ??
          assessmentData['submittedAt'] ??
          timestamp,
      'source': recommendationContext == null
          ? 'assessment'
          : 'recommended_assessment',
      ...?recommendationContext == null
          ? null
          : {'recommendationContext': recommendationContext},
      'status': 'completed',
    };
  }

  Future<Set<String>> _fetchAttemptedQuestionIds(String uid) async {
    final attemptedIds = <String>{};

    try {
      final attemptsSnapshot = await userAttemptsHistoryRef(uid)
          .orderBy('updatedAt', descending: true)
          .limit(40)
          .get(const GetOptions(source: Source.serverAndCache));
      for (final doc in attemptsSnapshot.docs) {
        final attempted = doc.data()['questionsAttempted'];
        if (attempted is Iterable) {
          for (final value in attempted) {
            final id = value?.toString().trim() ?? '';
            if (id.isNotEmpty) {
              attemptedIds.add(id);
            }
          }
        }
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' && e.code != 'unavailable') {
        rethrow;
      }
    }

    if (attemptedIds.isEmpty) {
      try {
        final fallbackSnapshot = await userAssessmentAttemptsRef(uid)
            .orderBy('timestamp', descending: true)
            .limit(40)
            .get(const GetOptions(source: Source.serverAndCache));
        for (final doc in fallbackSnapshot.docs) {
          final attempted = doc.data()['questionsAttempted'];
          if (attempted is Iterable) {
            for (final value in attempted) {
              final id = value?.toString().trim() ?? '';
              if (id.isNotEmpty) {
                attemptedIds.add(id);
              }
            }
          }
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' && e.code != 'unavailable') {
          rethrow;
        }
      }
    }

    return attemptedIds;
  }

  Future<void> _storeRecommendedAssessmentPlan({
    required String uid,
    required String normalizedCourse,
    required String? normalizedClassLevel,
    required AssessmentLaunchConfig? launchConfig,
    required _QuestionSelectionProfile selectionProfile,
    required List<Question> questions,
  }) async {
    final createdAt = DateTime.now().toIso8601String();
    final docId = recommendedAssessmentsRef().doc().id;
    final recommendationType = _recommendedAssessmentTypeFromEntryPoint(
      launchConfig?.entryPointId,
    );
    final record = {
      ..._ownerFields(uid, includeStudentId: true),
      'recommendedAssessmentId': docId,
      'questions': questions.map((question) => question.id).toList(),
      'questionCount': questions.length,
      'type': recommendationType,
      'course': normalizedCourse,
      'classLevel': normalizedClassLevel,
      'focusAreas': launchConfig?.focusAreas ?? const <String>[],
      'preferredSubjects': launchConfig?.preferredSubjects ?? const <String>[],
      'preferredDifficulties':
          launchConfig?.preferredDifficulties ?? const <String>[],
      'analysisTags': launchConfig?.analysisTags ?? const <String>[],
      'weakAreas': selectionProfile.weakTopics,
      'weakSubjects': selectionProfile.weakSubjects,
      'strongSubjects': selectionProfile.strongSubjects,
      'createdAt': createdAt,
      'updatedAt': createdAt,
      'status': 'generated',
    };

    final batch = _db.batch();
    batch.set(
      recommendedAssessmentsRef().doc(docId),
      record,
      SetOptions(merge: true),
    );
    batch.set(
      userRecommendedAssessmentsRef(uid).doc(docId),
      record,
      SetOptions(merge: true),
    );

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        rethrow;
      }

      await userRecommendedAssessmentsRef(uid).doc(docId).set({
        ...record,
        'storageMode': 'user_scoped_fallback',
      }, SetOptions(merge: true));
    }
  }

  Future<void> _syncUserPerformanceProfiles({
    required String uid,
    required String assessmentId,
    required Map<String, dynamic> assessmentData,
    required String timestamp,
  }) async {
    final questionReview =
        assessmentData['questionReview'] ??
        (assessmentData['responses'] as Map?)?['questionReview'];
    if (questionReview is! Iterable) {
      return;
    }

    final subjectStats = <String, _PerformanceAccumulator>{};
    for (final item in questionReview) {
      if (item is! Map) {
        continue;
      }
      final subject = _firstNonEmptyString([
        item['subject'],
        item['category'],
        item['topic'],
      ]);
      if (subject == null) {
        continue;
      }
      final topic = _firstNonEmptyString([item['topic'], item['category']]);
      final isCorrect = item['isCorrect'] == true;
      subjectStats
          .putIfAbsent(subject, _PerformanceAccumulator.new)
          .add(isCorrect ? 100 : 0, isCorrect: isCorrect, topic: topic);
    }

    if (subjectStats.isEmpty) {
      return;
    }

    final normalizedCourse = AcademicCatalog.normalizeCourse(
      assessmentData['course']?.toString(),
    );
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      assessmentData['classLevel']?.toString(),
    );
    final existingSnapshot = await userPerformanceProfileRef(
      uid,
    ).get(const GetOptions(source: Source.serverAndCache));
    final existingById = <String, Map<String, dynamic>>{
      for (final doc in existingSnapshot.docs) doc.id: doc.data(),
    };

    final primaryBatch = _db.batch();
    for (final entry in subjectStats.entries) {
      final subject = entry.key;
      final stats = entry.value;
      final subjectDocId = _subjectProfileDocumentId(subject);
      final existing = existingById[subjectDocId];
      final previousAssessmentCount =
          (existing?['assessmentCount'] as num?)?.toInt() ?? 0;
      final previousScore = (existing?['score'] as num?)?.toDouble();
      final latestScore = stats.averageScore;
      final mergedScore = previousScore == null
          ? latestScore
          : ((previousScore * previousAssessmentCount) + latestScore) /
                (previousAssessmentCount + 1);
      final previousTotalQuestions =
          (existing?['totalQuestionsAnswered'] as num?)?.toInt() ?? 0;
      final previousCorrectAnswers =
          (existing?['correctAnswers'] as num?)?.toInt() ?? 0;
      final totalQuestionsAnswered = previousTotalQuestions + stats.count;
      final correctAnswers = previousCorrectAnswers + stats.correctCount;
      final record = {
        ..._ownerFields(uid, includeStudentId: true),
        'subjectId': subjectDocId,
        'subject': subject,
        'course': normalizedCourse ?? assessmentData['course'],
        'classLevel': normalizedClassLevel ?? assessmentData['classLevel'],
        'semesterId': assessmentData['semesterId'],
        'assessmentType': assessmentData['assessmentType'],
        'assessmentCount': previousAssessmentCount + 1,
        'score': mergedScore,
        'latestScore': latestScore,
        'performanceLevel': _performanceLevelForScore(mergedScore),
        'correctAnswers': correctAnswers,
        'totalQuestionsAnswered': totalQuestionsAnswered,
        'accuracy': totalQuestionsAnswered == 0
            ? 0
            : (correctAnswers / totalQuestionsAnswered) * 100,
        'recentTopics': stats.topics.toList(),
        'lastAssessmentId': assessmentId,
        'createdAt': existing?['createdAt'] ?? timestamp,
        'updatedAt': timestamp,
      };

      primaryBatch.set(
        userPerformanceProfileRef(uid).doc(subjectDocId),
        record,
        SetOptions(merge: true),
      );
      primaryBatch.set(
        userPerformanceRef().doc('${uid}_$subjectDocId'),
        record,
        SetOptions(merge: true),
      );
    }

    try {
      await primaryBatch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        rethrow;
      }

      final fallbackBatch = _db.batch();
      for (final entry in subjectStats.entries) {
        final subjectDocId = _subjectProfileDocumentId(entry.key);
        final existing = existingById[subjectDocId];
        final latestScore = entry.value.averageScore;
        final previousAssessmentCount =
            (existing?['assessmentCount'] as num?)?.toInt() ?? 0;
        final previousScore = (existing?['score'] as num?)?.toDouble();
        final mergedScore = previousScore == null
            ? latestScore
            : ((previousScore * previousAssessmentCount) + latestScore) /
                  (previousAssessmentCount + 1);
        final previousTotalQuestions =
            (existing?['totalQuestionsAnswered'] as num?)?.toInt() ?? 0;
        final previousCorrectAnswers =
            (existing?['correctAnswers'] as num?)?.toInt() ?? 0;
        final totalQuestionsAnswered =
            previousTotalQuestions + entry.value.count;
        final correctAnswers =
            previousCorrectAnswers + entry.value.correctCount;
        fallbackBatch.set(
          userPerformanceProfileRef(uid).doc(subjectDocId),
          {
            ..._ownerFields(uid, includeStudentId: true),
            'subjectId': subjectDocId,
            'subject': entry.key,
            'course': normalizedCourse ?? assessmentData['course'],
            'classLevel': normalizedClassLevel ?? assessmentData['classLevel'],
            'semesterId': assessmentData['semesterId'],
            'assessmentType': assessmentData['assessmentType'],
            'assessmentCount': previousAssessmentCount + 1,
            'score': mergedScore,
            'latestScore': latestScore,
            'performanceLevel': _performanceLevelForScore(mergedScore),
            'correctAnswers': correctAnswers,
            'totalQuestionsAnswered': totalQuestionsAnswered,
            'accuracy': totalQuestionsAnswered == 0
                ? 0
                : (correctAnswers / totalQuestionsAnswered) * 100,
            'recentTopics': entry.value.topics.toList(),
            'lastAssessmentId': assessmentId,
            'createdAt': existing?['createdAt'] ?? timestamp,
            'updatedAt': timestamp,
            'storageMode': 'user_scoped_fallback',
          },
          SetOptions(merge: true),
        );
      }
      await fallbackBatch.commit();
    }
  }

  Future<List<Map<String, dynamic>>> _fetchUserPerformanceRecords({
    required String uid,
    required String normalizedCourse,
    String? normalizedClassLevel,
  }) async {
    try {
      Query<Map<String, dynamic>> query = userPerformanceProfileRef(uid);
      if (normalizedClassLevel != null) {
        query = query.where('classLevel', isEqualTo: normalizedClassLevel);
      }
      final snapshot = await query.get(
        const GetOptions(source: Source.serverAndCache),
      );
      return snapshot.docs.map((doc) => {...doc.data(), 'id': doc.id}).where((
        record,
      ) {
        final recordCourse = AcademicCatalog.normalizeCourse(
          record['course']?.toString(),
        );
        return recordCourse == null || recordCourse == normalizedCourse;
      }).toList();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unavailable') {
        return const <Map<String, dynamic>>[];
      }
      rethrow;
    }
  }

  _QuestionSelectionProfile _buildQuestionSelectionProfile({
    required String normalizedCourse,
    String? normalizedClassLevel,
    required List<Map<String, dynamic>> recentAssessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    required List<Map<String, dynamic>> performanceRecords,
    required List<String> preferredSubjects,
    required List<String> focusAreas,
  }) {
    final weakSubjects = <String>[];
    final averageSubjects = <String>[];
    final strongSubjects = <String>[];
    final weakTopics = <String>[];
    final averageTopics = <String>[];
    final strongTopics = <String>[];
    final subjectReviewStats = <String, _PerformanceAccumulator>{};
    final topicReviewStats = <String, _PerformanceAccumulator>{};

    void addByLevel(String? label, String? level, {bool isTopic = false}) {
      final normalizedLabel = label?.trim();
      final normalizedLevel = _normalizePerformanceLevel(level);
      if (normalizedLabel == null ||
          normalizedLabel.isEmpty ||
          normalizedLevel == null) {
        return;
      }
      late final List<String> target;
      if (normalizedLevel == 'weak') {
        target = isTopic ? weakTopics : weakSubjects;
      } else if (normalizedLevel == 'strong') {
        target = isTopic ? strongTopics : strongSubjects;
      } else {
        target = isTopic ? averageTopics : averageSubjects;
      }
      _appendUniqueStrings(target, [normalizedLabel]);
    }

    for (final record in performanceRecords) {
      addByLevel(
        _firstNonEmptyString([record['subject'], record['topic']]),
        record['performanceLevel']?.toString() ??
            _performanceLevelForScore((record['score'] as num?)?.toDouble()),
      );
    }

    for (final record in academicProgressRecords) {
      final recordClassLevel = AcademicCatalog.normalizeClassLevel(
        record['classLevel']?.toString() ??
            record['selected_class']?.toString(),
      );
      if (normalizedClassLevel != null &&
          recordClassLevel != null &&
          recordClassLevel != normalizedClassLevel) {
        continue;
      }

      for (final key in ['step1_data', 'step2_data']) {
        final stepData = record[key];
        if (stepData is! Map) {
          continue;
        }

        final percentages = stepData['percentages'];
        if (percentages is Map) {
          for (final entry in percentages.entries) {
            addByLevel(
              entry.key.toString(),
              _performanceLevelForScore((entry.value as num?)?.toDouble()),
            );
          }
        }

        final subjectRisk = stepData['subject_risk'];
        if (subjectRisk is Map) {
          for (final entry in subjectRisk.entries) {
            addByLevel(entry.key.toString(), entry.value?.toString());
          }
        }
      }
    }

    for (final record in recentAssessmentRecords) {
      final recordCourse = AcademicCatalog.normalizeCourse(
        record['course']?.toString(),
      );
      if (recordCourse != null && recordCourse != normalizedCourse) {
        continue;
      }

      final recordClassLevel = AcademicCatalog.normalizeClassLevel(
        record['classLevel']?.toString() ??
            record['selected_class']?.toString(),
      );
      if (normalizedClassLevel != null &&
          recordClassLevel != null &&
          recordClassLevel != normalizedClassLevel) {
        continue;
      }

      _appendUniqueStrings(
        weakTopics,
        _normalizeStringList(
          record['weakAreas'] ??
              (record['performanceAnalysis'] as Map?)?['weakAreas'],
        ),
      );
      _appendUniqueStrings(
        strongTopics,
        _normalizeStringList(record['strongestAreas']),
      );

      final review =
          record['questionReview'] ??
          (record['responses'] as Map?)?['questionReview'];
      if (review is! Iterable) {
        continue;
      }
      for (final item in review) {
        if (item is! Map) {
          continue;
        }
        final isCorrect = item['isCorrect'] == true;
        final subject = _firstNonEmptyString([
          item['subject'],
          item['category'],
        ]);
        final topic = _firstNonEmptyString([item['topic'], item['category']]);
        if (subject != null) {
          subjectReviewStats
              .putIfAbsent(subject, _PerformanceAccumulator.new)
              .add(isCorrect ? 100 : 0, isCorrect: isCorrect, topic: topic);
        }
        if (topic != null) {
          topicReviewStats
              .putIfAbsent(topic, _PerformanceAccumulator.new)
              .add(isCorrect ? 100 : 0, isCorrect: isCorrect, topic: topic);
        }
      }
    }

    for (final entry in subjectReviewStats.entries) {
      addByLevel(
        entry.key,
        _performanceLevelForScore(entry.value.averageScore),
      );
    }
    for (final entry in topicReviewStats.entries) {
      addByLevel(
        entry.key,
        _performanceLevelForScore(entry.value.averageScore),
        isTopic: true,
      );
    }

    _appendUniqueStrings(weakTopics, focusAreas);
    if (averageSubjects.isEmpty) {
      _appendUniqueStrings(averageSubjects, preferredSubjects);
    }

    return _QuestionSelectionProfile(
      weakSubjects: weakSubjects,
      averageSubjects: averageSubjects,
      strongSubjects: strongSubjects,
      weakTopics: weakTopics,
      averageTopics: averageTopics,
      strongTopics: strongTopics,
    );
  }

  Future<Map<String, Map<String, dynamic>>> fetchAcademicProgressBySemester(
    String uid,
  ) async {
    final snap = await academicProgressRef(uid).get();
    final records = <String, Map<String, dynamic>>{};
    for (final doc in snap.docs) {
      records[doc.id] = {...doc.data(), 'id': doc.id};
    }
    return records;
  }

  Future<SemesterPredictionAccessState> fetchSemesterPredictionAccessState({
    required String uid,
    required String classLevel,
    required int semester,
  }) async {
    final normalizedClassLevel =
        AcademicCatalog.normalizeClassLevel(classLevel) ?? classLevel;
    final semesterId = semesterDocumentId(
      classLevel: normalizedClassLevel,
      semester: semester,
    );

    var classTestCompleted = false;
    var finalMarksCompleted = false;

    try {
      final progressSnapshot = await academicProgressDoc(
        uid,
        semesterId,
      ).get(const GetOptions(source: Source.serverAndCache));
      final progressData = progressSnapshot.data();
      if (progressData != null) {
        classTestCompleted =
            progressData['classTestCompleted'] == true ||
            progressData['step1_completed'] == true;
        finalMarksCompleted =
            progressData['finalMarksCompleted'] == true ||
            progressData['step2_completed'] == true;
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' && e.code != 'unavailable') {
        rethrow;
      }
    }

    if (!finalMarksCompleted) {
      try {
        final snapshot = await userPredictionsRef(uid)
            .where('source', isEqualTo: 'semester_prediction')
            .where('classLevel', isEqualTo: normalizedClassLevel)
            .where('semester', isEqualTo: semester)
            .limit(2)
            .get(const GetOptions(source: Source.serverAndCache));

        for (final doc in snapshot.docs) {
          final data = doc.data();
          final type = data['predictionType']?.toString();
          classTestCompleted =
              classTestCompleted ||
              data['classTestCompleted'] == true ||
              type == 'class_test';
          finalMarksCompleted =
              finalMarksCompleted ||
              data['finalMarksCompleted'] == true ||
              type == 'final_marks';
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' &&
            e.code != 'unavailable' &&
            e.code != 'failed-precondition') {
          rethrow;
        }
      }
    }

    return SemesterPredictionService.resolveAccessState(
      classTestCompleted: classTestCompleted,
      finalMarksCompleted: finalMarksCompleted,
    );
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> academicProgressStream(
    String uid,
  ) => academicProgressRef(uid).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> predictionHistoryStream(
    String uid,
  ) => predictionHistoryRef(
    uid,
  ).orderBy('timestamp', descending: true).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> assessmentHistoryStream(
    String uid,
  ) => assessmentHistoryRef(
    uid,
  ).orderBy('timestamp', descending: true).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> userNotificationsStream(
    String uid,
  ) => userNotificationsRef(
    uid,
  ).orderBy('createdAt', descending: true).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> userPerformanceMetricsStream(
    String uid,
  ) => userPerformanceMetricsRef(
    uid,
  ).orderBy('timestamp', descending: true).snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> userCareerInsightStream({
    required String uid,
    required String? classLevel,
  }) => userCareerInsightsRef(
    uid,
  ).doc(careerInsightDocumentId(classLevel: classLevel)).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> dashboardEventsStream() =>
      eventsRef().limit(12).snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> classBenchmarkStream(
    String classLevel,
  ) => classBenchmarkDoc(classLevel).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> classBenchmarksStream() =>
      performanceMetricsRef().snapshots();

  Query<Map<String, dynamic>> userNotificationsQuery(String uid) =>
      userNotificationsRef(uid).orderBy('createdAt', descending: true);

  Future<void> saveCareerInsights({
    required String uid,
    required String? course,
    required String? classLevel,
    required int? semester,
    required String selectedCareerFieldId,
    required String selectedCareerField,
    required Map<String, dynamic> snapshot,
  }) async {
    final docId = careerInsightDocumentId(classLevel: classLevel);
    final timestamp = DateTime.now().toIso8601String();
    final existing = await userCareerInsightsRef(uid).doc(docId).get();
    final existingCreatedAt = existing.data()?['createdAt'];
    final payload = {
      ..._ownerFields(uid, includeStudentId: true),
      'insightId': docId,
      'course': course,
      'classLevel': AcademicCatalog.normalizeClassLevel(classLevel),
      'semester': semester,
      'selectedCareerFieldId': selectedCareerFieldId,
      'selectedCareerField': selectedCareerField,
      'recommendations': snapshot['recommendations'],
      'strongAreas': snapshot['strongAreas'],
      'weakAreas': snapshot['weakAreas'],
      'interestSignals': snapshot['interestSignals'],
      'skillInsights': snapshot['skillInsights'],
      'growthPoints': snapshot['growthPoints'],
      'updatedAt': timestamp,
      'createdAt': existingCreatedAt ?? timestamp,
    };

    await userCareerInsightsRef(
      uid,
    ).doc(docId).set(payload, SetOptions(merge: true));
    await careerInsightsRef()
        .doc('${uid}_$docId')
        .set(payload, SetOptions(merge: true));
  }

  Future<void> upsertUserNotifications(
    String uid,
    List<AppNotification> notifications,
  ) async {
    for (final notification in notifications) {
      await upsertUserNotification(uid, notification);
    }
  }

  Future<void> upsertUserNotification(
    String uid,
    AppNotification notification,
  ) async {
    final docRef = userNotificationsRef(uid).doc(notification.id);
    final existing = await docRef.get();
    final existingData = existing.data();
    final now = DateTime.now();
    final existingCreatedAt = existingData == null
        ? null
        : AppNotification.fromMap(notification.id, existingData).createdAt;
    final titleChanged =
        existingData?['title']?.toString() != notification.title;
    final messageChanged =
        existingData?['message']?.toString() != notification.message;
    final contentChanged = titleChanged || messageChanged;

    await docRef.set({
      ...notification.toMap(),
      ..._ownerFields(uid),
      'createdAt': (existingCreatedAt ?? notification.createdAt)
          .toIso8601String(),
      'updatedAt': now.toIso8601String(),
      'isRead': contentChanged
          ? false
          : (existingData?['isRead'] == true || notification.isRead),
      ...(contentChanged
          ? <String, dynamic>{'inAppShownAt': null, 'systemShownAt': null}
          : <String, dynamic>{
              'inAppShownAt': existingData?['inAppShownAt'],
              'systemShownAt': existingData?['systemShownAt'],
            }),
    }, SetOptions(merge: true));
  }

  Future<void> markNotificationRead(
    String uid,
    String notificationId, {
    bool isRead = true,
  }) {
    return userNotificationsRef(uid).doc(notificationId).set({
      'isRead': isRead,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Future<void> markAllNotificationsRead(String uid) async {
    final snapshot = await userNotificationsRef(
      uid,
    ).where('isRead', isEqualTo: false).get();
    if (snapshot.docs.isEmpty) {
      return;
    }

    final batch = _db.batch();
    final now = DateTime.now().toIso8601String();
    for (final doc in snapshot.docs) {
      batch.set(doc.reference, {
        'isRead': true,
        'updatedAt': now,
      }, SetOptions(merge: true));
    }
    await batch.commit();
  }

  Future<void> markNotificationDelivered(
    String uid,
    String notificationId, {
    bool inApp = false,
    bool system = false,
  }) {
    final now = DateTime.now().toIso8601String();
    return userNotificationsRef(uid).doc(notificationId).set({
      if (inApp) 'inAppShownAt': now,
      if (system) 'systemShownAt': now,
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  Future<void> deleteNotification(String uid, String notificationId) {
    return userNotificationsRef(uid).doc(notificationId).delete();
  }

  Future<void> clearNotifications(String uid) async {
    final snapshot = await userNotificationsQuery(uid).get();
    if (snapshot.docs.isEmpty) {
      return;
    }

    final batch = _db.batch();
    for (final doc in snapshot.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  Future<void> syncSmartNotificationsForUser(String uid) async {
    final userSnapshot = await getUserDocOptimized(uid);
    final currentSelection = resolveCurrentSelectionFromUserData(
      userSnapshot.data(),
    );
    final currentClassLevel = currentSelection['selectedClass']?.toString();

    final assessmentSnapshot = await userAssessmentsQuery(uid).limit(12).get();
    final academicProgressSnapshot = await academicProgressRef(
      uid,
    ).limit(12).get();
    final assessmentRecords = assessmentSnapshot.docs
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();
    final academicProgressRecords = academicProgressSnapshot.docs
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();

    final notifications = SmartNotificationService.buildNotifications(
      uid: uid,
      assessmentRecords: assessmentRecords,
      academicProgressRecords: academicProgressRecords,
      currentClassLevel: currentClassLevel,
    );

    await upsertUserNotifications(uid, notifications);
  }

  Future<void> ensureAcademicProgressSelection({
    required String uid,
    required String course,
    required String classLevel,
    required int semester,
    required List<String> subjects,
    bool allowDirectStep2 = true,
  }) async {
    final semesterDocId = semesterDocumentId(
      classLevel: classLevel,
      semester: semester,
    );
    final ref = academicProgressDoc(uid, semesterDocId);
    final existing = await ref.get();
    final data = existing.data();
    final now = DateTime.now().toIso8601String();
    final normalizedSubjects = _normalizeSubjectsList(subjects);
    final persistedSubjects =
        (data?['step1_completed'] == true || data?['step2_completed'] == true)
        ? _normalizeSubjectsList(
            data?['subjects'],
            fallback: normalizedSubjects,
          )
        : normalizedSubjects;

    await ref.set({
      ..._ownerFields(uid),
      'course': course,
      'semester_id': semesterDocId,
      'selected_course': course,
      'selected_class': classLevel,
      'selected_semester': semester,
      'classLevel': classLevel,
      'semester': semester,
      'subjects': persistedSubjects,
      'step1_completed': data?['step1_completed'] == true,
      'step2_completed': data?['step2_completed'] == true,
      'classTestCompleted': data?['step1_completed'] == true,
      'finalMarksCompleted': data?['step2_completed'] == true,
      'allow_direct_step2': data?['allow_direct_step2'] ?? allowDirectStep2,
      'status': data?['status'] ?? 'pending',
      'createdAt': data?['createdAt'] ?? now,
      'updatedAt': now,
    }, SetOptions(merge: true));

    await userDoc(uid).set({
      'course': course,
      'classLevel': classLevel,
      'academicContext': {
        'course': course,
        'classLevel': classLevel,
        'updatedAt': now,
      },
      'currentSelection': {
        'course': course,
        'selectedClass': classLevel,
        'selectedSemester': semester,
        'subjects': persistedSubjects,
        'semesterId': semesterDocId,
        'updatedAt': now,
      },
      'semesterSelectionState': {
        'selectedCourse': course,
        'selectedClass': classLevel,
        'selectedSemester': semester,
        'selectedSubjectsBySemester': <String, List<String>>{
          '$semester': persistedSubjects,
        },
        'updatedAt': now,
      },
    }, SetOptions(merge: true));
  }

  Future<void> saveStep1Prediction({
    required String uid,
    required String course,
    required String classLevel,
    required int semester,
    required List<String> subjects,
    required Map<String, Map<String, double>> subjectMarks,
    required Map<String, double> subjectPercentages,
    required Map<String, String> subjectRisk,
    required String overallRiskLevel,
    required double gpaEstimate,
    required List<String> suggestions,
    required bool allowDirectStep2,
  }) async {
    final semesterDocId = semesterDocumentId(
      classLevel: classLevel,
      semester: semester,
    );
    final ref = academicProgressDoc(uid, semesterDocId);
    final existing = await ref.get();
    final data = existing.data();
    final normalizedSubjects = _normalizeSubjectsList(subjects);

    if ((data?['step2_completed'] as bool?) == true) {
      throw StateError('Predictions already completed for this semester.');
    }

    if ((data?['step1_completed'] as bool?) == true) {
      throw StateError('Step 1 has already been completed for this semester.');
    }

    final now = DateTime.now().toIso8601String();
    await ref.set({
      ..._ownerFields(uid),
      'course': course,
      'semester_id': semesterDocId,
      'selected_course': course,
      'selected_class': classLevel,
      'selected_semester': semester,
      'classLevel': classLevel,
      'semester': semester,
      'subjects': normalizedSubjects,
      'step1_completed': true,
      'step2_completed': data?['step2_completed'] == true,
      'classTestCompleted': true,
      'finalMarksCompleted': data?['step2_completed'] == true,
      'allow_direct_step2': allowDirectStep2,
      'status': 'step2_pending',
      'createdAt': data?['createdAt'] ?? now,
      'updatedAt': now,
      'step1_data': {
        'subject_marks': subjectMarks,
        'percentages': subjectPercentages,
        'subject_risk': subjectRisk,
        'performance': _buildPerformanceSummary(
          subjectPercentages,
          gpaEstimate,
        ),
        'prediction_result': overallRiskLevel,
        'kt_risk_status': overallRiskLevel == 'High Risk (KT)',
        'suggestions': suggestions,
        'timestamp': now,
      },
    }, SetOptions(merge: true));

    await _runNonBlockingPredictionWrite(
      label: 'prediction history step1',
      action: () => _upsertPredictionHistory(
        uid: uid,
        historyId: '${semesterDocId}_step1',
        course: course,
        classLevel: classLevel,
        semesterId: semesterDocId,
        semester: semester,
        predictionType: 'step1',
        result: overallRiskLevel,
        timestamp: now,
      ),
    );

    await _runNonBlockingPredictionWrite(
      label: 'prediction notification step1',
      action: () => _upsertNotificationForStep(
        uid: uid,
        course: course,
        classLevel: classLevel,
        semesterId: semesterDocId,
        semester: semester,
        step: 'step1',
        result: overallRiskLevel,
        stepCompleted: true,
      ),
    );

    await _runNonBlockingPredictionWrite(
      label: 'prediction mirrors step1',
      action: () => _upsertPredictionDocuments(
        uid: uid,
        predictionId: '${uid}_${semesterDocId}_class_test',
        predictionType: 'class_test',
        predictionSource: 'semester_prediction',
        course: course,
        classLevel: classLevel,
        semester: semester,
        semesterId: semesterDocId,
        subjects: normalizedSubjects,
        subjectMarks: subjectMarks,
        subjectPercentages: subjectPercentages,
        subjectRisk: subjectRisk,
        overallRiskLevel: overallRiskLevel,
        gpaEstimate: gpaEstimate,
        suggestions: suggestions,
        directStep2: false,
        classTestCompleted: true,
        finalMarksCompleted: data?['step2_completed'] == true,
        status: 'step2_pending',
        createdAt: now,
      ),
    );

    try {
      await _storePredictionPerformanceSnapshot(
        uid: uid,
        course: course,
        classLevel: classLevel,
        semester: semester,
        semesterId: semesterDocId,
        timestamp: now,
      );
    } catch (e) {
      debugPrint('History snapshot write failed: $e');
      // History snapshot writes are best-effort and should not block saves.
    }

    try {
      await syncSmartNotificationsForUser(uid);
    } catch (e) {
      debugPrint('Smart notifications sync failed: $e');
      // Smart notifications are best-effort and should not block writes.
    }
  }

  Future<void> saveStep2Prediction({
    required String uid,
    required String course,
    required String classLevel,
    required int semester,
    required List<String> subjects,
    required Map<String, Map<String, double>> subjectMarks,
    required Map<String, double> subjectPercentages,
    required Map<String, String> subjectRisk,
    required String overallRiskLevel,
    required double gpaEstimate,
    required List<String> suggestions,
    required bool directStep2,
  }) async {
    final semesterDocId = semesterDocumentId(
      classLevel: classLevel,
      semester: semester,
    );
    final ref = academicProgressDoc(uid, semesterDocId);
    final existing = await ref.get();
    final data = existing.data() ?? <String, dynamic>{};
    final step1Completed = data['step1_completed'] == true;
    final step2Completed = data['step2_completed'] == true;
    final allowDirectStep2 = directStep2 || data['allow_direct_step2'] == true;
    final normalizedSubjects = _normalizeSubjectsList(
      subjects,
      fallback: _normalizeSubjectsList(data['subjects']),
    );

    if (step2Completed) {
      throw StateError('Step 2 has already been completed for this semester.');
    }

    if (!step1Completed && !allowDirectStep2) {
      throw StateError(
        'Step 2 is not allowed before Step 1 for this semester.',
      );
    }

    final now = DateTime.now().toIso8601String();
    final academicProgressUpdate = {
      ..._ownerFields(uid),
      'course': course,
      'semester_id': semesterDocId,
      'selected_course': course,
      'selected_class': classLevel,
      'selected_semester': semester,
      'classLevel': classLevel,
      'semester': semester,
      'subjects': normalizedSubjects,
      'step1_completed': step1Completed,
      'step2_completed': true,
      'classTestCompleted': step1Completed,
      'finalMarksCompleted': true,
      'allow_direct_step2': allowDirectStep2,
      'status': 'completed',
      'createdAt': data['createdAt'] ?? now,
      'updatedAt': now,
      'step2_data': {
        'subject_marks': subjectMarks,
        'percentages': subjectPercentages,
        'subject_risk': subjectRisk,
        'performance': _buildPerformanceSummary(
          subjectPercentages,
          gpaEstimate,
        ),
        'prediction_result': overallRiskLevel,
        'kt_risk_status': overallRiskLevel == 'High Risk (KT)',
        'suggestions': suggestions,
        'timestamp': now,
        'direct_step2': directStep2,
      },
    };
    final predictionId = '${uid}_${semesterDocId}_final_marks';
    final predictionRecord = _buildPredictionRecordData(
      uid: uid,
      predictionId: predictionId,
      predictionType: 'final_marks',
      predictionSource: 'semester_prediction',
      course: course,
      classLevel: classLevel,
      semester: semester,
      semesterId: semesterDocId,
      subjects: normalizedSubjects,
      subjectMarks: subjectMarks,
      subjectPercentages: subjectPercentages,
      subjectRisk: subjectRisk,
      overallRiskLevel: overallRiskLevel,
      gpaEstimate: gpaEstimate,
      suggestions: suggestions,
      directStep2: directStep2,
      classTestCompleted: step1Completed,
      finalMarksCompleted: true,
      status: 'completed',
      createdAt: now,
    );

    final batch = _db.batch();
    batch.set(ref, academicProgressUpdate, SetOptions(merge: true));
    batch.set(
      userPredictionsRef(uid).doc(predictionId),
      predictionRecord,
      SetOptions(merge: true),
    );

    if (step1Completed) {
      batch.set(
        userPredictionsRef(uid).doc('${uid}_${semesterDocId}_class_test'),
        _buildPredictionCompletionFlagRecord(
          uid: uid,
          semesterId: semesterDocId,
          classLevel: classLevel,
          semester: semester,
          classTestCompleted: true,
          finalMarksCompleted: true,
          timestamp: now,
        ),
        SetOptions(merge: true),
      );
    }

    await batch.commit();

    unawaited(
      _runStep2PostSaveSync(
        uid: uid,
        course: course,
        classLevel: classLevel,
        semester: semester,
        semesterDocId: semesterDocId,
        overallRiskLevel: overallRiskLevel,
        timestamp: now,
        predictionId: predictionId,
        predictionRecord: predictionRecord,
        step1Completed: step1Completed,
      ),
    );
  }

  Future<void> _storePredictionPerformanceSnapshot({
    required String uid,
    required String course,
    required String classLevel,
    required int semester,
    required String semesterId,
    required String timestamp,
  }) async {
    final assessmentSnapshot = await userAssessmentsQuery(uid).get();
    final progressSnapshot = await academicProgressRef(uid).get();
    final predictionSnapshot = await userPredictionsRef(uid).get();

    final dashboardData = PerformanceAnalyticsService.buildDashboardData(
      assessmentRecords: assessmentSnapshot.docs
          .map((doc) => {...doc.data(), 'id': doc.id})
          .toList(),
      academicProgressRecords: progressSnapshot.docs
          .map((doc) => {...doc.data(), 'id': doc.id})
          .toList(),
      currentClassLevel: classLevel,
      benchmarkRecords: const <Map<String, dynamic>>[],
      predictionRecords: predictionSnapshot.docs
          .map((doc) => {...doc.data(), 'id': doc.id})
          .toList(),
    );
    final snapshotData = PerformanceAnalyticsService.serializeDashboardData(
      dashboardData,
    );
    final targetRow = dashboardData.semesterSummaryRows.firstWhere(
      (row) => row.classLevel == classLevel && row.semester == semester,
      orElse: () => SemesterSummaryRow(
        classLevel: classLevel,
        classLabel: AcademicCatalog.classLevelLabel(classLevel),
        semester: semester,
        predictedPercentage: 0.0,
        classTestPredictionScore: 0.0,
        estimatedGpa: 0.0,
        predictionResult: 'Pending',
        assessmentScores: const <double>[],
        improvementSuggestion: '',
        hasData: false,
      ),
    );

    await predictionHistoryRef(uid).doc(semesterId).set({
      'historyType': 'prediction_performance',
      ..._ownerFields(uid),
      'course': course,
      'classLevel': classLevel,
      'semester': semester,
      'semesterId': semesterId,
      'predictionType': 'semester_performance',
      'classTestPrediction': dashboardData.classTestPrediction.hasData
          ? dashboardData.classTestPrediction.value
          : null,
      'finalMarksPrediction': dashboardData.finalMarksPrediction.hasData
          ? dashboardData.finalMarksPrediction.value
          : null,
      'chartData': {
        'assessmentTrend': snapshotData['assessmentTrend'],
        'semesterTrend': snapshotData['semesterTrend'],
        'semesterSummaryRows': snapshotData['semesterSummaryRows'],
      },
      'strongAreas': dashboardData.areaAnalysis.strongAreas,
      'weakAreas': dashboardData.areaAnalysis.weakAreas,
      'suggestions': targetRow.improvementSuggestion.isEmpty
          ? const <String>[]
          : <String>[targetRow.improvementSuggestion],
      'summary': {
        'predictedScore': targetRow.predictedPercentage,
        'classTestPrediction': targetRow.classTestPredictionScore,
        'finalMarksPrediction': dashboardData.finalMarksPrediction.value,
        'predictionResult': targetRow.predictionResult,
        'estimatedGpa': targetRow.estimatedGpa,
      },
      'performanceSnapshot': snapshotData,
      'timestamp': timestamp,
      'updatedAt': timestamp,
    }, SetOptions(merge: true));
  }

  Future<void> _upsertPredictionHistory({
    required String uid,
    required String historyId,
    required String course,
    required String classLevel,
    required String semesterId,
    required int semester,
    required String predictionType,
    required String result,
    required String timestamp,
  }) {
    return predictionHistoryRef(uid).doc(historyId).set({
      ..._ownerFields(uid),
      'course': course,
      'classLevel': classLevel,
      'semesterId': semesterId,
      'semester': semester,
      'predictionType': predictionType,
      'result': result,
      'timestamp': timestamp,
    }, SetOptions(merge: true));
  }

  Future<void> _upsertPredictionDocuments({
    required String uid,
    required String predictionId,
    required String predictionType,
    required String predictionSource,
    required String course,
    required String classLevel,
    required int semester,
    required String semesterId,
    required List<String> subjects,
    required Map<String, Map<String, double>> subjectMarks,
    required Map<String, double> subjectPercentages,
    required Map<String, String> subjectRisk,
    required String overallRiskLevel,
    required double gpaEstimate,
    required List<String> suggestions,
    required bool directStep2,
    required bool classTestCompleted,
    required bool finalMarksCompleted,
    required String status,
    required String createdAt,
  }) async {
    final predictionRecord = _buildPredictionRecordData(
      uid: uid,
      predictionId: predictionId,
      predictionType: predictionType,
      predictionSource: predictionSource,
      course: course,
      classLevel: classLevel,
      semester: semester,
      semesterId: semesterId,
      subjects: subjects,
      subjectMarks: subjectMarks,
      subjectPercentages: subjectPercentages,
      subjectRisk: subjectRisk,
      overallRiskLevel: overallRiskLevel,
      gpaEstimate: gpaEstimate,
      suggestions: suggestions,
      directStep2: directStep2,
      classTestCompleted: classTestCompleted,
      finalMarksCompleted: finalMarksCompleted,
      status: status,
      createdAt: createdAt,
    );

    await userPredictionsRef(
      uid,
    ).doc(predictionId).set(predictionRecord, SetOptions(merge: true));
    await _runNonBlockingPredictionWrite(
      label: 'global predictions mirror',
      action: () => predictionsRef()
          .doc(predictionId)
          .set(predictionRecord, SetOptions(merge: true)),
    );
  }

  Map<String, dynamic> _buildPredictionRecordData({
    required String uid,
    required String predictionId,
    required String predictionType,
    required String predictionSource,
    required String course,
    required String classLevel,
    required int semester,
    required String semesterId,
    required List<String> subjects,
    required Map<String, Map<String, double>> subjectMarks,
    required Map<String, double> subjectPercentages,
    required Map<String, String> subjectRisk,
    required String overallRiskLevel,
    required double gpaEstimate,
    required List<String> suggestions,
    required bool directStep2,
    required bool classTestCompleted,
    required bool finalMarksCompleted,
    required String status,
    required String createdAt,
  }) {
    final normalizedSubjects = _normalizeSubjectsList(subjects);
    final performance = _buildPerformanceSummary(
      subjectPercentages,
      gpaEstimate,
    );
    final marksObtained = _extractMarksByKey(subjectMarks, key: 'obtained');
    final totalMarks = _extractMarksByKey(subjectMarks, key: 'total');
    final predictionAreas = _derivePredictionAreas(
      subjectRisk: subjectRisk,
      subjectPercentages: subjectPercentages,
    );

    return {
      'predictionId': predictionId,
      ..._ownerFields(uid, includeStudentId: true),
      'course': course,
      'predictionType': predictionType,
      'source': predictionSource,
      'classLevel': classLevel,
      'semester': semester,
      'semesterId': semesterId,
      'timestamp': createdAt,
      'subject': normalizedSubjects,
      'subjects': normalizedSubjects,
      'marksObtained': marksObtained,
      'totalMarks': totalMarks,
      'subjectMarks': subjectMarks,
      'subjectPercentages': subjectPercentages,
      'subjectRisk': subjectRisk,
      'predictedPercentage': performance['average_percentage'],
      'predictionResult': overallRiskLevel,
      'predictionBand': overallRiskLevel,
      'classTestCompleted': classTestCompleted,
      'finalMarksCompleted': finalMarksCompleted,
      'classTestPrediction': predictionType == 'class_test'
          ? performance['average_percentage']
          : null,
      'finalMarksPrediction': predictionType == 'final_marks'
          ? performance['average_percentage']
          : null,
      'weakAreas': predictionAreas.weakAreas,
      'strongAreas': predictionAreas.strongAreas,
      'improvementAreas': predictionAreas.improvementAreas,
      'gpaEstimate': performance['gpa'],
      'performanceMetrics': {
        'averagePercentage': performance['average_percentage'],
        'gpa': performance['gpa'],
        'grade': performance['grade'],
        'subjectRisk': subjectRisk,
        'suggestions': suggestions,
      },
      'suggestions': suggestions,
      'directStep2': directStep2,
      'status': status,
      'createdAt': createdAt,
      'updatedAt': createdAt,
    };
  }

  Map<String, dynamic> _buildPredictionCompletionFlagRecord({
    required String uid,
    required String semesterId,
    required String classLevel,
    required int semester,
    required bool classTestCompleted,
    required bool finalMarksCompleted,
    required String timestamp,
  }) {
    return {
      ..._ownerFields(uid, includeStudentId: true),
      'source': 'semester_prediction',
      'classLevel': classLevel,
      'semester': semester,
      'semesterId': semesterId,
      'classTestCompleted': classTestCompleted,
      'finalMarksCompleted': finalMarksCompleted,
      'updatedAt': timestamp,
    };
  }

  Future<void> _runStep2PostSaveSync({
    required String uid,
    required String course,
    required String classLevel,
    required int semester,
    required String semesterDocId,
    required String overallRiskLevel,
    required String timestamp,
    required String predictionId,
    required Map<String, dynamic> predictionRecord,
    required bool step1Completed,
  }) async {
    try {
      await _runNonBlockingPredictionWrite(
        label: 'prediction history step2',
        action: () => _upsertPredictionHistory(
          uid: uid,
          historyId: '${semesterDocId}_step2',
          course: course,
          classLevel: classLevel,
          semesterId: semesterDocId,
          semester: semester,
          predictionType: 'step2',
          result: overallRiskLevel,
          timestamp: timestamp,
        ),
      );

      await _runNonBlockingPredictionWrite(
        label: 'prediction notification step2',
        action: () => _upsertNotificationForStep(
          uid: uid,
          course: course,
          classLevel: classLevel,
          semesterId: semesterDocId,
          semester: semester,
          step: 'step2',
          result: overallRiskLevel,
          stepCompleted: true,
        ),
      );

      await _runNonBlockingPredictionWrite(
        label: 'prediction mirrors step2',
        action: () => predictionsRef()
            .doc(predictionId)
            .set(predictionRecord, SetOptions(merge: true)),
      );

      if (step1Completed) {
        await _runNonBlockingPredictionWrite(
          label: 'global prediction completion mirror',
          action: () => predictionsRef()
              .doc('${uid}_${semesterDocId}_class_test')
              .set(
                _buildPredictionCompletionFlagRecord(
                  uid: uid,
                  semesterId: semesterDocId,
                  classLevel: classLevel,
                  semester: semester,
                  classTestCompleted: true,
                  finalMarksCompleted: true,
                  timestamp: timestamp,
                ),
                SetOptions(merge: true),
              ),
        );
      }

      try {
        await _storePredictionPerformanceSnapshot(
          uid: uid,
          course: course,
          classLevel: classLevel,
          semester: semester,
          semesterId: semesterDocId,
          timestamp: timestamp,
        );
      } catch (e) {
        debugPrint('History snapshot write failed: $e');
        // History snapshot writes are best-effort and should not block saves.
      }

      try {
        await syncSmartNotificationsForUser(uid);
      } catch (e) {
        debugPrint('Smart notifications sync failed: $e');
        // Smart notifications are best-effort and should not block writes.
      }
    } catch (e) {
      debugPrint('Background step2 sync skipped: $e');
    }
  }

  Future<void> _runNonBlockingPredictionWrite({
    required String label,
    required Future<void> Function() action,
  }) async {
    try {
      await action();
    } on FirebaseException catch (e) {
      if (_isNonBlockingPredictionWriteError(e)) {
        debugPrint(
          'Non-blocking prediction write skipped for $label: ${e.code} ${e.message}',
        );
        return;
      }
      rethrow;
    }
  }

  bool _isNonBlockingPredictionWriteError(FirebaseException e) {
    return e.code == 'permission-denied' ||
        e.code == 'unavailable' ||
        e.code == 'deadline-exceeded';
  }

  Map<String, double> _extractMarksByKey(
    Map<String, Map<String, double>> subjectMarks, {
    required String key,
  }) {
    final extracted = <String, double>{};
    subjectMarks.forEach((subject, marks) {
      extracted[subject] = (marks[key] ?? 0).toDouble();
    });
    return extracted;
  }

  _PredictionAreas _derivePredictionAreas({
    required Map<String, String> subjectRisk,
    required Map<String, double> subjectPercentages,
  }) {
    final strongAreas = <String>[];
    final weakAreas = <String>[];
    final improvementAreas = <String>[];

    final allSubjects = {
      ...subjectRisk.keys,
      ...subjectPercentages.keys,
    }.toList()..sort();

    for (final subject in allSubjects) {
      final normalizedRisk = subjectRisk[subject]?.toLowerCase() ?? '';
      final score = subjectPercentages[subject] ?? 0.0;
      if (normalizedRisk.contains('strong') || score >= 75) {
        strongAreas.add(subject);
        continue;
      }
      if (normalizedRisk.contains('high') ||
          normalizedRisk.contains('need') ||
          score < 60) {
        weakAreas.add(subject);
        continue;
      }
      improvementAreas.add(subject);
    }

    return _PredictionAreas(
      strongAreas: strongAreas,
      weakAreas: weakAreas,
      improvementAreas: improvementAreas,
    );
  }

  Map<String, dynamic> _buildPredictionRecord({
    required String uid,
    required String predictionId,
    required Map<String, dynamic> prediction,
    required Map<String, dynamic> performanceMetrics,
    required String status,
    required String createdAt,
    String? course,
    String? classLevel,
    List<String>? subjects,
    String? semesterId,
    int? semester,
    String? assessmentId,
    String? assessmentType,
  }) {
    final predictionType =
        prediction['predictionType']?.toString() ?? 'unspecified';
    return {
      'predictionId': predictionId,
      ..._ownerFields(uid, includeStudentId: true),
      'course': course,
      'classLevel': classLevel,
      'subjects': subjects,
      'predictionType': predictionType,
      'source': 'assessment_submission',
      'semesterId': semesterId,
      'semester': semester,
      'assessmentId': assessmentId,
      'assessmentType': assessmentType,
      'predictedPercentage':
          (prediction['predictedPercentage'] as num?)?.toDouble() ?? 0.0,
      'predictionBand': prediction['predictionBand'],
      'classTestPrediction': predictionType == 'class_test' ? prediction : null,
      'finalMarksPrediction': predictionType == 'final_marks'
          ? prediction
          : null,
      'confidenceScore':
          (prediction['confidenceScore'] as num?)?.toDouble() ?? 0.0,
      'rationale': prediction['rationale'],
      'basedOn': prediction['basedOn'],
      'performanceMetrics': performanceMetrics,
      'status': status,
      'timestamp': createdAt,
      'createdAt': createdAt,
      'updatedAt': createdAt,
    };
  }

  Future<void> _upsertNotificationForStep({
    required String uid,
    required String course,
    required String classLevel,
    required String semesterId,
    required int semester,
    required String step,
    required String result,
    required bool stepCompleted,
  }) async {
    final now = DateTime.now().toIso8601String();
    final notificationId = '${semesterId}_$step';
    final isKtRisk = result == 'High Risk (KT)';
    final title = isKtRisk
        ? 'KT risk detected'
        : result == 'Strong'
        ? 'Strong semester performance'
        : stepCompleted
        ? 'Prediction completed'
        : 'Prediction pending';
    final message = isKtRisk
        ? 'Semester $semester has KT risk. Review weak subjects and plan recovery.'
        : result == 'Strong'
        ? 'Semester $semester shows strong performance. Keep the momentum going.'
        : stepCompleted
        ? 'Semester $semester $step prediction is saved successfully.'
        : 'Semester $semester still has incomplete prediction steps.';

    await userNotificationsRef(uid).doc(notificationId).set({
      ..._ownerFields(uid),
      'course': course,
      'classLevel': classLevel,
      'semesterId': semesterId,
      'semester': semester,
      'step': step,
      'title': title,
      'message': message,
      'type': isKtRisk
          ? 'kt_risk'
          : result == 'Strong'
          ? 'good_performance'
          : 'progress',
      'createdAt': now,
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  Future<void> deleteAcademicProgressCascade({
    required String uid,
    required String semesterId,
  }) async {
    final batch = _db.batch();
    batch.delete(academicProgressDoc(uid, semesterId));
    batch.delete(predictionHistoryRef(uid).doc(semesterId));
    batch.delete(predictionHistoryRef(uid).doc('${semesterId}_step1'));
    batch.delete(predictionHistoryRef(uid).doc('${semesterId}_step2'));
    batch.delete(userNotificationsRef(uid).doc('${semesterId}_step1'));
    batch.delete(userNotificationsRef(uid).doc('${semesterId}_step2'));
    batch.delete(
      userPredictionsRef(uid).doc('${uid}_${semesterId}_class_test'),
    );
    batch.delete(
      userPredictionsRef(uid).doc('${uid}_${semesterId}_final_marks'),
    );
    batch.delete(predictionsRef().doc('${uid}_${semesterId}_class_test'));
    batch.delete(predictionsRef().doc('${uid}_${semesterId}_final_marks'));
    await batch.commit();
  }

  Future<void> deleteAssessmentCascade({
    required String uid,
    required String assessmentId,
  }) async {
    final batch = _db.batch();
    batch.delete(assessmentsRef().doc(assessmentId));
    batch.delete(assessmentResultsRef().doc(assessmentId));
    batch.delete(userResultsRef(uid).doc(assessmentId));
    batch.delete(assessmentHistoryRef(uid).doc(assessmentId));
    batch.delete(userPredictionsRef(uid).doc('${assessmentId}_class_test'));
    batch.delete(userPredictionsRef(uid).doc('${assessmentId}_final_marks'));
    await batch.commit();
  }

  Map<String, dynamic> _buildPerformanceSummary(
    Map<String, double> percentages,
    double gpaEstimate,
  ) {
    final percentage = AcademicMetricsService.averagePercentage(
      percentages.values,
    );
    return {
      'average_percentage': percentage,
      'gpa': gpaEstimate > 0
          ? gpaEstimate
          : AcademicMetricsService.percentageToGpa(percentage),
      'grade': AcademicMetricsService.gradeFromPercentage(percentage),
    };
  }

  Future<Map<String, dynamic>> buildConsolidatedAcademicReport({
    required String userId,
    String? semesterId,
    String? classLevel,
  }) async {
    final progressSnap = await academicProgressRef(userId).get();
    final assessmentSnap = await userAssessmentsQuery(userId).get();
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      classLevel,
    );

    final progressDocs = progressSnap.docs
        .where((doc) {
          final data = doc.data();
          final recordClass = AcademicCatalog.normalizeClassLevel(
            data['selected_class']?.toString(),
          );
          final matchesSemester =
              semesterId == null || doc.id == semesterId.trim();
          final matchesClass =
              normalizedClassLevel == null ||
              recordClass == normalizedClassLevel;
          return matchesSemester && matchesClass;
        })
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();

    final performanceDocs = progressDocs.map((doc) {
      final step2 = doc['step2_data'] as Map<String, dynamic>?;
      final step1 = doc['step1_data'] as Map<String, dynamic>?;
      final source = step2 ?? step1 ?? const <String, dynamic>{};
      final performance =
          (source['performance'] as Map<String, dynamic>?) ??
          const <String, dynamic>{};
      return {
        'semesterId': doc['semester_id'] ?? doc['id'],
        'selectedSemester': doc['selected_semester'],
        'step': step2 != null
            ? 'step2'
            : step1 != null
            ? 'step1'
            : 'pending',
        'percentage': performance['average_percentage'],
        'gpa': performance['gpa'],
        'grade': performance['grade'],
        'result': source['prediction_result'],
        'timestamp': source['timestamp'],
      };
    }).toList();

    final assessmentDocs = assessmentSnap.docs
        .where((doc) {
          final data = doc.data();
          final recordClass = AcademicCatalog.normalizeClassLevel(
            data['classLevel']?.toString(),
          );
          final matchesClass =
              normalizedClassLevel == null ||
              recordClass == normalizedClassLevel;
          if (semesterId == null || semesterId.trim().isEmpty) {
            return matchesClass;
          }
          return matchesClass &&
              data['semesterId']?.toString() == semesterId.trim();
        })
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();

    return {
      'userId': userId,
      'semesterId': semesterId,
      'classLevel': normalizedClassLevel,
      'generatedAt': DateTime.now().toIso8601String(),
      'academicProgress': progressDocs,
      'performance': performanceDocs,
      'assessmentResults': assessmentDocs,
    };
  }

  Future<Map<String, int>> migrateLegacyDataForUser(
    String uid, {
    bool overwrite = false,
  }) async {
    return {
      'migratedAssessments': 0,
      'skippedAssessments': 0,
      'migratedPredictions': 0,
      'skippedPredictions': 0,
    };
  }

  Future<Map<String, Map<String, int>>> migrateLegacyDataForAllUsers({
    bool overwrite = false,
  }) async {
    return <String, Map<String, int>>{};
  }

  Future<List<Question>> _fetchQuestionsFromCollections({
    required String normalizedCourse,
    String? normalizedClassLevel,
    required int desiredCount,
    required bool restrictToBasic,
    List<String> weakSubjects = const <String>[],
    List<String> averageSubjects = const <String>[],
    List<String> strongSubjects = const <String>[],
  }) async {
    final questions = <Question>[];
    final uniqueIds = <String>{};

    Future<void> appendSnapshot(
      QuerySnapshot<Map<String, dynamic>> snapshot,
    ) async {
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final question = Question.fromMap({
          ...data,
          'id': data['id']?.toString() ?? doc.id,
        });
        if (!question.isActive || !question.isUsable) {
          continue;
        }
        final questionCourse =
            AcademicCatalog.normalizeCourse(question.course) ?? question.course;
        if (questionCourse != normalizedCourse) {
          continue;
        }
        if (restrictToBasic &&
            !AssessmentDefaults.isBasicDifficulty(question.difficulty)) {
          continue;
        }
        if (!restrictToBasic &&
            AssessmentDefaults.isBasicDifficulty(question.difficulty)) {
          continue;
        }
        if (uniqueIds.add(question.id)) {
          questions.add(question);
        }
      }
    }

    Future<void> appendQuery(
      Future<QuerySnapshot<Map<String, dynamic>>> Function() loader,
    ) async {
      try {
        final snapshot = await loader();
        await appendSnapshot(snapshot);
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' &&
            e.code != 'unavailable' &&
            e.code != 'deadline-exceeded' &&
            e.code != 'failed-precondition' &&
            e.code != 'invalid-argument') {
          rethrow;
        }
      }
    }

    Future<void> appendSubjectQuery({
      required String collectionType,
      required List<String> subjects,
      required bool scopedToClass,
    }) async {
      final normalizedSubjects = _normalizeSubjectsList(
        subjects,
      ).take(10).toList();
      if (normalizedSubjects.isEmpty) {
        return;
      }

      await appendQuery(() {
        Query<Map<String, dynamic>> query = collectionType == 'legacy'
            ? legacyQuestionsRef().where('course', isEqualTo: normalizedCourse)
            : assessmentQuestionsRef().where(
                'course',
                isEqualTo: normalizedCourse,
              );
        if (scopedToClass && normalizedClassLevel != null) {
          query = query.where('classLevel', isEqualTo: normalizedClassLevel);
        }
        return query
            .where('subject', whereIn: normalizedSubjects)
            .get(const GetOptions(source: Source.serverAndCache));
      });
    }

    if (normalizedClassLevel != null) {
      await appendSubjectQuery(
        collectionType: 'primary',
        subjects: weakSubjects,
        scopedToClass: true,
      );
      await appendSubjectQuery(
        collectionType: 'primary',
        subjects: averageSubjects,
        scopedToClass: true,
      );
      await appendSubjectQuery(
        collectionType: 'primary',
        subjects: strongSubjects,
        scopedToClass: true,
      );
      await appendQuery(
        () => assessmentQuestionsRef()
            .where('course', isEqualTo: normalizedCourse)
            .where('classLevel', isEqualTo: normalizedClassLevel)
            .get(const GetOptions(source: Source.serverAndCache)),
      );
    }

    if (questions.length < desiredCount) {
      await appendSubjectQuery(
        collectionType: 'primary',
        subjects: weakSubjects,
        scopedToClass: false,
      );
      await appendSubjectQuery(
        collectionType: 'primary',
        subjects: averageSubjects,
        scopedToClass: false,
      );
      await appendSubjectQuery(
        collectionType: 'primary',
        subjects: strongSubjects,
        scopedToClass: false,
      );
      await appendQuery(
        () => assessmentQuestionsRef()
            .where('course', isEqualTo: normalizedCourse)
            .get(const GetOptions(source: Source.serverAndCache)),
      );
    }

    if (questions.length < desiredCount) {
      await appendSubjectQuery(
        collectionType: 'legacy',
        subjects: weakSubjects,
        scopedToClass: normalizedClassLevel != null,
      );
      await appendQuery(
        () => legacyQuestionsRef()
            .where('course', isEqualTo: normalizedCourse)
            .get(const GetOptions(source: Source.serverAndCache)),
      );
    }

    return questions;
  }

  List<Question> _mergeQuestionCandidates(
    List<Question> primary,
    List<Question> secondary,
  ) {
    final merged = <Question>[];
    final seenIds = <String>{};

    for (final question in [...primary, ...secondary]) {
      if (question.isUsable && seenIds.add(question.id)) {
        merged.add(question);
      }
    }

    return merged;
  }

  List<Question> _selectAssessmentQuestions({
    required List<Question> candidates,
    required int desiredCount,
    required List<String> focusAreas,
    required List<String> preferredSubjects,
    required List<String> preferredDifficulties,
    required List<String> analysisTags,
    required Set<String> avoidQuestionIds,
    required bool prioritizeWeakAreas,
    required _QuestionSelectionProfile selectionProfile,
  }) {
    if (candidates.isEmpty) {
      return const <Question>[];
    }

    final subjectTerms = _stringSet(preferredSubjects);
    final focusTerms = _stringSet(focusAreas);
    final difficultyTerms = _stringSet(preferredDifficulties);
    final analysisTerms = _stringSet(analysisTags);
    final weakTerms = selectionProfile.weakTermSet;
    final averageTerms = selectionProfile.averageTermSet;
    final strongTerms = selectionProfile.strongTermSet;
    final random = math.Random(DateTime.now().microsecondsSinceEpoch);

    final rankedCandidates =
        candidates.map((question) {
          final isAvoided = avoidQuestionIds.contains(question.id);
          final matchesFocus = _matchesQuestionTerms(question, focusTerms);
          final matchesSubject = _matchesQuestionTerms(question, subjectTerms);
          final matchesDifficulty = difficultyTerms.contains(
            question.difficulty.toLowerCase(),
          );
          final matchesAnalysis = _matchesQuestionTerms(
            question,
            analysisTerms,
          );
          final performanceLevel = _normalizePerformanceLevel(
            question.performanceLevel,
          );
          final matchesWeak =
              _matchesQuestionTerms(question, weakTerms) ||
              performanceLevel == 'weak' ||
              question.isWeakAreaFocused;
          final matchesAverage =
              _matchesQuestionTerms(question, averageTerms) ||
              performanceLevel == 'average';
          final matchesStrong =
              _matchesQuestionTerms(question, strongTerms) ||
              performanceLevel == 'strong';

          var score = 0;
          if (matchesWeak) {
            score += prioritizeWeakAreas ? 120 : 72;
          }
          if (matchesAverage) {
            score += 38;
          }
          if (matchesStrong) {
            score += 28;
          }
          if (matchesFocus) {
            score += prioritizeWeakAreas ? 90 : 54;
          }
          if (matchesSubject) {
            score += 42;
          }
          if (matchesDifficulty) {
            score += 18;
          }
          if (matchesAnalysis) {
            score += 16;
          }
          if (question.isWeakAreaFocused) {
            score += 24;
          }
          score += random.nextInt(3);
          if (isAvoided) {
            score -= 180;
          }

          var bucket = 'general';
          if (matchesWeak) {
            bucket = 'weak';
          } else if (matchesAverage) {
            bucket = 'average';
          } else if (matchesStrong) {
            bucket = 'strong';
          }

          return _RankedQuestion(
            question: question,
            score: score,
            bucket: bucket,
            matchesFocus: matchesFocus,
            matchesSubject: matchesSubject,
            shuffleKey: random.nextInt(1 << 20),
          );
        }).toList()..sort((a, b) {
          final scoreCompare = b.score.compareTo(a.score);
          if (scoreCompare != 0) {
            return scoreCompare;
          }
          final shuffleCompare = a.shuffleKey.compareTo(b.shuffleKey);
          if (shuffleCompare != 0) {
            return shuffleCompare;
          }
          return a.question.id.compareTo(b.question.id);
        });

    final weakTarget = math.max(1, (desiredCount * 0.6).round());
    final averageTarget = math.max(1, (desiredCount * 0.2).round());
    final strongTarget = math.max(0, desiredCount - weakTarget - averageTarget);
    final selected = <Question>[];
    final selectedIds = <String>{};
    final usedTopics = <String, int>{};

    void appendRankedQuestions(List<_RankedQuestion> ranked, int targetCount) {
      var added = 0;
      for (final candidate in ranked) {
        if (selected.length >= desiredCount || added >= targetCount) {
          break;
        }
        final question = candidate.question;
        if (!selectedIds.add(question.id)) {
          continue;
        }
        final diversityKey =
            question.topic?.trim().toLowerCase() ??
            question.subject?.trim().toLowerCase() ??
            question.category.trim().toLowerCase();
        final topicUsage = usedTopics[diversityKey] ?? 0;
        final isHighPriority =
            candidate.matchesFocus || candidate.matchesSubject;
        if (!isHighPriority && topicUsage >= 2) {
          selectedIds.remove(question.id);
          continue;
        }

        selected.add(question);
        usedTopics[diversityKey] = topicUsage + 1;
        added++;
      }
    }

    appendRankedQuestions(
      rankedCandidates.where((item) => item.bucket == 'weak').toList(),
      weakTarget,
    );
    appendRankedQuestions(
      rankedCandidates.where((item) => item.bucket == 'average').toList(),
      averageTarget,
    );
    appendRankedQuestions(
      rankedCandidates.where((item) => item.bucket == 'strong').toList(),
      strongTarget,
    );
    appendRankedQuestions(rankedCandidates, desiredCount - selected.length);

    if (selected.length < desiredCount) {
      for (final question in candidates) {
        if (selected.length >= desiredCount) {
          break;
        }
        if (!selectedIds.add(question.id)) {
          continue;
        }
        selected.add(question);
      }
    }

    return selected.take(desiredCount).toList();
  }

  Set<String> _extractQuestionIdsFromRecords(
    List<Map<String, dynamic>> records,
  ) {
    final ids = <String>{};
    for (final record in records) {
      final attempted = record['questionsAttempted'];
      if (attempted is Iterable) {
        for (final value in attempted) {
          final id = value?.toString().trim() ?? '';
          if (id.isNotEmpty) {
            ids.add(id);
          }
        }
      }
      final questionReview =
          record['questionReview'] ??
          (record['responses'] as Map?)?['questionReview'];
      if (questionReview is! Iterable) {
        continue;
      }
      for (final item in questionReview) {
        if (item is! Map) {
          continue;
        }
        final id = item['questionId']?.toString().trim() ?? '';
        if (id.isNotEmpty) {
          ids.add(id);
        }
      }
    }
    return ids;
  }

  String _defaultQuestionPerformanceLevel(Question question) {
    final difficulty = question.difficulty.trim().toLowerCase();
    if (difficulty == 'basic' || difficulty == 'easy') {
      return 'weak';
    }
    if (difficulty == 'hard') {
      return 'strong';
    }
    return 'average';
  }

  bool _defaultWeakAreaFocus(Question question) {
    if (AssessmentDefaults.isBasicDifficulty(question.difficulty)) {
      return true;
    }
    final tags = <String>{
      question.category,
      question.subject ?? '',
      question.topic ?? '',
      ...question.tags,
    }.map((value) => value.toLowerCase()).toSet();
    return tags.any(
      (value) =>
          value.contains('basic') ||
          value.contains('intro') ||
          value.contains('fundamental') ||
          value.contains('foundation'),
    );
  }

  String? _normalizePerformanceLevel(String? raw) {
    final value = raw?.trim().toLowerCase();
    if (value == null || value.isEmpty) {
      return null;
    }
    if (value.contains('weak') || value.contains('needs improvement')) {
      return 'weak';
    }
    if (value.contains('strong') ||
        value.contains('excellent') ||
        value.contains('high')) {
      return 'strong';
    }
    if (value.contains('average') ||
        value.contains('moderate') ||
        value.contains('good')) {
      return 'average';
    }
    return null;
  }

  String _performanceLevelForScore(double? score) {
    final safeScore = score ?? 0;
    if (safeScore < 60) {
      return 'weak';
    }
    if (safeScore < 75) {
      return 'average';
    }
    return 'strong';
  }

  String _recommendedAssessmentTypeFromEntryPoint(String? entryPointId) {
    final normalized = entryPointId?.trim().toLowerCase();
    if (normalized == 'weak_areas') {
      return 'weak-area-based';
    }
    if (normalized == 'previous_performance' ||
        normalized == 'overall_performance' ||
        normalized == 'recent_trends') {
      return 'performance-based';
    }
    return 'recommended';
  }

  String? _firstNonEmptyString(Iterable<dynamic> values) {
    for (final value in values) {
      final normalized = value?.toString().trim();
      if (normalized?.isNotEmpty ?? false) {
        return normalized;
      }
    }
    return null;
  }

  void _appendUniqueStrings(List<String> target, Iterable<String> values) {
    final seen = target.map((item) => item.toLowerCase()).toSet();
    for (final value in values) {
      final normalized = value.trim();
      if (normalized.isEmpty) {
        continue;
      }
      if (seen.add(normalized.toLowerCase())) {
        target.add(normalized);
      }
    }
  }

  String _subjectProfileDocumentId(String subject) {
    final slug = subject
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.isEmpty ? 'general' : slug;
  }

  bool _matchesQuestionTerms(Question question, Set<String> terms) {
    if (terms.isEmpty) {
      return false;
    }
    final haystack = <String>{
      question.category,
      question.subject ?? '',
      question.topic ?? '',
      ...question.tags,
    }.map((value) => value.toLowerCase()).toSet();

    for (final term in terms) {
      if (term.isEmpty) {
        continue;
      }
      if (haystack.any(
        (value) => value.contains(term) || term.contains(value),
      )) {
        return true;
      }
    }
    return false;
  }

  List<String> _normalizeStringList(dynamic raw) {
    if (raw is! Iterable) {
      return const <String>[];
    }
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Set<String> _stringSet(Iterable<String> values) {
    return values
        .map((value) => value.toLowerCase().trim())
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  List<String> _normalizeSubjectsList(
    dynamic raw, {
    List<String> fallback = const <String>[],
  }) {
    List<String> normalize(Iterable values) {
      final seen = <String>{};
      final normalized = <String>[];
      for (final value in values) {
        final subject = value.toString().trim();
        if (subject.isEmpty || !seen.add(subject)) {
          continue;
        }
        normalized.add(subject);
      }
      return normalized;
    }

    final primary = raw is Iterable ? normalize(raw) : const <String>[];
    if (primary.isNotEmpty || fallback.isEmpty) {
      return primary;
    }
    return normalize(fallback);
  }

  int? _toInt(dynamic value) {
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '');
  }

  String? _normalizeEmail(String? raw) {
    final trimmed = raw?.trim().toLowerCase();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  String? _cleanOptionalText(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }
}

class _PredictionAreas {
  final List<String> strongAreas;
  final List<String> weakAreas;
  final List<String> improvementAreas;

  const _PredictionAreas({
    required this.strongAreas,
    required this.weakAreas,
    required this.improvementAreas,
  });
}

class _QuestionSelectionProfile {
  final List<String> weakSubjects;
  final List<String> averageSubjects;
  final List<String> strongSubjects;
  final List<String> weakTopics;
  final List<String> averageTopics;
  final List<String> strongTopics;

  const _QuestionSelectionProfile({
    required this.weakSubjects,
    required this.averageSubjects,
    required this.strongSubjects,
    required this.weakTopics,
    required this.averageTopics,
    required this.strongTopics,
  });

  Set<String> get weakTermSet => {
    ...weakSubjects.map((item) => item.toLowerCase()),
    ...weakTopics.map((item) => item.toLowerCase()),
  };

  Set<String> get averageTermSet => {
    ...averageSubjects.map((item) => item.toLowerCase()),
    ...averageTopics.map((item) => item.toLowerCase()),
  };

  Set<String> get strongTermSet => {
    ...strongSubjects.map((item) => item.toLowerCase()),
    ...strongTopics.map((item) => item.toLowerCase()),
  };
}

class _RankedQuestion {
  final Question question;
  final int score;
  final String bucket;
  final bool matchesFocus;
  final bool matchesSubject;
  final int shuffleKey;

  const _RankedQuestion({
    required this.question,
    required this.score,
    required this.bucket,
    required this.matchesFocus,
    required this.matchesSubject,
    required this.shuffleKey,
  });
}

class _PerformanceAccumulator {
  int _total = 0;
  int _count = 0;
  int _correctCount = 0;
  final Set<String> topics = <String>{};

  void add(int score, {bool isCorrect = false, String? topic}) {
    _total += score;
    _count++;
    if (isCorrect) {
      _correctCount++;
    }
    final normalizedTopic = topic?.trim() ?? '';
    if (normalizedTopic.isNotEmpty) {
      topics.add(normalizedTopic);
    }
  }

  int get count => _count;
  int get correctCount => _correctCount;
  double get averageScore => _count == 0 ? 0 : _total / _count;
}
