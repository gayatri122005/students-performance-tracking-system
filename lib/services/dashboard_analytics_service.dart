import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/academic_catalog.dart';
import '../models/dashboard_model.dart';
import 'assessment_recommendation_service.dart';

class DashboardAnalyticsService {
  static DashboardSnapshot build({
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    required List<Map<String, dynamic>> eventRecords,
    required Map<String, dynamic> currentSelection,
  }) {
    final currentCourse = AcademicCatalog.normalizeCourse(
      currentSelection['course']?.toString(),
    );
    final selectedClass = AcademicCatalog.normalizeClassLevel(
      currentSelection['selectedClass']?.toString(),
    );
    final selectedSemester = _toInt(currentSelection['selectedSemester']);
    final selectedSemesterId = currentSelection['semesterId']?.toString();

    final sortedProgress = academicProgressRecords.toList()
      ..sort((a, b) {
        final semesterCompare = _toInt(
          a['selected_semester'],
        ).compareTo(_toInt(b['selected_semester']));
        if (semesterCompare != 0) {
          return semesterCompare;
        }
        return _toDateTime(
          a['updatedAt'],
        ).compareTo(_toDateTime(b['updatedAt']));
      });

    final resolvedCurrentSemester = selectedSemester > 0
        ? selectedSemester
        : _resolveCurrentSemester(sortedProgress, selectedClass);
    final resolvedSemesterId =
        selectedSemesterId ??
        (resolvedCurrentSemester > 0
            ? '${AcademicCatalog.classLevelForSemester(resolvedCurrentSemester)}_Sem$resolvedCurrentSemester'
            : null);

    final visibleProgress = sortedProgress.where((record) {
      final semester = _toInt(record['selected_semester']);
      if (semester <= 0) {
        return false;
      }
      if (resolvedCurrentSemester > 0) {
        return semester <= resolvedCurrentSemester;
      }
      return true;
    }).toList();

    final currentProgress = visibleProgress
        .cast<Map<String, dynamic>?>()
        .firstWhere(
          (record) =>
              record?['semester_id']?.toString() == resolvedSemesterId ||
              _toInt(record?['selected_semester']) == resolvedCurrentSemester,
          orElse: () => visibleProgress.isEmpty ? null : visibleProgress.last,
        );

    final sortedAssessments = assessmentRecords.toList()
      ..sort(
        (a, b) =>
            _toDateTime(b['timestamp']).compareTo(_toDateTime(a['timestamp'])),
      );
    final relevantAssessments = sortedAssessments.where((record) {
      if (selectedClass == null) {
        return true;
      }
      final recordClass = AcademicCatalog.normalizeClassLevel(
        record['classLevel']?.toString(),
      );
      return recordClass == selectedClass;
    }).toList();

    final currentAssessment = relevantAssessments
        .cast<Map<String, dynamic>?>()
        .firstWhere(
          (record) =>
              record?['semesterId']?.toString() == resolvedSemesterId ||
              _toInt(record?['semester']) == resolvedCurrentSemester,
          orElse: () =>
              relevantAssessments.isEmpty ? null : relevantAssessments.first,
        );
    final previousAssessment = currentAssessment == null
        ? (relevantAssessments.length > 1 ? relevantAssessments[1] : null)
        : relevantAssessments
              .where((record) {
                final id =
                    record['assessmentId']?.toString() ??
                    record['id']?.toString();
                final currentId =
                    currentAssessment['assessmentId']?.toString() ??
                    currentAssessment['id']?.toString();
                return id != currentId;
              })
              .cast<Map<String, dynamic>?>()
              .firstWhere((record) => true, orElse: () => null);

    final performancePoints = visibleProgress
        .map(
          (record) => _buildPerformancePoint(
            record: record,
            relatedAssessments: sortedAssessments,
          ),
        )
        .toList();

    final currentSubjects = _buildSubjectBreakdown(
      currentProgress,
      currentSelection,
    );
    final semesterSubjects = visibleProgress
        .map(
          (record) => DashboardSemesterSubjects(
            semesterId:
                record['semester_id']?.toString() ??
                'Sem${_toInt(record['selected_semester'])}',
            label: 'Semester ${_toInt(record['selected_semester'])}',
            subjects: _buildSubjectBreakdown(record, currentSelection),
          ),
        )
        .where((item) => item.subjects.isNotEmpty)
        .toList();
    final ktRisk = _buildKtRisk(currentProgress, currentSubjects);
    final suggestions = _buildSuggestions(
      currentProgress: currentProgress,
      currentSubjects: currentSubjects,
      currentSemester: resolvedCurrentSemester,
      assessmentRecords: relevantAssessments,
      academicProgressRecords: academicProgressRecords,
      currentClassLevel: selectedClass,
    );
    final quickCards = _buildQuickCards(
      eventRecords: eventRecords,
      currentCourse: currentCourse,
      currentClassLevel: selectedClass,
      currentSemester: resolvedCurrentSemester,
    );

    final semesterAverageScore = _extractOverallAverage(currentProgress);
    final assessmentScore = _toDouble(
      currentAssessment?['percentageScore'] ??
          currentAssessment?['score'] ??
          semesterAverageScore,
    );
    final previousAssessmentScore = _toDouble(
      previousAssessment?['percentageScore'] ??
          previousAssessment?['score'] ??
          assessmentScore,
    );

    return DashboardSnapshot(
      currentSemesterLabel: resolvedCurrentSemester > 0
          ? 'Semester $resolvedCurrentSemester'
          : 'Current Semester',
      currentSemester: resolvedCurrentSemester,
      currentSemesterId: resolvedSemesterId,
      assessmentScore: assessmentScore,
      previousAssessmentScore: previousAssessmentScore,
      semesterAverageScore: semesterAverageScore,
      ktRiskLabel: ktRisk.$1,
      activeKtCount: ktRisk.$2,
      atRiskSubjectCount: ktRisk.$3,
      lastAssessmentDate: currentAssessment == null
          ? null
          : _toDateTime(currentAssessment['timestamp']),
      performancePoints: performancePoints,
      subjectBreakdown: currentSubjects,
      semesterSubjects: semesterSubjects,
      suggestions: suggestions,
      quickCards: quickCards,
    );
  }

