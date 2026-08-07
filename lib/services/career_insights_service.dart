import '../models/academic_catalog.dart';
import 'performance_analytics_service.dart';

class CareerGrowthPoint {
  final String id;
  final String label;
  final double score;

  const CareerGrowthPoint({
    required this.id,
    required this.label,
    required this.score,
  });
}

class CareerSkillInsight {
  final String subject;
  final double score;
  final bool isStrong;
  final bool needsWork;

  const CareerSkillInsight({
    required this.subject,
    required this.score,
    required this.isStrong,
    required this.needsWork,
  });
}

class CareerRecommendation {
  final String id;
  final String name;
  final String summary;
  final double score;
  final List<String> strongMatches;
  final List<String> improvementAreas;
  final List<String> suggestedActions;

  const CareerRecommendation({
    required this.id,
    required this.name,
    required this.summary,
    required this.score,
    required this.strongMatches,
    required this.improvementAreas,
    required this.suggestedActions,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'summary': summary,
      'score': score,
      'strongMatches': strongMatches,
      'improvementAreas': improvementAreas,
      'suggestedActions': suggestedActions,
    };
  }
}

class CareerInsightsSnapshot {
  final String? activeClassLevel;
  final List<CareerGrowthPoint> growthPoints;
  final List<CareerSkillInsight> skillInsights;
  final List<String> strongAreas;
  final List<String> weakAreas;
  final List<String> interestSignals;
  final List<CareerRecommendation> recommendations;

  const CareerInsightsSnapshot({
    required this.activeClassLevel,
    required this.growthPoints,
    required this.skillInsights,
    required this.strongAreas,
    required this.weakAreas,
    required this.interestSignals,
    required this.recommendations,
  });

  Map<String, dynamic> toMap() {
    return {
      'activeClassLevel': activeClassLevel,
      'growthPoints': growthPoints
          .map(
            (point) => {
              'id': point.id,
              'label': point.label,
              'score': point.score,
            },
          )
          .toList(),
      'skillInsights': skillInsights
          .map(
            (skill) => {
              'subject': skill.subject,
              'score': skill.score,
              'isStrong': skill.isStrong,
              'needsWork': skill.needsWork,
            },
          )
          .toList(),
      'strongAreas': strongAreas,
      'weakAreas': weakAreas,
      'interestSignals': interestSignals,
      'recommendations': recommendations.map((item) => item.toMap()).toList(),
    };
  }
}

class CareerInsightsService {
  static const List<_CareerProfile> _profiles = [
    _CareerProfile(
      id: 'software_development',
      name: 'Software Development',
      summary:
          'Fits learners showing strength in programming logic, application building, and implementation-focused subjects.',
      keywords: [
        'programming',
        'programming basics',
        'data structures',
        'oop',
        'software',
        'web',
        'mobile',
        'application',
        'project',
        'flutter',
      ],
      suggestedActions: [
        'Build small apps and coding projects every week.',
        'Practice data structures and problem solving consistently.',
        'Use timed coding assessments to track implementation speed.',
      ],
    ),
    _CareerProfile(
      id: 'data_analysis',
      name: 'Data Analysis',
      summary:
          'Strong fit for users performing well in math, data handling, SQL, and pattern-based reasoning.',
      keywords: [
        'mathematics',
        'statistics',
        'dbms',
        'database',
        'sql',
        'data',
        'analysis',
        'excel',
        'report',
      ],
      suggestedActions: [
        'Strengthen SQL, spreadsheet, and dashboard-reporting workflows.',
        'Practice interpreting trends from structured datasets.',
        'Take assessments involving quantitative reasoning and DB concepts.',
      ],
    ),
    _CareerProfile(
      id: 'networking_cloud',
      name: 'Networking & Cloud',
      summary:
          'Recommended when networking systems, infrastructure topics, and operational thinking are strong.',
      keywords: [
        'network',
        'networks',
        'operating systems',
        'cloud',
        'linux',
        'security',
        'cyber',
        'devops',
        'infrastructure',
      ],
      suggestedActions: [
        'Practice networking fundamentals and system troubleshooting.',
        'Study cloud deployment basics and operating-system concepts.',
        'Use scenario-based assessments to improve reliability thinking.',
      ],
    ),
    _CareerProfile(
      id: 'ai_ml',
      name: 'AI / ML',
      summary:
          'Best for learners with strong analytical subjects, data reasoning, and higher quantitative confidence.',
      keywords: [
        'mathematics',
        'statistics',
        'python',
        'data',
        'machine learning',
        'ml',
        'ai',
        'analysis',
        'algorithm',
      ],
      suggestedActions: [
        'Build a strong base in math, statistics, and data preparation.',
        'Practice model-thinking with data analysis exercises.',
        'Take adaptive assessments in logic-heavy and analytical subjects.',
      ],
    ),
    _CareerProfile(
      id: 'ui_ux_product',
      name: 'UI / UX & Product',
      summary:
          'Useful for users who show balanced performance in project work, design-oriented subjects, and user-focused thinking.',
      keywords: [
        'ui',
        'ux',
        'design',
        'mobile',
        'web',
        'project',
        'product',
        'frontend',
      ],
      suggestedActions: [
        'Create interface mockups and turn them into working screens.',
        'Review usability patterns along with frontend implementation.',
        'Balance design practice with product-thinking case studies.',
      ],
    ),
  ];

