import '../models/academic_catalog.dart';
import '../models/assessment_defaults.dart';
import '../models/assessment_launch_config.dart';

class AssessmentRecommendation {
  final String id;
  final String entryPointId;
  final String title;
  final String summary;
  final String reason;
  final String priority;
  final List<String> focusAreas;
  final List<String> preferredSubjects;
  final List<String> preferredDifficulties;
  final List<String> analysisTags;
  final int questionCount;
  final double confidenceScore;
  final String adaptiveMode;

  const AssessmentRecommendation({
    required this.id,
    required this.entryPointId,
    required this.title,
    required this.summary,
    required this.reason,
    required this.priority,
    required this.focusAreas,
    this.preferredSubjects = const <String>[],
    this.preferredDifficulties = const <String>[],
    this.analysisTags = const <String>[],
    this.questionCount = AssessmentDefaults.defaultQuestionCount,
    this.confidenceScore = 0.0,
    this.adaptiveMode = 'balanced',
  });

  AssessmentLaunchConfig toLaunchConfig({
    String? course,
    String? classLevel,
    List<String> preferredSubjects = const <String>[],
  }) {
    final mergedSubjects = <String>[
      ...this.preferredSubjects,
      ...preferredSubjects,
    ];
    return AssessmentLaunchConfig(
      id: id,
      title: title,
      summary: summary,
      entryPointId: entryPointId,
      priority: priority,
      recommendedCourse: course,
      recommendedClassLevel: classLevel,
      focusAreas: focusAreas,
      preferredSubjects: AssessmentRecommendationService._dedupeStrings(
        mergedSubjects,
      ),
      preferredDifficulties: preferredDifficulties,
      analysisTags: analysisTags,
      questionCount: questionCount,
      adaptiveMode: adaptiveMode,
      reason: reason,
    );
  }
}

class AssessmentRecommendationSection {
  final String id;
  final String title;
  final String description;
  final List<AssessmentRecommendation> recommendations;

  const AssessmentRecommendationSection({
    required this.id,
    required this.title,
    required this.description,
    required this.recommendations,
  });
}

class AssessmentRecommendationService {
  static const String previousPerformanceSectionId = 'previous_performance';
  static const String overallPerformanceSectionId =
      previousPerformanceSectionId;
  static const String weakAreasSectionId = 'weak_areas';
  static const String recentTrendsSectionId = 'recent_trends';

  static List<AssessmentRecommendation> buildRecommendations({
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    String? currentClassLevel,
  }) {
    return buildRecommendationSections(
      assessmentRecords: assessmentRecords,
      academicProgressRecords: academicProgressRecords,
      currentClassLevel: currentClassLevel,
    ).expand((section) => section.recommendations).toList();
  }

  static List<AssessmentRecommendationSection> buildRecommendationSections({
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    String? currentClassLevel,
  }) {
    final normalizedClass = AcademicCatalog.normalizeClassLevel(
      currentClassLevel,
    );
    final scopedAssessments =
        assessmentRecords.where((record) {
          if (normalizedClass == null) {
            return true;
          }
          return AcademicCatalog.normalizeClassLevel(
                record['classLevel']?.toString(),
              ) ==
              normalizedClass;
        }).toList()..sort((a, b) {
          final aTs = a['timestamp']?.toString() ?? '';
          final bTs = b['timestamp']?.toString() ?? '';
          return bTs.compareTo(aTs);
        });
    final scopedProgress =
        academicProgressRecords.where((record) {
          if (normalizedClass == null) {
            return true;
          }
          return AcademicCatalog.normalizeClassLevel(
                record['selected_class']?.toString(),
              ) ==
              normalizedClass;
        }).toList()..sort((a, b) {
          final aTs = a['updatedAt']?.toString() ?? '';
          final bTs = b['updatedAt']?.toString() ?? '';
          return bTs.compareTo(aTs);
        });

    final profile = _buildProfile(
      assessments: scopedAssessments,
      progressRecords: scopedProgress,
      currentClassLevel: normalizedClass,
    );

    return [
      AssessmentRecommendationSection(
        id: previousPerformanceSectionId,
        title: 'Based on Previous Performance',
        description:
            'Adaptive recommendations built from past scores, performance trends, prediction outlook, and mastery signals.',
        recommendations: _dedupe([
          ..._buildPreviousPerformanceRecommendations(profile),
          ..._buildTrendRecommendations(profile),
        ]).take(4).toList(),
      ),
      AssessmentRecommendationSection(
        id: weakAreasSectionId,
        title: 'Based on Weak Areas',
        description:
            'Targeted assessments for low-scoring topics, recurring mistakes, and subject-risk signals.',
        recommendations: _buildWeakAreaRecommendations(profile),
      ),
    ];
  }