  static int _resolveCurrentSemester(
    List<Map<String, dynamic>> progressRecords,
    String? selectedClass,
  ) {
    final classScoped = progressRecords.where((record) {
      if (selectedClass == null) {
        return true;
      }
      final recordClass = AcademicCatalog.normalizeClassLevel(
        record['selected_class']?.toString(),
      );
      return recordClass == selectedClass;
    }).toList();
    final source = classScoped.isNotEmpty ? classScoped : progressRecords;
    if (source.isEmpty) {
      return 0;
    }
    return source
        .map((record) => _toInt(record['selected_semester']))
        .where((semester) => semester > 0)
        .fold<int>(0, (maxValue, value) => value > maxValue ? value : maxValue);
  }

  static DashboardPerformancePoint _buildPerformancePoint({
    required Map<String, dynamic> record,
    required List<Map<String, dynamic>> relatedAssessments,
  }) {
    final semester = _toInt(record['selected_semester']);
    final semesterId = record['semester_id']?.toString() ?? 'Sem$semester';
    final source = _progressSource(record);
    final step1 = _stepData(record, 'step1_data');
    final step2 = _stepData(record, 'step2_data');
    final percentages = _asDoubleMap(source['percentages']);
    final total = _extractOverallAverage(record);
    final componentMap = _extractComponentMap(record, source);
    final relatedAssessment = relatedAssessments
        .cast<Map<String, dynamic>?>()
        .firstWhere(
          (item) =>
              item?['semesterId']?.toString() == semesterId ||
              _toInt(item?['semester']) == semester,
          orElse: () => null,
        );
    final quizScore = _toDouble(
      componentMap['quizzes'] ??
          componentMap['quiz'] ??
          relatedAssessment?['percentageScore'] ??
          relatedAssessment?['score'] ??
          total,
    );
    final classTestPrediction = _resolvePredictionValue(
      primaryScore: _predictionScoreFromProgressStep(step1),
      assessmentPrediction: _asMap(relatedAssessment?['classTestPrediction']),
    );
    final finalMarksPrediction = _resolvePredictionValue(
      primaryScore: _predictionScoreFromProgressStep(step2),
      assessmentPrediction: _asMap(relatedAssessment?['finalMarksPrediction']),
    );
    final theorySubjects = percentages.entries
        .where((entry) => !_isLabLike(entry.key) && !_isProjectLike(entry.key))
        .map((entry) => entry.value)
        .toList();
    final labSubjects = percentages.entries
        .where((entry) => _isLabLike(entry.key))
        .map((entry) => entry.value)
        .toList();
    final projectSubjects = percentages.entries
        .where((entry) => _isProjectLike(entry.key))
        .map((entry) => entry.value)
        .toList();

    return DashboardPerformancePoint(
      semesterId: semesterId,
      semester: semester,
      label: 'S$semester',
      semesterScore: total,
      classTestPredictionScore: classTestPrediction.score,
      hasClassTestPrediction: classTestPrediction.hasData,
      finalMarksPredictionScore: finalMarksPrediction.score,
      hasFinalMarksPrediction: finalMarksPrediction.hasData,
      recommendedAssessmentScore: classTestPrediction.score,
      theory: _toDouble(
        componentMap['theory'] ??
            componentMap['theoryScore'] ??
            _average(theorySubjects, fallback: total),
      ),
      lab: _toDouble(
        componentMap['lab'] ??
            componentMap['labScore'] ??
            _average(labSubjects, fallback: total),
      ),
      quizzes: quizScore,
      projects: _toDouble(
        componentMap['projects'] ??
            componentMap['project'] ??
            _average(projectSubjects, fallback: total),
      ),
      total: total,
      hasExplicitComponents: componentMap.isNotEmpty,
    );
  }