  static CareerInsightsSnapshot buildSnapshot({
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    required String? currentClassLevel,
  }) {
    final dashboard = PerformanceAnalyticsService.buildDashboardData(
      assessmentRecords: assessmentRecords,
      academicProgressRecords: academicProgressRecords,
      currentClassLevel: currentClassLevel,
      benchmarkRecords: const <Map<String, dynamic>>[],
    );

    final subjectScores = _aggregateSubjectScores(
      academicProgressRecords: academicProgressRecords,
      currentClassLevel: currentClassLevel,
    );
    final strongAreas = _dedupeStrings([
      ...dashboard.areaAnalysis.strongAreas,
      ..._assessmentStrings(
        assessmentRecords,
        currentClassLevel: currentClassLevel,
        fieldNames: const ['strongestAreas', 'strongAreas'],
      ),
    ]);
    final weakAreas = _dedupeStrings([
      ...dashboard.areaAnalysis.weakAreas,
      ..._assessmentStrings(
        assessmentRecords,
        currentClassLevel: currentClassLevel,
        fieldNames: const ['weakAreas', 'improvementAreas'],
      ),
    ]);
    final interestSignals = _dedupeStrings([
      ..._assessmentStrings(
        assessmentRecords,
        currentClassLevel: currentClassLevel,
        fieldNames: const ['interestInsights', 'subjects'],
      ),
      ..._subjectsFromQuestionReview(
        assessmentRecords,
        currentClassLevel: currentClassLevel,
      ),
      ...subjectScores.keys,
    ]);

    final growthPoints = _buildGrowthPoints(dashboard);
    final skillInsights = subjectScores.entries
        .map(
          (entry) => CareerSkillInsight(
            subject: entry.key,
            score: entry.value,
            isStrong: entry.value >= 75,
            needsWork: entry.value < 60,
          ),
        )
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final recommendations = _profiles
        .map(
          (profile) => _buildRecommendation(
            profile: profile,
            subjectScores: subjectScores,
            strongAreas: strongAreas,
            weakAreas: weakAreas,
            interestSignals: interestSignals,
            trendDelta: _trendDelta(growthPoints),
          ),
        )
        .where((item) => item.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final fallbackRecommendations = recommendations.isNotEmpty
        ? recommendations
        : _profiles
              .take(3)
              .map(
                (profile) => CareerRecommendation(
                  id: profile.id,
                  name: profile.name,
                  summary: profile.summary,
                  score: 40,
                  strongMatches: strongAreas.take(2).toList(),
                  improvementAreas: weakAreas.take(2).toList(),
                  suggestedActions: profile.suggestedActions,
                ),
              )
              .toList();

    return CareerInsightsSnapshot(
      activeClassLevel: AcademicCatalog.normalizeClassLevel(currentClassLevel),
      growthPoints: growthPoints,
      skillInsights: skillInsights.take(6).toList(),
      strongAreas: strongAreas,
      weakAreas: weakAreas,
      interestSignals: interestSignals.take(8).toList(),
      recommendations: fallbackRecommendations.take(4).toList(),
    );
  }

  static CareerRecommendation? recommendationById(
    CareerInsightsSnapshot snapshot,
    String? careerId,
  ) {
    if (careerId == null || careerId.trim().isEmpty) {
      return snapshot.recommendations.isEmpty ? null : snapshot.recommendations.first;
    }
    for (final recommendation in snapshot.recommendations) {
      if (recommendation.id == careerId) {
        return recommendation;
      }
    }
    return snapshot.recommendations.isEmpty ? null : snapshot.recommendations.first;
  }

  static Map<String, double> _aggregateSubjectScores({
    required List<Map<String, dynamic>> academicProgressRecords,
    required String? currentClassLevel,
  }) {
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      currentClassLevel,
    );
    final totals = <String, double>{};
    final counts = <String, int>{};

    for (final record in academicProgressRecords) {
      final recordClass = AcademicCatalog.normalizeClassLevel(
        record['selected_class']?.toString(),
      );
      if (normalizedClassLevel != null && recordClass != normalizedClassLevel) {
        continue;
      }
      final step2 = _asMap(record['step2_data']);
      final step1 = _asMap(record['step1_data']);
      final source = step2 ?? step1;
      final percentages = _asDoubleMap(source?['percentages']);
      percentages.forEach((subject, score) {
        totals[subject] = (totals[subject] ?? 0) + score;
        counts[subject] = (counts[subject] ?? 0) + 1;
      });
    }

    final averages = <String, double>{};
    totals.forEach((subject, total) {
      final count = counts[subject] ?? 1;
      averages[subject] = total / count;
    });
    return averages;
  }