  static List<AssessmentRecommendation>
  _buildPreviousPerformanceRecommendations(_RecommendationProfile profile) {
    if (!profile.hasHistory) {
      return const [
        AssessmentRecommendation(
          id: 'baseline-assessment',
          entryPointId: previousPerformanceSectionId,
          title: 'Baseline Skills Assessment',
          summary:
              'Start with a broad AI baseline so future assessments can adapt to your strengths and weak areas.',
          reason:
              'No previous assessment history was found, so the system needs a first scored attempt.',
          priority: 'Start Here',
          focusAreas: <String>['Core concepts', 'Coverage', 'Accuracy'],
          preferredDifficulties: AssessmentDefaults.baselineDifficulties,
          analysisTags: <String>['baseline', 'discovery'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: 0.58,
          adaptiveMode: 'baseline',
        ),
      ];
    }

    final items = <AssessmentRecommendation>[
      AssessmentRecommendation(
        id: 'overall_performance_recalibration',
        entryPointId: previousPerformanceSectionId,
        title: profile.latestScore < 60
            ? 'Performance Recovery Assessment'
            : profile.latestScore >= 75
            ? 'Advanced Mastery Assessment'
            : 'Performance Recalibration Assessment',
        summary: profile.latestScore < 60
            ? 'Use a guided mixed-difficulty set to rebuild confidence and lift your next score band.'
            : profile.latestScore >= 75
            ? 'Push beyond your current level with a mastery-oriented assessment across your stronger subjects.'
            : 'Balance reinforcement and stretch practice with a targeted but broad reassessment.',
        reason:
            'Current performance ${profile.performanceBandLabel.toLowerCase()} with recent score ${profile.latestScore.toStringAsFixed(1)}% and final prediction ${profile.finalPredictionBand}.',
        priority: _priorityForScore(profile.latestScore),
        focusAreas: _dedupeStrings([
          ...profile.priorityWeakAreas.take(2),
          ...profile.strongAreas.take(2),
          'Performance band ${profile.performanceBandLabel}',
        ]),
        preferredSubjects: _dedupeStrings([
          ...profile.prioritySubjects.take(3),
          ...profile.recentSubjects.take(2),
        ]),
        preferredDifficulties: _difficultiesForProfile(profile),
        analysisTags: [
          profile.performanceBandLabel,
          profile.trendLabel,
          profile.finalPredictionBand,
        ],
        questionCount: _questionCountForProfile(
          profile,
          boostForWeakness: false,
        ),
        confidenceScore: profile.confidenceScore,
        adaptiveMode: 'overall_performance',
      ),
    ];

    if (profile.strongAreas.isNotEmpty && profile.latestScore >= 70) {
      items.add(
        AssessmentRecommendation(
          id: 'overall_growth_builder',
          entryPointId: previousPerformanceSectionId,
          title: 'Growth Builder Assessment',
          summary:
              'Protect your current strengths while still widening coverage across higher-value topics.',
          reason:
              'Strong areas in ${profile.strongAreas.take(2).join(' and ')} suggest you can handle a slightly tougher adaptive mix.',
          priority: 'Growth',
          focusAreas: _dedupeStrings([
            ...profile.strongAreas.take(3),
            'Retention',
            'Higher-order problem solving',
          ]),
          preferredSubjects: _dedupeStrings(
            profile.prioritySubjects.take(3).toList(),
          ),
          preferredDifficulties: AssessmentDefaults.stretchDifficulties,
          analysisTags: const <String>['growth', 'mastery'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: (profile.confidenceScore + 0.08).clamp(0.0, 0.99),
          adaptiveMode: 'stretch',
        ),
      );
    }

    return _dedupe(items).take(3).toList();
  }

  static List<AssessmentRecommendation> _buildWeakAreaRecommendations(
    _RecommendationProfile profile,
  ) {
    if (!profile.hasHistory) {
      return const [
        AssessmentRecommendation(
          id: 'weak_area_discovery',
          entryPointId: weakAreasSectionId,
          title: 'Weak Area Discovery Assessment',
          summary:
              'Use a guided discovery set to reveal the topics that need the most support.',
          reason:
              'Weak-area targeting becomes more accurate after the first scored attempt.',
          priority: 'Recommended',
          focusAreas: <String>['Topic discovery', 'Accuracy'],
          preferredDifficulties: <String>['Medium', 'Hard'],
          analysisTags: <String>['discovery', 'weak-area-map'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: 0.54,
          adaptiveMode: 'discovery',
        ),
      ];
    }

    final weakFocus = profile.priorityWeakAreas.isEmpty
        ? <String>['Coverage gaps', 'Accuracy']
        : profile.priorityWeakAreas;
    final items = <AssessmentRecommendation>[
      AssessmentRecommendation(
        id: 'weak_area_targeted_recovery',
        entryPointId: weakAreasSectionId,
        title: 'Targeted Recovery Assessment',
        summary:
            'Concentrate on ${weakFocus.take(2).join(' and ')} with a corrective assessment mix built from your weakest signals.',
        reason:
            'Recent results repeatedly flagged ${weakFocus.take(2).join(' and ')} as low-scoring or high-risk.',
        priority: profile.latestScore < 60 ? 'High Priority' : 'Recommended',
        focusAreas: weakFocus.take(4).toList(),
        preferredSubjects: _dedupeStrings(
          profile.prioritySubjects.take(4).toList(),
        ),
        preferredDifficulties: const <String>['Medium', 'Hard'],
        analysisTags: const <String>['weak-area', 'recovery'],
        questionCount: _questionCountForProfile(
          profile,
          boostForWeakness: true,
        ),
        confidenceScore: (profile.confidenceScore + 0.1).clamp(0.0, 0.99),
        adaptiveMode: 'weak_area_recovery',
      ),
      AssessmentRecommendation(
        id: 'weak_area_accuracy_repair',
        entryPointId: weakAreasSectionId,
        title: 'Accuracy Repair Assessment',
        summary:
            'Use a shorter precision set to improve correctness before increasing speed or difficulty.',
        reason:
            'Your profile shows weak-topic errors that are more likely accuracy-related than coverage-related.',
        priority: 'Recommended',
        focusAreas: _dedupeStrings([
          ...weakFocus.take(3),
          'Accuracy',
          'Concept retention',
        ]),
        preferredSubjects: _dedupeStrings(
          profile.prioritySubjects.take(3).toList(),
        ),
        preferredDifficulties: const <String>['Medium', 'Hard'],
        analysisTags: const <String>['accuracy', 'repair'],
        questionCount: AssessmentDefaults.shortQuestionCount,
        confidenceScore: profile.confidenceScore,
        adaptiveMode: 'precision_repair',
      ),
    ];

    if (profile.strongAreas.isNotEmpty) {
      items.add(
        AssessmentRecommendation(
          id: 'weak_area_bridge_builder',
          entryPointId: weakAreasSectionId,
          title: 'Bridge Builder Assessment',
          summary:
              'Blend strong and weak topics so recovery practice stays engaging while correcting the most urgent gaps.',
          reason:
              'Pairing strong areas like ${profile.strongAreas.first} with weaker topics can improve retention and confidence.',
          priority: 'Personalized',
          focusAreas: _dedupeStrings([
            ...weakFocus.take(2),
            ...profile.strongAreas.take(2),
          ]),
          preferredSubjects: _dedupeStrings([
            ...profile.prioritySubjects.take(2),
            ...profile.strongAreas.take(2),
          ]),
          preferredDifficulties: const <String>['Medium', 'Hard'],
          analysisTags: const <String>['bridge', 'motivation'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: (profile.confidenceScore - 0.04).clamp(0.0, 0.99),
          adaptiveMode: 'bridged_recovery',
        ),
      );
    }

    return _dedupe(items).take(3).toList();
  }

  static List<AssessmentRecommendation> _buildTrendRecommendations(
    _RecommendationProfile profile,
  ) {
    if (!profile.hasHistory) {
      return const [
        AssessmentRecommendation(
          id: 'trend_baseline_monitor',
          entryPointId: previousPerformanceSectionId,
          title: 'Trend Baseline Assessment',
          summary:
              'Create your first measurable trend point so future recommendations can react to momentum.',
          reason:
              'Trend analysis needs at least one completed assessment and one progress record.',
          priority: 'Recommended',
          focusAreas: <String>['Baseline trend', 'Consistency'],
          preferredDifficulties: AssessmentDefaults.baselineDifficulties,
          analysisTags: <String>['trend-baseline'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: 0.5,
          adaptiveMode: 'trend_baseline',
        ),
      ];
    }

    final items = <AssessmentRecommendation>[];
    if (profile.trendDelta <= -4) {
      items.add(
        AssessmentRecommendation(
          id: 'trend_stability_recovery',
          entryPointId: previousPerformanceSectionId,
          title: 'Trend Stability Assessment',
          summary:
              'Arrest the recent decline with a balanced reassessment before it compounds into weaker predictions.',
          reason:
              'Recent trend dropped by ${profile.trendDelta.abs().toStringAsFixed(1)} points, which signals unstable retention or execution.',
          priority: 'High Priority',
          focusAreas: _dedupeStrings([
            ...profile.priorityWeakAreas.take(2),
            'Consistency',
            'Trend recovery',
          ]),
          preferredSubjects: _dedupeStrings(
            profile.prioritySubjects.take(3).toList(),
          ),
          preferredDifficulties: AssessmentDefaults.baselineDifficulties,
          analysisTags: const <String>['trend', 'declining'],
          questionCount: AssessmentDefaults.extendedQuestionCount,
          confidenceScore: (profile.confidenceScore + 0.12).clamp(0.0, 0.99),
          adaptiveMode: 'trend_recovery',
        ),
      );
    } else if (profile.trendDelta >= 4) {
      items.add(
        AssessmentRecommendation(
          id: 'trend_momentum_builder',
          entryPointId: previousPerformanceSectionId,
          title: 'Momentum Builder Assessment',
          summary:
              'Capitalize on recent improvement with a slightly harder adaptive set while your momentum is positive.',
          reason:
              'Recent performance improved by ${profile.trendDelta.toStringAsFixed(1)} points, which is a good time to reinforce progress.',
          priority: 'Growth',
          focusAreas: _dedupeStrings([
            ...profile.strongAreas.take(2),
            'Retention under pressure',
            'Momentum',
          ]),
          preferredSubjects: _dedupeStrings(
            profile.prioritySubjects.take(3).toList(),
          ),
          preferredDifficulties: AssessmentDefaults.stretchDifficulties,
          analysisTags: const <String>['trend', 'improving'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: (profile.confidenceScore + 0.06).clamp(0.0, 0.99),
          adaptiveMode: 'momentum',
        ),
      );
    } else {
      items.add(
        AssessmentRecommendation(
          id: 'trend_consistency_monitor',
          entryPointId: previousPerformanceSectionId,
          title: 'Consistency Monitor Assessment',
          summary:
              'Use a moderate adaptive set to confirm whether your current performance level is stable or drifting.',
          reason:
              'Recent trend is relatively flat, so the next assessment should detect hidden changes before they grow.',
          priority: 'Recommended',
          focusAreas: _dedupeStrings([
            ...profile.priorityWeakAreas.take(2),
            'Consistency',
            'Trend validation',
          ]),
          preferredSubjects: _dedupeStrings(
            profile.prioritySubjects.take(3).toList(),
          ),
          preferredDifficulties: _difficultiesForProfile(profile),
          analysisTags: const <String>['trend', 'stable'],
          questionCount: AssessmentDefaults.defaultQuestionCount,
          confidenceScore: profile.confidenceScore,
          adaptiveMode: 'consistency_monitor',
        ),
      );
    }

    items.add(
      AssessmentRecommendation(
        id: 'trend_recent_focus_refresh',
        entryPointId: previousPerformanceSectionId,
        title: 'Recent Focus Refresh Assessment',
        summary:
            'Refresh the subjects most involved in your last few attempts so the recommendation engine can track directional change more accurately.',
        reason:
            'Recent subjects ${profile.recentSubjects.take(2).join(' and ')} are contributing most to your current trend signal.',
        priority: 'Personalized',
        focusAreas: _dedupeStrings([
          ...profile.priorityWeakAreas.take(2),
          ...profile.recentSubjects.take(2),
        ]),
        preferredSubjects: _dedupeStrings(
          profile.recentSubjects.take(4).toList(),
        ),
        preferredDifficulties: _difficultiesForProfile(profile),
        analysisTags: <String>[profile.trendLabel, 'recent-focus'],
        questionCount: AssessmentDefaults.mediumQuestionCount,
        confidenceScore: (profile.confidenceScore - 0.02).clamp(0.0, 0.99),
        adaptiveMode: 'recent_focus',
      ),
    );

    return _dedupe(items).take(3).toList();
  }

  static _RecommendationProfile _buildProfile({
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> progressRecords,
    required String? currentClassLevel,
  }) {
    final latestAssessment = assessments.isEmpty ? null : assessments.first;
    final previousAssessment = assessments.length > 1 ? assessments[1] : null;
    final latestProgress = progressRecords.isEmpty
        ? null
        : progressRecords.first;
    final latestScore = _toDouble(
      latestAssessment?['percentageScore'] ?? latestAssessment?['score'],
    );
    final previousScore = _toDouble(
      previousAssessment?['percentageScore'] ?? previousAssessment?['score'],
    );
    final classTestPrediction = _asMap(
      latestAssessment?['classTestPrediction'],
    );
    final finalMarksPrediction = _asMap(
      latestAssessment?['finalMarksPrediction'],
    );
    final progressSource = _progressSource(latestProgress);
    final subjectRisk = _asStringMap(progressSource['subject_risk']);
    final subjectPercentages = _asDoubleMap(progressSource['percentages']);

    final recurringWeakAreas = <String, int>{};
    final recurringSubjects = <String, int>{};
    for (final record in assessments.take(5)) {
      for (final weakArea in _toStringList(
        record['weakAreas'] ?? record['improvementAreas'],
      )) {
        recurringWeakAreas[weakArea] = (recurringWeakAreas[weakArea] ?? 0) + 1;
      }
      for (final subject in _toStringList(record['subjects'])) {
        recurringSubjects[subject] = (recurringSubjects[subject] ?? 0) + 1;
      }
      for (final subject in _extractSubjectsFromQuestionReview(record)) {
        recurringSubjects[subject] = (recurringSubjects[subject] ?? 0) + 1;
      }
    }

    final weakAreas = _toStringList(
      latestAssessment?['weakAreas'] ?? latestAssessment?['improvementAreas'],
    );
    final strongAreas = _toStringList(
      latestAssessment?['strongestAreas'] ?? latestAssessment?['strongAreas'],
    );
    final riskSubjects = subjectRisk.entries
        .where((entry) {
          final normalized = entry.value.toLowerCase();
          return normalized.contains('high') || normalized.contains('need');
        })
        .map((entry) => entry.key)
        .toList();
    final lowScoreSubjects = subjectPercentages.entries
        .where((entry) => entry.value < 60)
        .map((entry) => entry.key)
        .toList();
    final priorityWeakAreas = _rankByFrequency(recurringWeakAreas, weakAreas);
    final prioritySubjects = _dedupeStrings([
      ...riskSubjects,
      ...lowScoreSubjects,
      ..._rankByFrequency(recurringSubjects, const <String>[]),
      ...weakAreas,
    ]);
    final recentSubjects = _dedupeStrings([
      ..._toStringList(latestAssessment?['subjects']),
      ..._extractSubjectsFromQuestionReview(latestAssessment),
      ...prioritySubjects,
    ]);

    final trendDelta = _trendDelta(progressRecords, assessments);
    final finalPredictionValue = _toDouble(
      finalMarksPrediction?['predictedPercentage'] ??
          _asMap(progressSource['performance'])?['average_percentage'],
    );
    final classTestValue = _toDouble(
      classTestPrediction?['predictedPercentage'] ??
          latestAssessment?['percentageScore'] ??
          latestAssessment?['score'],
    );

    return _RecommendationProfile(
      currentClassLevel: currentClassLevel,
      hasHistory: assessments.isNotEmpty || progressRecords.isNotEmpty,
      latestScore: latestScore,
      previousScore: previousScore,
      trendDelta: trendDelta,
      weakAreas: weakAreas,
      strongAreas: strongAreas,
      priorityWeakAreas: priorityWeakAreas,
      prioritySubjects: prioritySubjects,
      recentSubjects: recentSubjects,
      classTestPredictionValue: classTestValue,
      finalPredictionValue: finalPredictionValue,
      classTestPredictionBand:
          classTestPrediction?['predictionBand']?.toString() ?? 'Pending',
      finalPredictionBand:
          finalMarksPrediction?['predictionBand']?.toString() ??
          progressSource['prediction_result']?.toString() ??
          'Pending',
      confidenceScore: _confidenceScore(
        assessments: assessments,
        progressRecords: progressRecords,
      ),
    );
  }

  static List<String> _rankByFrequency(
    Map<String, int> source,
    List<String> preferred,
  ) {
    final scores = <String, int>{};
    for (final item in preferred) {
      scores[item] = (scores[item] ?? 0) + 3;
    }
    for (final entry in source.entries) {
      scores[entry.key] = (scores[entry.key] ?? 0) + entry.value;
    }
    final ranked = scores.entries.toList()
      ..sort((a, b) {
        final scoreCompare = b.value.compareTo(a.value);
        if (scoreCompare != 0) {
          return scoreCompare;
        }
        return a.key.compareTo(b.key);
      });
    return ranked.map((entry) => entry.key).toList();
  }

  static List<String> _extractSubjectsFromQuestionReview(
    Map<String, dynamic>? record,
  ) {
    if (record == null) {
      return const <String>[];
    }
    final review = record['questionReview'];
    if (review is! Iterable) {
      return const <String>[];
    }
    final subjects = <String>[];
    for (final item in review) {
      if (item is! Map) {
        continue;
      }
      final subject = item['subject']?.toString().trim();
      if (subject != null && subject.isNotEmpty) {
        subjects.add(subject);
      }
    }
    return _dedupeStrings(subjects);
  }

  static double _trendDelta(
    List<Map<String, dynamic>> progressRecords,
    List<Map<String, dynamic>> assessments,
  ) {
    if (progressRecords.length >= 2) {
      final latest = _averagePercentage(progressRecords[0]);
      final previous = _averagePercentage(progressRecords[1]);
      if (latest > 0 || previous > 0) {
        return latest - previous;
      }
    }
    if (assessments.length >= 2) {
      final latest = _toDouble(
        assessments[0]['percentageScore'] ?? assessments[0]['score'],
      );
      final previous = _toDouble(
        assessments[1]['percentageScore'] ?? assessments[1]['score'],
      );
      return latest - previous;
    }
    return 0.0;
  }

  static double _confidenceScore({
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> progressRecords,
  }) {
    final evidenceCount =
        assessments.take(5).length + progressRecords.take(3).length;
    final score = 0.45 + (evidenceCount * 0.08);
    return score.clamp(0.45, 0.96);
  }

  static List<String> _difficultiesForProfile(_RecommendationProfile profile) {
    if (profile.latestScore < 55 || profile.trendDelta <= -4) {
      return const <String>['Medium'];
    }
    if (profile.latestScore >= 75 && profile.trendDelta >= 0) {
      return AssessmentDefaults.stretchDifficulties;
    }
    return const <String>['Medium', 'Hard'];
  }

  static int _questionCountForProfile(
    _RecommendationProfile profile, {
    required bool boostForWeakness,
  }) {
    var count = profile.latestScore < 60
        ? AssessmentDefaults.extendedQuestionCount
        : AssessmentDefaults.defaultQuestionCount;
    if (boostForWeakness && profile.priorityWeakAreas.length >= 2) {
      count += 2;
    }
    if (profile.trendDelta >= 5) {
      count -= 1;
    }
    return count.clamp(AssessmentDefaults.shortQuestionCount, 14);
  }

  static String _priorityForScore(double score) {
    if (score < 55) {
      return 'High Priority';
    }
    if (score >= 75) {
      return 'Growth';
    }
    return 'Recommended';
  }

  static List<AssessmentRecommendation> _dedupe(
    List<AssessmentRecommendation> items,
  ) {
    final ids = <String>{};
    return items.where((item) => ids.add(item.id)).toList();
  }

  static List<String> _dedupeStrings(List<String> items) {
    final seen = <String>{};
    final cleaned = <String>[];
    for (final item in items) {
      final trimmed = item.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final key = trimmed.toLowerCase();
      if (seen.add(key)) {
        cleaned.add(trimmed);
      }
    }
    return cleaned;
  }

  static List<String> _toStringList(dynamic raw) {
    if (raw is! Iterable) {
      return const <String>[];
    }
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static double _toDouble(dynamic raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  static double _averagePercentage(Map<String, dynamic> record) {
    final source = _progressSource(record);
    final performance = _asMap(source['performance']);
    final value = performance?['average_percentage'];
    if (value is num) {
      return value.toDouble();
    }
    return 0.0;
  }

  static Map<String, dynamic> _progressSource(Map<String, dynamic>? record) {
    if (record == null) {
      return const <String, dynamic>{};
    }
    final step2 = _asMap(record['step2_data']);
    final step1 = _asMap(record['step1_data']);
    return step2 ?? step1 ?? const <String, dynamic>{};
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

  static Map<String, String> _asStringMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, String>{};
    }
    return raw.map<String, String>((key, value) {
      return MapEntry(key.toString(), value.toString());
    });
  }

  static Map<String, double> _asDoubleMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, double>{};
    }
    return raw.map<String, double>((key, value) {
      return MapEntry(key.toString(), _toDouble(value));
    });
  }
}

class _RecommendationProfile {
  final String? currentClassLevel;
  final bool hasHistory;
  final double latestScore;
  final double previousScore;
  final double trendDelta;
  final List<String> weakAreas;
  final List<String> strongAreas;
  final List<String> priorityWeakAreas;
  final List<String> prioritySubjects;
  final List<String> recentSubjects;
  final double classTestPredictionValue;
  final double finalPredictionValue;
  final String classTestPredictionBand;
  final String finalPredictionBand;
  final double confidenceScore;

  const _RecommendationProfile({
    required this.currentClassLevel,
    required this.hasHistory,
    required this.latestScore,
    required this.previousScore,
    required this.trendDelta,
    required this.weakAreas,
    required this.strongAreas,
    required this.priorityWeakAreas,
    required this.prioritySubjects,
    required this.recentSubjects,
    required this.classTestPredictionValue,
    required this.finalPredictionValue,
    required this.classTestPredictionBand,
    required this.finalPredictionBand,
    required this.confidenceScore,
  });

  String get trendLabel {
    if (trendDelta <= -4) {
      return 'Declining';
    }
    if (trendDelta >= 4) {
      return 'Improving';
    }
    return 'Stable';
  }

  String get performanceBandLabel {
    if (latestScore >= 75) {
      return 'Strong';
    }
    if (latestScore >= 60) {
      return 'Developing';
    }
    if (hasHistory) {
      return 'At Risk';
    }
    return 'Baseline';
  }
}