  static ({double score, bool hasData}) _resolvePredictionValue({
    required double primaryScore,
    required Map<String, dynamic>? assessmentPrediction,
  }) {
    if (primaryScore > 0) {
      return (score: primaryScore.clamp(0.0, 100.0), hasData: true);
    }
    final assessmentScore = _predictionScoreFromAssessment(assessmentPrediction);
    if (assessmentScore > 0) {
      return (score: assessmentScore.clamp(0.0, 100.0), hasData: true);
    }
    return (score: 0.0, hasData: false);
  }

  static double _predictionScoreFromProgressStep(Map<String, dynamic>? stepData) {
    final performance = _asMap(stepData?['performance']);
    return _toDouble(performance?['average_percentage']);
  }

  static double _predictionScoreFromAssessment(
    Map<String, dynamic>? prediction,
  ) {
    return _toDouble(
      prediction?['predictedPercentage'] ??
          prediction?['percentage'] ??
          prediction?['score'],
    );
  }

  static List<DashboardSubjectStat> _buildSubjectBreakdown(
    Map<String, dynamic>? currentProgress,
    Map<String, dynamic> currentSelection,
  ) {
    if (currentProgress == null) {
      final selectedSubjects =
          (currentSelection['subjects'] as List?)
              ?.map((value) => value.toString())
              .where((value) => value.trim().isNotEmpty)
              .toList() ??
          const <String>[];
      return selectedSubjects
          .map(
            (subject) => DashboardSubjectStat(
              name: subject,
              score: 0,
              riskLabel: 'Pending',
              isStrong: false,
              isWeak: false,
            ),
          )
          .toList();
    }

    final source = _progressSource(currentProgress);
    final subjectPercentages = _asDoubleMap(source['percentages']);
    final subjectRisk = _asStringMap(source['subject_risk']);
    final selectedSubjects =
        (currentProgress['subjects'] as List?)
            ?.map((value) => value.toString())
            .where((value) => value.trim().isNotEmpty)
            .toList() ??
        subjectPercentages.keys.toList();
    final uniqueSubjects = {
      ...selectedSubjects,
      ...subjectPercentages.keys,
    }.toList()..sort();

    return uniqueSubjects.map((subject) {
      final score = subjectPercentages[subject] ?? 0.0;
      final riskLabel = subjectRisk[subject] ?? _riskFromScore(score);
      return DashboardSubjectStat(
        name: subject,
        score: score,
        riskLabel: riskLabel,
        isStrong: score >= 75,
        isWeak: score < 60,
      );
    }).toList()..sort((a, b) => b.score.compareTo(a.score));
  }

  static (String, int, int) _buildKtRisk(
    Map<String, dynamic>? currentProgress,
    List<DashboardSubjectStat> currentSubjects,
  ) {
    final source = currentProgress == null
        ? const <String, dynamic>{}
        : _progressSource(currentProgress);
    final overallRisk = source['prediction_result']?.toString() ?? 'Pending';
    final activeKtCount = currentSubjects
        .where(
          (subject) => subject.riskLabel.toLowerCase().contains('high risk'),
        )
        .length;
    final atRiskSubjectsCount = currentSubjects
        .where((subject) => subject.score < 60 || subject.isWeak)
        .length;

    String label;
    if (activeKtCount > 0 ||
        overallRisk.toLowerCase().contains('high risk') ||
        overallRisk.toLowerCase().contains('kt')) {
      label = 'High';
    } else if (atRiskSubjectsCount > 0 ||
        overallRisk.toLowerCase().contains('average') ||
        overallRisk.toLowerCase().contains('need')) {
      label = 'Medium';
    } else if (currentSubjects.isNotEmpty) {
      label = 'Low';
    } else {
      label = 'Pending';
    }

    return (label, activeKtCount, atRiskSubjectsCount);
  }

