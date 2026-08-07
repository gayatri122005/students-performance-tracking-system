import '../models/academic_catalog.dart';
import '../models/semester_prediction_model.dart';
import 'academic_metrics_service.dart';

class SemesterPredictionAccessState {
  final bool classTestCompleted;
  final bool finalMarksCompleted;

  const SemesterPredictionAccessState({
    required this.classTestCompleted,
    required this.finalMarksCompleted,
  });

  bool get canSubmitClassTest =>
      !classTestCompleted && !finalMarksCompleted;
  bool get canSubmitFinalMarks => !finalMarksCompleted;
  bool get hasPendingFinalMarks =>
      classTestCompleted && !finalMarksCompleted;
  bool get isSemesterLocked => finalMarksCompleted;

  String? get warningMessage {
    if (isSemesterLocked) {
      return 'You have already completed predictions for this semester';
    }
    if (hasPendingFinalMarks) {
      return 'Class Test Prediction is already completed for this semester.';
    }
    return null;
  }
}

class NextSemesterForecast {
  final int semester;
  final double predictedPercentage;
  final double predictedGpa;
  final String guidance;

  const NextSemesterForecast({
    required this.semester,
    required this.predictedPercentage,
    required this.predictedGpa,
    required this.guidance,
  });
}

class SemesterPredictionService {
  static const Map<int, List<int>> _semesterPrerequisites = {
    2: [1],
    4: [3],
    6: [5],
  };

  /// Validate semester selection based on class level
  static bool isSemesterValidForClass(String? classLevel, int semester) {
    return AcademicCatalog.isSemesterValidForClass(classLevel, semester);
  }

  static SemesterPredictionAccessState resolveAccessState({
    required bool classTestCompleted,
    required bool finalMarksCompleted,
  }) {
    return SemesterPredictionAccessState(
      classTestCompleted: classTestCompleted,
      finalMarksCompleted: finalMarksCompleted,
    );
  }

  /// Get available semesters for a class level
  static List<int> getAvailableSemesters(String? classLevel) {
    return AcademicCatalog.getAvailableSemesters(classLevel);
  }

  /// Full subject choices (elective + non-elective) for a semester
  static List<SubjectChoice> getSubjectOptionsForSemester(
    int semester, {
    String? course,
  }) {
    return AcademicCatalog.getSubjectOptions(
      course: course,
      semester: semester,
    );
  }

  /// Backward-compatible API
  static List<String> getSubjectsForSemester(int semester, {String? course}) {
    return getSubjectOptionsForSemester(
      semester,
      course: course,
    ).map((e) => e.name).toList();
  }

  /// Non-elective subjects are auto-selected.
  static List<String> getDefaultSelectedSubjectsForSemester(
    int semester, {
    String? course,
  }) {
    return getSubjectOptionsForSemester(
      semester,
      course: course,
    ).where((s) => !s.isElective).map((s) => s.name).toList();
  }

  static List<String> getElectiveSubjectsForSemester(
    int semester, {
    String? course,
  }) {
    return getSubjectOptionsForSemester(
      semester,
      course: course,
    ).where((s) => s.isElective).map((s) => s.name).toList();
  }

  /// Analyze subject marks and determine risk level
  static Map<String, String> analyzeSubjectRisk(
    Map<String, double> subjectMarks,
  ) {
    final riskMap = <String, String>{};

    subjectMarks.forEach((subject, marks) {
      riskMap[subject] = AcademicMetricsService.subjectRiskForPercentage(marks);
    });

    return riskMap;
  }

  /// Determine overall risk level based on subject analysis
  static String getOverallRiskLevel(Map<String, double> subjectMarks) {
    return AcademicMetricsService.overallRiskForPercentages(
      subjectMarks.values,
    );
  }

  /// Estimate GPA from marks (0-100 scale to 0-10 GPA scale)
  static double estimateGPA(Map<String, double> subjectMarks) {
    return AcademicMetricsService.percentageToGpa(
      estimateAveragePercentage(subjectMarks),
    );
  }

  /// Generate subject-specific suggestions based on marks
  static List<String> generateSubjectSuggestions(
    Map<String, double> subjectMarks,
    Map<String, String> subjectRisk,
  ) {
    final suggestions = <String>[];

    // Subject-specific advice
    const subjectAdvice = {
      'Programming Basics':
          'Practice coding problems daily. Focus on logic building and problem decomposition.',
      'Data Structures':
          'Master array, linked list, stack, queue operations. Practice implementation and applications.',
      'DBMS':
          'Study normalization, SQL queries, transactions, and indexing. Practice database design.',
      'Operating Systems':
          'Understand processes, threads, memory management, and scheduling algorithms.',
      'Networks':
          'Study protocols, subnetting, TCP/IP model. Practice network design scenarios.',
      'Mathematics-I':
          'Focus on calculus fundamentals. Practice differentiation and integration problems.',
      'Physics-I':
          'Strengthen mechanics concepts. Work through numerical problems regularly.',
    };

    // High risk subjects - urgent action needed
    final ktSubjects = subjectRisk.entries
        .where((e) => e.value == 'High Risk (KT)')
        .map((e) => e.key)
        .toList();
    if (ktSubjects.isNotEmpty) {
      suggestions.add(
        'URGENT: You are at risk of KT in: ${ktSubjects.join(", ")}. Seek immediate tuition and clarify fundamentals.',
      );
    }

    // Needs improvement subjects - focused effort
    final weakSubjects = subjectRisk.entries
        .where((e) => e.value == 'Needs Improvement')
        .map((e) => e.key)
        .toList();
    if (weakSubjects.isNotEmpty) {
      suggestions.add(
        'Focus on these subjects: ${weakSubjects.join(", ")}. Allocate more study time and practice.',
      );
    }

    // Add specific subject advice
    subjectRisk.forEach((subject, risk) {
      if (risk == 'High Risk (KT)' || risk == 'Needs Improvement') {
        if (subjectAdvice.containsKey(subject)) {
          suggestions.add('$subject: ${subjectAdvice[subject]}');
        }
      }
    });

    // Overall advice
    final avgMarks = estimateAveragePercentage(subjectMarks);
    if (avgMarks < 50) {
      suggestions.add(
        'Overall performance is poor. Consider consulting with academic advisor for structured learning plan.',
      );
    } else if (avgMarks < 65) {
      suggestions.add(
        'Increase study hours and focus on weak areas. Form study groups with high-performing peers.',
      );
    } else {
      suggestions.add(
        'Good progress! Maintain current study habits and aim for further improvement.',
      );
    }

    return suggestions;
  }

