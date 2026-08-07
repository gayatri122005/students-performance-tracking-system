import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/assessment_launch_config.dart';
import '../models/academic_catalog.dart';
import '../models/assessment_result_model.dart';
import '../models/question_model.dart';
import '../services/assessment_prediction_service.dart';
import '../services/assessment_scoring_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../state/auth_controller.dart';
import '../theme/app_ui.dart';
import 'performance_analysis_screen.dart';

class AssessmentScreen extends StatefulWidget {
  const AssessmentScreen({super.key, this.launchConfig});

  const AssessmentScreen.initial({super.key})
    : launchConfig = const AssessmentLaunchConfig.initialBasic();

  final AssessmentLaunchConfig? launchConfig;

  @override
  State<AssessmentScreen> createState() => _AssessmentScreenState();
}

class _AssessmentScreenState extends State<AssessmentScreen> {
  static const int _baseDurationSeconds = 5 * 60;
  static const int _maxSaveAttempts = 3;

  final _auth = AuthService();
  final _firestore = FirestoreService();

  int secondsLeft = _baseDurationSeconds;
  Timer? _timer;
  StreamSubscription<fb.User?>? _authSub;
  int currentQuestionIndex = 0;
  List<Question> questions = const <Question>[];
  List<int?> userAnswers = const <int?>[];
  AssessmentResult? assessmentResult;
  bool isSaving = false;
  bool _submissionCompleted = false;
  bool _loadingAssessment = true;
  String? _assessmentError;
  String _assessmentSource = 'Loading';
  bool _usedQuestionFallback = false;
  Map<String, dynamic> _activeAcademicContext = const <String, dynamic>{};

  bool get _isInitialAssessment =>
      widget.launchConfig?.isInitialAssessment ?? false;

  @override
  void initState() {
    super.initState();
    _authSub = _auth.authStateChanges().listen(_handleAuthStateChanged);
    _initializeAssessment();
  }