  static List<DashboardSuggestion> _buildSuggestions({
    required Map<String, dynamic>? currentProgress,
    required List<DashboardSubjectStat> currentSubjects,
    required int currentSemester,
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    required String? currentClassLevel,
  }) {
    final items = <DashboardSuggestion>[];
    final weakSubjects = currentSubjects.where((item) => item.isWeak).toList()
      ..sort((a, b) => a.score.compareTo(b.score));

    if (weakSubjects.isNotEmpty) {
      final primary = weakSubjects.first;
      items.add(
        DashboardSuggestion(
          id: 'practice_${primary.name}',
          title: 'Complete ${primary.name} practice module',
          detail:
              'Focus first on ${primary.name} because it is one of your weakest subjects right now.',
          tag: 'Weak Area',
          routeName: '/study-resources',
        ),
      );
    }

    if (currentSemester > 1) {
      items.add(
        DashboardSuggestion(
          id: 'previous_papers_s$currentSemester',
          title: 'Practice S${currentSemester - 1} previous question papers',
          detail:
              'Use previous semester papers to improve exam confidence and time management.',
          tag: 'Exam Prep',
          routeName: '/history',
        ),
      );
    }

    final recommendations =
        AssessmentRecommendationService.buildRecommendations(
          assessmentRecords: assessmentRecords,
          academicProgressRecords: academicProgressRecords,
          currentClassLevel: currentClassLevel,
        );

    for (final recommendation in recommendations.take(2)) {
      items.add(
        DashboardSuggestion(
          id: recommendation.id,
          title: recommendation.title,
          detail: recommendation.summary,
          tag: recommendation.priority,
          routeName: '/study-resources',
        ),
      );
    }

    final trendDeclining = _isTrendDeclining(academicProgressRecords);
    if (trendDeclining) {
      items.add(
        const DashboardSuggestion(
          id: 'trend_recovery',
          title: 'Stabilize your recent performance trend',
          detail:
              'Your recent semester average has dipped. Revisit weak topics before the next milestone.',
          tag: 'Trend Alert',
          routeName: '/performance',
        ),
      );
    }

    final deduped = <String>{};
    return items.where((item) => deduped.add(item.id)).take(4).toList();
  }

  static List<DashboardQuickCard> _buildQuickCards({
    required List<Map<String, dynamic>> eventRecords,
    required String? currentCourse,
    required String? currentClassLevel,
    required int currentSemester,
  }) {
    final filteredEvents =
        eventRecords.where((record) {
          if (record['isActive'] == false) {
            return false;
          }
          final course = AcademicCatalog.normalizeCourse(
            record['course']?.toString(),
          );
          final classLevel = AcademicCatalog.normalizeClassLevel(
            record['classLevel']?.toString(),
          );
          final semester = _toInt(record['semester']);
          final matchesCourse = course == null || course == currentCourse;
          final matchesClass =
              classLevel == null || classLevel == currentClassLevel;
          final matchesSemester = semester <= 0 || semester == currentSemester;
          return matchesCourse && matchesClass && matchesSemester;
        }).toList()..sort(
          (a, b) => _toDateTime(
            a['startDate'],
          ).compareTo(_toDateTime(b['startDate'])),
        );

    final nextEvent = filteredEvents.isEmpty ? null : filteredEvents.first;
    final eventDate = nextEvent == null
        ? null
        : _toNullableDateTime(
            nextEvent['startDate'] ??
                nextEvent['date'] ??
                nextEvent['createdAt'],
          );

    final cards = <DashboardQuickCard>[
      DashboardQuickCard(
        id: nextEvent?['id']?.toString() ?? 'semester_updates',
        title: currentSemester > 0
            ? 'Semester $currentSemester Updates'
            : 'Semester Updates',
        subtitle:
            nextEvent?['title']?.toString() ??
            'Check important academic notifications',
        caption: nextEvent == null
            ? 'Open notifications to review the latest academic updates.'
            : _eventCaption(eventDate, nextEvent['description']?.toString()),
        type: 'updates',
        routeName: '/notifications',
        date: eventDate,
      ),
      DashboardQuickCard(
        id: 'results_portal',
        title: 'View Results',
        subtitle: 'Check previous scores and detailed assessment history',
        caption: 'Open Results',
        type: 'results',
        routeName: '/history',
      ),
      DashboardQuickCard(
        id: 'schedule_tutor',
        title: 'Schedule Tutor',
        subtitle: 'Plan focused support for your weakest subjects',
        caption: 'Study Support',
        type: 'tutor',
      ),
      DashboardQuickCard(
        id: 'career_insights',
        title: 'activities from Performance',
        subtitle: 'Explore career direction from your strengths and trends',
        caption: 'Career Growth',
        type: 'career',
        routeName: '/career-insights',
      ),
    ];

    return cards;
  }