  static double estimateAveragePercentage(Map<String, double> subjectMarks) {
    return AcademicMetricsService.averagePercentage(subjectMarks.values);
  }

  static NextSemesterForecast? forecastNextSemesterFromMetrics({
    required int semester,
    required Map<String, double> subjectMarks,
    required String overallRiskLevel,
  }) {
    if (semester >= 6) return null;
    final currentAverage = estimateAveragePercentage(subjectMarks);
    double delta;
    switch (overallRiskLevel) {
      case 'Strong':
        delta = 4.0;
        break;
      case 'Average':
        delta = 1.5;
        break;
      case 'Needs Improvement':
        delta = -2.0;
        break;
      case 'High Risk (KT)':
        delta = -4.0;
        break;
      default:
        delta = 0.0;
    }
    final nextPercentage = AcademicMetricsService.clampPercentage(
      currentAverage + delta,
    );
    final nextGpa = AcademicMetricsService.percentageToGpa(nextPercentage);
    final guidance = overallRiskLevel == 'Strong'
        ? 'Maintain current momentum and target advanced preparation for Semester ${semester + 1}.'
        : overallRiskLevel == 'Average'
        ? 'With consistent revision, Semester ${semester + 1} performance can improve steadily.'
        : 'Focus on weak subjects early to avoid backlogs in Semester ${semester + 1}.';
    return NextSemesterForecast(
      semester: semester + 1,
      predictedPercentage: nextPercentage,
      predictedGpa: nextGpa,
      guidance: guidance,
    );
  }

  /// Create SemesterPrediction object from subject marks (Step 1)
  static SemesterPrediction createPredictionFromStep1({
    required String uid,
    String? course,
    required String classLevel,
    required int semester,
    required Map<String, double> subjectMarks,
    required List<String> selectedSubjects,
  }) {
    final subjectRisk = analyzeSubjectRisk(subjectMarks);
    final overallRisk = getOverallRiskLevel(subjectMarks);
    final gpa = estimateGPA(subjectMarks);
    final suggestions = generateSubjectSuggestions(subjectMarks, subjectRisk);

    return SemesterPrediction(
      uid: uid,
      semester: semester,
      course: course,
      classLevel: classLevel,
      subjectMarks: subjectMarks,
      selectedSubjects: selectedSubjects,
      subjectRisk: subjectRisk,
      overallRiskLevel: overallRisk,
      gpaEstimate: gpa,
      suggestions: suggestions,
      createdAt: DateTime.now(),
      status: 'step2_pending',
    );
  }

  /// Create a placeholder prediction used for direct final-marks flow.
  static SemesterPrediction createDirectFinalPendingPrediction({
    required String uid,
    String? course,
    required String classLevel,
    required int semester,
    required List<String> selectedSubjects,
  }) {
    return SemesterPrediction(
      uid: uid,
      semester: semester,
      course: course,
      classLevel: classLevel,
      subjectMarks: const <String, double>{},
      selectedSubjects: selectedSubjects,
      subjectRisk: const <String, String>{},
      overallRiskLevel: 'Pending Final Marks',
      gpaEstimate: 0.0,
      suggestions: const <String>[
        'Complete final semester marks to generate verified prediction.',
      ],
      createdAt: DateTime.now(),
      status: 'direct_final_pending',
    );
  }

  static String? validateSemesterSelection({
    required String? classLevel,
    required int semester,
    required Set<String> completedSemesterIds,
  }) {
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      classLevel,
    );
    if (normalizedClassLevel == null) {
      return 'Select your class from the dashboard sidebar first.';
    }
    if (!isSemesterValidForClass(normalizedClassLevel, semester)) {
      return 'Semester $semester is not available for $normalizedClassLevel.';
    }

    if (normalizedClassLevel == 'SY' &&
        !_hasCompletedRequiredSemesters(completedSemesterIds, const [1, 2])) {
      return 'Please complete FY predictions before proceeding with SY.';
    }
    if (normalizedClassLevel == 'TY' &&
        !_hasCompletedRequiredSemesters(completedSemesterIds, const [
          1,
          2,
          3,
          4,
        ])) {
      return 'Please complete FY and SY predictions before proceeding with TY.';
    }

    final requiredSemesters = _semesterPrerequisites[semester] ?? const <int>[];
    if (!_hasCompletedRequiredSemesters(
      completedSemesterIds,
      requiredSemesters,
    )) {
      final requiredSemester = requiredSemesters.last;
      return 'Please complete Semester $requiredSemester prediction before selecting Semester $semester.';
    }

    return null;
  }

  static bool _hasCompletedRequiredSemesters(
    Set<String> completedSemesterIds,
    List<int> semesters,
  ) {
    for (final semester in semesters) {
      final semesterId =
          '${AcademicCatalog.classLevelForSemester(semester)}_Sem$semester';
      if (!completedSemesterIds.contains(semesterId)) {
        return false;
      }
    }
    return true;
  }
}