  static List<String> _assessmentStrings(
    List<Map<String, dynamic>> records, {
    required String? currentClassLevel,
    required List<String> fieldNames,
  }) {
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      currentClassLevel,
    );
    final out = <String>[];
    for (final record in records) {
      final recordClass = AcademicCatalog.normalizeClassLevel(
        record['classLevel']?.toString(),
      );
      if (normalizedClassLevel != null && recordClass != normalizedClassLevel) {
        continue;
      }
      for (final field in fieldNames) {
        out.addAll(_toStringList(record[field]));
        final metrics = _asMap(record['performanceMetrics']);
        out.addAll(_toStringList(metrics?[field]));
      }
    }
    return _dedupeStrings(out);
  }

  static List<String> _subjectsFromQuestionReview(
    List<Map<String, dynamic>> records, {
    required String? currentClassLevel,
  }) {
    final normalizedClassLevel = AcademicCatalog.normalizeClassLevel(
      currentClassLevel,
    );
    final out = <String>[];
    for (final record in records) {
      final recordClass = AcademicCatalog.normalizeClassLevel(
        record['classLevel']?.toString(),
      );
      if (normalizedClassLevel != null && recordClass != normalizedClassLevel) {
        continue;
      }
      final review = record['questionReview'];
      if (review is! Iterable) {
        continue;
      }
      for (final item in review) {
        if (item is! Map) {
          continue;
        }
        final subject = item['subject']?.toString().trim();
        if (subject != null && subject.isNotEmpty) {
          out.add(subject);
        }
      }
    }
    return _dedupeStrings(out);
  }

  static List<CareerGrowthPoint> _buildGrowthPoints(
    PerformanceDashboardData dashboard,
  ) {
    final semesterPoints = dashboard.semesterTrend
        .where((point) => point.hasData && point.averageScore > 0)
        .map(
          (point) => CareerGrowthPoint(
            id: point.semesterId,
            label: point.label,
            score: point.averageScore,
          ),
        )
        .toList();
    if (semesterPoints.isNotEmpty) {
      return semesterPoints;
    }
    return dashboard.assessmentTrend
        .map(
          (point) => CareerGrowthPoint(
            id: point.id,
            label: point.label,
            score: point.score,
          ),
        )
        .toList();
  }

  static CareerRecommendation _buildRecommendation({
    required _CareerProfile profile,
    required Map<String, double> subjectScores,
    required List<String> strongAreas,
    required List<String> weakAreas,
    required List<String> interestSignals,
    required double trendDelta,
  }) {
    final strongMatches = <String>[];
    final improvementAreas = <String>[];
    var score = 0.0;

    for (final area in strongAreas) {
      if (_matchesProfile(area, profile.keywords)) {
        strongMatches.add(area);
        score += 20;
      }
    }

    subjectScores.forEach((subject, subjectScore) {
      if (!_matchesProfile(subject, profile.keywords)) {
        return;
      }
      if (subjectScore >= 75) {
        strongMatches.add(subject);
        score += 18;
      } else if (subjectScore >= 60) {
        score += 10;
      } else {
        improvementAreas.add(subject);
        score -= 4;
      }
    });

    for (final interest in interestSignals) {
      if (_matchesProfile(interest, profile.keywords)) {
        score += 8;
      }
    }

    for (final area in weakAreas) {
      if (_matchesProfile(area, profile.keywords)) {
        improvementAreas.add(area);
        score -= 10;
      }
    }

    if (trendDelta > 0) {
      score += 6;
    } else if (trendDelta < 0) {
      score -= 4;
    }

    final normalizedScore = score.clamp(0, 100).toDouble();
    return CareerRecommendation(
      id: profile.id,
      name: profile.name,
      summary: profile.summary,
      score: normalizedScore,
      strongMatches: _dedupeStrings(strongMatches).take(4).toList(),
      improvementAreas: _dedupeStrings(improvementAreas).take(4).toList(),
      suggestedActions: profile.suggestedActions,
    );
  }

  static bool _matchesProfile(String input, List<String> keywords) {
    final normalized = _normalize(input);
    if (normalized.isEmpty) {
      return false;
    }
    for (final keyword in keywords) {
      final normalizedKeyword = _normalize(keyword);
      if (normalized.contains(normalizedKeyword) ||
          normalizedKeyword.contains(normalized)) {
        return true;
      }
    }
    return false;
  }

  static double _trendDelta(List<CareerGrowthPoint> points) {
    if (points.length < 2) {
      return 0.0;
    }
    return points.last.score - points.first.score;
  }

  static String _normalize(String raw) {
    return raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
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
      final parsed = value is num ? value.toDouble() : double.tryParse('$value') ?? 0.0;
      return MapEntry(key.toString(), parsed);
    });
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

  static List<String> _dedupeStrings(Iterable<String> values) {
    final seen = <String>{};
    final out = <String>[];
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final key = _normalize(trimmed);
      if (!seen.add(key)) {
        continue;
      }
      out.add(trimmed);
    }
    return out;
  }
}

class _CareerProfile {
  final String id;
  final String name;
  final String summary;
  final List<String> keywords;
  final List<String> suggestedActions;

  const _CareerProfile({
    required this.id,
    required this.name,
    required this.summary,
    required this.keywords,
    required this.suggestedActions,
  });
}