  void _handleAuthStateChanged(fb.User? user) {
    if (!mounted || _submissionCompleted || user != null) {
      return;
    }
    _timer?.cancel();
    _redirectToSignIn(
      const SnackBar(
        content: Text('Your session ended. Please sign in again to continue.'),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _redirectToSignIn([SnackBar? snackBar]) {
    if (!mounted) {
      return;
    }
    _timer?.cancel();
    if (snackBar != null) {
      ScaffoldMessenger.of(context).showSnackBar(snackBar);
    }
    Navigator.of(context).pushNamedAndRemoveUntil('/signin', (route) => false);
  }

  bool _isSessionExpiredError(Object error) {
    return error is fb.FirebaseAuthException &&
        (error.code == 'not-signed-in' ||
            error.code == 'user-token-expired' ||
            error.code == 'invalid-user-token' ||
            error.code == 'user-mismatch');
  }

  SnackBar _authExpiredSnackBar([String? message]) {
    return SnackBar(
      content: Text(
        message ?? 'Your session expired. Please sign in again to continue.',
      ),
      backgroundColor: Colors.red,
    );
  }

  int _sessionDurationSeconds(int questionCount) {
    if (_isInitialAssessment) {
      return _baseDurationSeconds;
    }
    return math.max(_baseDurationSeconds, questionCount * 35);
  }

  void _startTimer() {
    if (_timer != null) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (assessmentResult != null || !mounted) {
        return;
      }
      setState(() {
        if (secondsLeft > 0) {
          secondsLeft--;
          if (secondsLeft == 60) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('1 minute remaining!'),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 2),
              ),
            );
          }
          if (secondsLeft == 0) {
            _autoSubmit();
          }
        }
      });
    });
  }

  Future<void> _initializeAssessment() async {
    _timer?.cancel();
    _timer = null;

    try {
      final canLoadAssessment = await NetworkGuardService.requireInternet(
        context,
        message: 'Internet connection is required to start an assessment.',
        dedupeKey: 'assessment_load',
      );
      if (!canLoadAssessment) {
        setState(() {
          _assessmentError =
              'Internet connection is required to start an assessment.';
          _loadingAssessment = false;
        });
        return;
      }

      final uid = _auth.currentUser?.uid;
      if (uid == null) {
        setState(() {
          _assessmentError = 'Please sign in again to continue.';
          _loadingAssessment = false;
        });
        return;
      }

      try {
        await _firestore.ensureAssessmentQuestionBankSeeded();
      } catch (e) {
        debugPrint('Question bank seeding failed: $e');
        // Best-effort seed only; loading should continue.
      }

      final academicContext = await _resolveCurrentAcademicContext(uid);
      final resolvedCourse =
          AcademicCatalog.normalizeCourse(
            academicContext['course']?.toString() ??
                widget.launchConfig?.recommendedCourse,
          ) ??
          'IT';
      final resolvedClass = AcademicCatalog.normalizeClassLevel(
        academicContext['selectedClass']?.toString() ??
            widget.launchConfig?.recommendedClassLevel,
      );
      final selectedSubjects =
          (academicContext['subjects'] as List?)?.cast<String>() ??
          const <String>[];

      final loadResult = await _firestore.fetchAssessmentQuestions(
        uid: uid,
        course: resolvedCourse,
        classLevel: resolvedClass,
        selectedSubjects: selectedSubjects,
        launchConfig: widget.launchConfig,
      );

      if (loadResult.questions.isEmpty) {
        setState(() {
          _assessmentError =
              'No basic ${AcademicCatalog.courseLabel(resolvedCourse)} assessment questions are available right now. Please retry in a moment.';
          _loadingAssessment = false;
        });
        return;
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _activeAcademicContext = {
          ...academicContext,
          'course': resolvedCourse,
          'selectedClass': resolvedClass,
        };
        _assessmentError = null;
        _assessmentSource = loadResult.source;
        _usedQuestionFallback = loadResult.usedFallback;
        _loadingAssessment = false;
        questions = loadResult.questions;
        userAnswers = List<int?>.filled(loadResult.questions.length, null);
        currentQuestionIndex = 0;
        secondsLeft = _sessionDurationSeconds(loadResult.questions.length);
      });
      _startTimer();
    } on FirebaseException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _assessmentError = e.code == 'unavailable'
            ? 'We could not fetch the latest assessment questions because the network is unavailable.'
            : e.message ?? 'Could not load assessment questions. Please retry.';
        _loadingAssessment = false;
      });
    } catch (e) {
      debugPrint('Assessment loading failed: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _assessmentError =
            'Could not load your assessment right now. Please retry.';
        _loadingAssessment = false;
      });
    }
  }

  Future<void> _autoSubmit() async {
    _timer?.cancel();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Time\'s up! Submitting...'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
    }
    await _calculateAndShowResults(autoSubmitted: true);
  }

  Future<void> _calculateAndShowResults({bool autoSubmitted = false}) async {
    if (isSaving || _submissionCompleted || questions.isEmpty) {
      return;
    }

    try {
      final user = await _auth.requireCurrentUser();
      assessmentResult = AssessmentScoringService.calculateScore(
        uid: user.uid,
        questions: questions,
        userAnswers: userAnswers,
        timeSpentSeconds:
            _sessionDurationSeconds(questions.length) - secondsLeft,
      );
    } on fb.FirebaseAuthException catch (e) {
      if (mounted) {
        _redirectToSignIn(_authExpiredSnackBar(_friendlySaveError(e)));
      }
      return;
    }

    final saved = await _saveAssessmentToFirestore();
    if (!saved || !mounted || assessmentResult == null) {
      return;
    }

    _submissionCompleted = true;
    if (autoSubmitted) {
      _timer?.cancel();
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PerformanceAnalysisScreen(
          result: assessmentResult!,
          questions: questions,
          userAnswers: userAnswers,
          isInitialAssessmentFlow: _isInitialAssessment,
        ),
      ),
    );
  }

  Future<bool> _saveAssessmentToFirestore() async {
    try {
      final canSubmit = await NetworkGuardService.requireInternet(
        context,
        message:
            'Please check your internet connection before submitting the assessment.',
        dedupeKey: 'assessment_submit',
      );
      if (!canSubmit) {
        return false;
      }

      setState(() => isSaving = true);
      final activeUser = await _auth.requireCurrentUser(
        reload: true,
        refreshToken: true,
      );
      final result = assessmentResult!;
      final uid = activeUser.uid;
      final assessmentId =
          'assessment_${result.timestamp.millisecondsSinceEpoch}';
      final academicContext = _activeAcademicContext.isNotEmpty
          ? _activeAcademicContext
          : await _resolveCurrentAcademicContext(uid);
      final semesterId = academicContext['semesterId']?.toString();
      final strongestAreas = _buildStrongestAreas(result);
      final interestInsights = _buildInterestInsights(result);
      final predictionBundle =
          AssessmentPredictionService.buildPredictionBundle(
            result: result,
            strongestAreas: strongestAreas,
            interestInsights: interestInsights,
          );
      final assessmentData = _buildAssessmentPayload(
        uid: uid,
        assessmentId: assessmentId,
        semesterId: semesterId,
        academicContext: academicContext,
        result: result,
      );
      var saved = false;
      Object? lastError;

      for (var attempt = 1; attempt <= _maxSaveAttempts; attempt++) {
        try {
          await _firestore.saveAssessmentResultAndCompletion(
            uid: uid,
            assessmentId: assessmentId,
            assessmentData: assessmentData,
            semesterId: semesterId,
            assessmentType: _isInitialAssessment
                ? 'initial_assessment'
                : 'quiz',
            performanceMetrics:
                predictionBundle['performanceMetrics'] as Map<String, dynamic>,
            classTestPrediction:
                predictionBundle['classTestPrediction'] as Map<String, dynamic>,
            finalMarksPrediction:
                predictionBundle['finalMarksPrediction']
                    as Map<String, dynamic>,
            latestAssessmentSummary: {
              'assessmentId': assessmentId,
              'assessmentType': _isInitialAssessment
                  ? 'initial_assessment'
                  : 'quiz',
              'percentageScore': result.percentageScore,
              'performanceLevel': result.performanceLevel,
              'strongestAreas': strongestAreas,
              'weakAreas': result.weakAreas,
              'interestInsights': interestInsights,
              'suggestions': result.suggestions,
              'assessmentSource': _assessmentSource,
              'classTestPrediction': predictionBundle['classTestPrediction'],
              'finalMarksPrediction': predictionBundle['finalMarksPrediction'],
              'isInitialAssessment': _isInitialAssessment,
              'timestamp': result.timestamp.toIso8601String(),
            },
          );
          saved = true;
          break;
        } on FirebaseException catch (e) {
          lastError = e;
          final isTransient =
              e.code == 'unavailable' || e.code == 'deadline-exceeded';
          if (isTransient && attempt < _maxSaveAttempts) {
            final retryDelayMs = 400 * attempt;
            await Future<void>.delayed(Duration(milliseconds: retryDelayMs));
            continue;
          }
          rethrow;
        }
      }

      if (!saved) {
        throw lastError ?? Exception('Failed to save assessment');
      }

      if (mounted) {
        context.read<AuthController>().markQuestionSeriesCompletedLocal();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Assessment submitted successfully!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        if (_isSessionExpiredError(e)) {
          _redirectToSignIn(_authExpiredSnackBar(_friendlySaveError(e)));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_friendlySaveError(e)),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  String _friendlySaveError(Object error) {
    if (error is fb.FirebaseAuthException) {
      switch (error.code) {
        case 'not-signed-in':
        case 'user-token-expired':
        case 'invalid-user-token':
          return 'Your session expired during submission. Please sign in again.';
        case 'user-mismatch':
          return 'Your account changed during submission. Please sign in again and retry.';
      }
      return error.message ?? 'Please sign in again to submit your assessment.';
    }
    if (error is FirebaseException) {
      if (error.code == 'permission-denied') {
        return 'We could not save your assessment because this signed-in account does not currently have database write access. Please sign out and sign back in.';
      }
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        return 'Server is temporarily unavailable. Please check connection and try again.';
      }
      return error.message ?? 'Failed to save assessment. Please try again.';
    }
    if (error is StateError) {
      return error.message.toString();
    }
    return 'Failed to save assessment. Please try again.';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> _resolveCurrentAcademicContext(
    String uid,
  ) async {
    try {
      final doc = await _firestore.getUserDocOptimized(uid);
      return _firestore.resolveCurrentSelectionFromUserData(doc.data());
    } catch (e) {
      debugPrint('Context resolution failed: $e');
    }
    return const <String, dynamic>{};
  }

  Map<String, dynamic> _buildAssessmentPayload({
    required String uid,
    required String assessmentId,
    required String? semesterId,
    required Map<String, dynamic> academicContext,
    required AssessmentResult result,
  }) {
    final now = DateTime.now().toIso8601String();
    final normalizedCourse = AcademicCatalog.normalizeCourse(
      academicContext['course']?.toString(),
    );
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      academicContext['selectedClass']?.toString(),
    );
    final questionReview = List.generate(questions.length, (index) {
      final question = questions[index];
      final selectedIndex = index < userAnswers.length
          ? userAnswers[index]
          : null;
      return <String, dynamic>{
        'questionId': question.id,
        'questionText': question.text,
        'category': question.category,
        'subject': question.subject,
        'topic': question.topic,
        'difficulty': question.difficulty,
        'options': question.options,
        'selectedAnswerIndex': selectedIndex,
        'selectedAnswer': _optionAt(question, selectedIndex),
        'correctAnswerIndex': question.correctAnswer,
        'correctAnswer': _optionAt(question, question.correctAnswer),
        'isCorrect': selectedIndex == question.correctAnswer,
      };
    });

    final questionsPayload = questions
        .map(
          (question) => <String, dynamic>{
            'questionId': question.id,
            'questionText': question.text,
            'options': question.options,
            'category': question.category,
            'subject': question.subject,
            'topic': question.topic,
            'difficulty': question.difficulty,
          },
        )
        .toList();

    final userAnswersPayload = List.generate(questions.length, (index) {
      final question = questions[index];
      final selectedIndex = index < userAnswers.length
          ? userAnswers[index]
          : null;
      return <String, dynamic>{
        'questionId': question.id,
        'selectedAnswerIndex': selectedIndex,
        'selectedAnswer': _optionAt(question, selectedIndex),
      };
    });

    final correctAnswersPayload = questions
        .map(
          (question) => <String, dynamic>{
            'questionId': question.id,
            'correctAnswerIndex': question.correctAnswer,
            'correctAnswer': _optionAt(question, question.correctAnswer),
          },
        )
        .toList();

    return {
      ...result.toMap(),
      'uid': uid,
      'userId': uid,
      'studentId': uid,
      'assessmentId': assessmentId,
      'semesterId': semesterId,
      'course': normalizedCourse ?? academicContext['course'],
      'classLevel': normalizedClassLevel ?? academicContext['selectedClass'],
      'semester': academicContext['selectedSemester'],
      'subjects': academicContext['subjects'],
      'isInitialAssessment': _isInitialAssessment,
      'assessmentType': _isInitialAssessment ? 'initial_assessment' : 'quiz',
      'submittedAt': now,
      'createdAt': now,
      'updatedAt': now,
      'selectedAnswerIndexes': userAnswers,
      'correctAnswerIndexes': questions
          .map((question) => question.correctAnswer)
          .toList(),
      'score': {
        'correctAnswers': result.correctAnswers,
        'totalQuestions': result.totalQuestions,
        'percentage': result.percentageScore,
      },
      'questions': questionsPayload,
      'questionsAttempted': questions.map((question) => question.id).toList(),
      'userAnswers': userAnswersPayload,
      'correctAnswers': correctAnswersPayload,
      'questionReview': questionReview,
      'answerComparison': questionReview,
      'strongestAreas': _buildStrongestAreas(result),
      'improvementAreas': result.weakAreas,
      'interestInsights': _buildInterestInsights(result),
      'performanceAnalysis': {
        'strongAreas': _buildStrongestAreas(result),
        'weakAreas': result.weakAreas,
        'improvementAreas': result.weakAreas,
        'suggestions': result.suggestions,
        'interestInsights': _buildInterestInsights(result),
        'performanceLevel': result.performanceLevel,
      },
      'assessmentSource': _assessmentSource,
      'questionLoadFallback': _usedQuestionFallback,
      'recommendationContext': widget.launchConfig == null
          ? null
          : <String, dynamic>{
              'id': widget.launchConfig!.id,
              'title': widget.launchConfig!.title,
              'summary': widget.launchConfig!.summary,
              'entryPointId': widget.launchConfig!.entryPointId,
              'priority': widget.launchConfig!.priority,
              'focusAreas': widget.launchConfig!.focusAreas,
              'preferredSubjects': widget.launchConfig!.preferredSubjects,
              'preferredDifficulties':
                  widget.launchConfig!.preferredDifficulties,
              'analysisTags': widget.launchConfig!.analysisTags,
              'adaptiveMode': widget.launchConfig!.adaptiveMode,
              'reason': widget.launchConfig!.reason,
            },
    };
  }

  String? _optionAt(Question question, int? index) {
    if (index == null || index < 0 || index >= question.options.length) {
      return null;
    }
    return question.options[index];
  }

  List<String> _buildStrongestAreas(AssessmentResult result) {
    final ranked = result.categoryScores.entries.map((entry) {
      final total = result.categoryTotals[entry.key] ?? 0;
      final percentage = total == 0 ? 0.0 : (entry.value / total) * 100;
      return MapEntry(entry.key, percentage);
    }).toList()..sort((a, b) => b.value.compareTo(a.value));

    final strongest = ranked
        .where((entry) => entry.value >= 70)
        .map((entry) => entry.key)
        .toList();
    if (strongest.isNotEmpty) {
      return strongest;
    }
    return ranked.take(2).map((entry) => entry.key).toList();
  }

  List<String> _buildInterestInsights(AssessmentResult result) {
    final strongestAreas = _buildStrongestAreas(result);
    final insights = <String>[
      if (strongestAreas.isNotEmpty)
        'You show the strongest interest and accuracy in ${strongestAreas.join(', ')}.',
      if (result.weakAreas.isNotEmpty)
        'You may need more guided practice in ${result.weakAreas.join(', ')}.',
      if (result.timeSpentSeconds <=
          (_sessionDurationSeconds(questions.length) * 0.5))
        'You completed the assessment quickly, which may indicate confidence in familiar topics.',
      if (result.timeSpentSeconds >
          (_sessionDurationSeconds(questions.length) * 0.8))
        'You used most of the available time, so focusing on speed and confidence could improve your next attempt.',
    ];

    return insights.isEmpty
        ? const ['Your answer pattern is balanced across categories.']
        : insights;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isInitialAssessment,
      child: AppScreenShell(
        title: widget.launchConfig?.title ?? 'Assessment',
        subtitle:
            widget.launchConfig?.summary ??
            'Answer each question before time ends',
        child: _buildAssessmentScreen(),
      ),
    );
  }

  Widget _buildAssessmentScreen() {
    if (_loadingAssessment) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_assessmentError != null) {
      return AppSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _assessmentError!,
              style: const TextStyle(color: AppUiColors.title),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _loadingAssessment = true;
                      _assessmentError = null;
                    });
                    _initializeAssessment();
                  },
                  child: const Text('Reload Assessment'),
                ),
                if (_isInitialAssessment)
                  OutlinedButton(
                    onPressed: () async {
                      await context.read<AuthController>().signOut();
                      if (!mounted) {
                        return;
                      }
                      Navigator.of(
                        context,
                      ).pushNamedAndRemoveUntil('/signin', (route) => false);
                    },
                    child: const Text('Sign Out'),
                  )
                else
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed('/dashboard'),
                    child: const Text('Back to Dashboard'),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    if (questions.isEmpty) {
      return const AppSurfaceCard(
        child: Text('No questions are available for this assessment.'),
      );
    }

    final minutes = secondsLeft ~/ 60;
    final seconds = secondsLeft % 60;
    final progress = (currentQuestionIndex + 1) / questions.length;
    final activeCourse = _activeAcademicContext['course']?.toString();
    final activeClass = _activeAcademicContext['selectedClass']?.toString();
    final activeSemester = _activeAcademicContext['selectedSemester'];
    final activeSubjects =
        (_activeAcademicContext['subjects'] as List?)?.cast<String>() ??
        const <String>[];
    final focusAreas = widget.launchConfig?.focusAreas ?? const <String>[];
    final currentQuestion = questions[currentQuestionIndex];

    return Column(
      children: [
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Q${currentQuestionIndex + 1}/${questions.length}',
                    style: const TextStyle(
                      color: AppUiColors.title,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: secondsLeft <= 60
                          ? const Color(0xFFDC2626)
                          : AppUiColors.primaryBlue,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                activeSemester == null
                    ? 'Course: ${activeCourse ?? '-'} | Class: ${activeClass ?? '-'}'
                    : 'Course: ${activeCourse ?? '-'} | Class: ${activeClass ?? '-'} | Sem $activeSemester',
                style: const TextStyle(color: AppUiColors.body),
              ),
              if (activeSubjects.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Subjects: ${activeSubjects.join(', ')}',
                  style: const TextStyle(color: AppUiColors.body),
                ),
              ],
              if (widget.launchConfig != null) ...[
                const SizedBox(height: 10),
                Text(
                  widget.launchConfig!.title,
                  style: const TextStyle(
                    color: AppUiColors.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_isInitialAssessment) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'This one-time assessment is required before entering the dashboard.',
                    style: TextStyle(color: AppUiColors.body),
                  ),
                ],
              ],
              if (focusAreas.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: focusAreas
                      .map(
                        (area) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF1FF),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            area,
                            style: const TextStyle(
                              color: AppUiColors.primaryBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: const Color(0xFFDCE7FF),
            valueColor: const AlwaysStoppedAnimation(AppUiColors.primaryBlue),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: SingleChildScrollView(
            child: AppSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (currentQuestion.subject != null ||
                      currentQuestion.topic != null) ...[
                    Text(
                      [
                        if (currentQuestion.subject != null)
                          currentQuestion.subject!,
                        if (currentQuestion.topic != null)
                          currentQuestion.topic!,
                      ].join(' • '),
                      style: const TextStyle(color: AppUiColors.body),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    currentQuestion.text,
                    style: const TextStyle(
                      color: AppUiColors.title,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(
                    currentQuestion.options.length,
                    _buildOptionTile,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: currentQuestionIndex > 0 ? _previousQuestion : null,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Previous'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: currentQuestionIndex < questions.length - 1
                    ? _nextQuestion
                    : null,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Next'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: isSaving ? null : _submitAssessment,
            child: isSaving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                : const Text('Submit Assessment'),
          ),
        ),
      ],
    );
  }

  Widget _buildOptionTile(int optionIndex) {
    final question = questions[currentQuestionIndex];
    final isSelected = userAnswers[currentQuestionIndex] == optionIndex;

    return GestureDetector(
      onTap: () {
        setState(() {
          userAnswers[currentQuestionIndex] = optionIndex;
        });
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected ? AppUiColors.primaryBlue : AppUiColors.border,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(14),
          color: isSelected ? const Color(0xFFE7EEFF) : Colors.white,
        ),
        child: Row(
          children: [
            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: isSelected ? AppUiColors.primaryBlue : AppUiColors.body,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                question.options[optionIndex],
                style: const TextStyle(
                  color: AppUiColors.title,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _previousQuestion() {
    if (currentQuestionIndex > 0) {
      setState(() => currentQuestionIndex--);
    }
  }

  void _nextQuestion() {
    if (currentQuestionIndex < questions.length - 1) {
      setState(() => currentQuestionIndex++);
    }
  }

  Future<void> _submitAssessment() async {
    if (userAnswers.any((answer) => answer == null)) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unanswered Questions'),
          content: const Text(
            'You have not answered all questions. Do you want to submit anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _calculateAndShowResults();
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      );
      return;
    }
    await _calculateAndShowResults();
  }
}
