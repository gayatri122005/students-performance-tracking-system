import 'assessment_defaults.dart';
import 'question_model.dart';

class AssessmentLaunchConfig {
  final String id;
  final String title;
  final String summary;
  final String entryPointId;
  final String? priority;
  final String? recommendedCourse;
  final String? recommendedClassLevel;
  final List<String> focusAreas;
  final List<String> preferredSubjects;
  final List<String> preferredDifficulties;
  final List<String> analysisTags;
  final int questionCount;
  final bool avoidRecentlySeenQuestions;
  final String? adaptiveMode;
  final String? reason;

  const AssessmentLaunchConfig({
    required this.id,
    required this.title,
    required this.summary,
    required this.entryPointId,
    required this.focusAreas,
    this.priority,
    this.recommendedCourse,
    this.recommendedClassLevel,
    this.preferredSubjects = const <String>[],
    this.preferredDifficulties = const <String>[],
    this.analysisTags = const <String>[],
    this.questionCount = AssessmentDefaults.defaultQuestionCount,
    this.avoidRecentlySeenQuestions = true,
    this.adaptiveMode,
    this.reason,
  });

  const AssessmentLaunchConfig.initialBasic()
    : id = 'initial_basic_assessment',
      title = 'Basic Assessment',
      summary =
          'Complete this one-time 15-question basic assessment to personalize your dashboard, predictions, and recommendations.',
      entryPointId = 'initial_assessment',
      focusAreas = const <String>[],
      priority = null,
      recommendedCourse = null,
      recommendedClassLevel = null,
      preferredSubjects = const <String>[],
      preferredDifficulties =
          AssessmentDefaults.initialAssessmentDifficulties,
      analysisTags = const <String>[],
      questionCount = AssessmentDefaults.initialQuestionCount,
      avoidRecentlySeenQuestions = false,
      adaptiveMode = 'baseline_onboarding',
      reason =
          'This first-time assessment establishes your baseline performance before dashboard access.';

  bool get isWeakAreaFocused => entryPointId == 'weak_areas';

  bool get isPerformanceFocused =>
      entryPointId == 'previous_performance' ||
      entryPointId == 'overall_performance';

  bool get isTrendFocused => entryPointId == 'recent_trends';

  bool get isInitialAssessment => entryPointId == 'initial_assessment';
}

class AssessmentQuestionLoadResult {
  final List<Question> questions;
  final String source;
  final bool usedFallback;
  final String? message;

  const AssessmentQuestionLoadResult({
    required this.questions,
    required this.source,
    this.usedFallback = false,
    this.message,
  });
}