  static Map<String, dynamic> _progressSource(Map<String, dynamic>? record) {
    if (record == null) {
      return const <String, dynamic>{};
    }
    final step2 = _asMap(record['step2_data']);
    final step1 = _asMap(record['step1_data']);
    return step2 ?? step1 ?? const <String, dynamic>{};
  }

  static Map<String, dynamic>? _stepData(
    Map<String, dynamic>? record,
    String stepKey,
  ) {
    if (record == null) {
      return null;
    }
    return _asMap(record[stepKey]);
  }

  static double _extractOverallAverage(Map<String, dynamic>? record) {
    final source = _progressSource(record);
    final performance = _asMap(source['performance']);
    return _toDouble(performance?['average_percentage']);
  }

  static Map<String, dynamic> _extractComponentMap(
    Map<String, dynamic> record,
    Map<String, dynamic> source,
  ) {
    final candidates = [
      _asMap(record['components']),
      _asMap(record['dashboardComponents']),
      _asMap(source['components']),
      _asMap(source['dashboard_components']),
      _asMap(source['component_breakdown']),
      _asMap(_asMap(record['performanceMetrics'])?['components']),
    ];
    for (final candidate in candidates) {
      if (candidate != null && candidate.isNotEmpty) {
        return candidate;
      }
    }
    return const <String, dynamic>{};
  }

  static bool _isLabLike(String subject) {
    final normalized = subject.toLowerCase();
    return normalized.contains('lab') ||
        normalized.contains('practical') ||
        normalized.contains('mobile') ||
        normalized.contains('ui/ux') ||
        normalized.contains('devops');
  }

  static bool _isProjectLike(String subject) {
    final normalized = subject.toLowerCase();
    return normalized.contains('project') ||
        normalized.contains('capstone') ||
        normalized.contains('internship');
  }

  static double _average(List<double> values, {required double fallback}) {
    if (values.isEmpty) {
      return fallback;
    }
    return values.reduce((a, b) => a + b) / values.length;
  }

  static bool _isTrendDeclining(List<Map<String, dynamic>> progressRecords) {
    if (progressRecords.length < 2) {
      return false;
    }
    final sorted = progressRecords.toList()
      ..sort((a, b) {
        return _toInt(
          a['selected_semester'],
        ).compareTo(_toInt(b['selected_semester']));
      });
    final latest = _extractOverallAverage(sorted.last);
    final previous = _extractOverallAverage(sorted[sorted.length - 2]);
    return latest + 2 < previous;
  }

  static String _eventCaption(DateTime? date, String? description) {
    if (date != null) {
      final days = date.difference(DateTime.now()).inDays;
      if (days > 0) {
        return '$days days left';
      }
      if (days == 0) {
        return 'Today';
      }
    }
    return description?.trim().isNotEmpty == true
        ? description!.trim()
        : 'Stay updated on your academic milestones.';
  }

  static String _riskFromScore(double score) {
    if (score < 40) return 'High Risk (KT)';
    if (score < 60) return 'Needs Improvement';
    if (score < 75) return 'Average';
    return 'Strong';
  }

  static Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  static Map<String, double> _asDoubleMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, double>{};
    }
    return raw.map<String, double>((key, value) {
      return MapEntry(key.toString(), _toDouble(value));
    });
  }

  static Map<String, String> _asStringMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, String>{};
    }
    return raw.map<String, String>((key, value) {
      return MapEntry(key.toString(), value.toString());
    });
  }

  static double _toDouble(dynamic raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  static int _toInt(dynamic raw) {
    if (raw is num) {
      return raw.toInt();
    }
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  static DateTime _toDateTime(dynamic raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.now();
    }
    return DateTime.now();
  }

  static DateTime? _toNullableDateTime(dynamic raw) {
    if (raw == null) {
      return null;
    }
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw);
    }
    return null;
  }
}
