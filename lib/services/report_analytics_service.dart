import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/academic_catalog.dart';
import '../models/report_snapshot.dart';
import 'performance_analytics_service.dart';

class ReportAnalyticsService {
  static ReportSnapshot buildSnapshot({
    required Map<String, dynamic> userData,
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    required List<Map<String, dynamic>> benchmarkRecords,
    List<Map<String, dynamic>> predictionRecords = const <Map<String, dynamic>>[],
    required String? currentCourse,
    required String? currentClassLevel,
    required int? selectedSemester,
  }) {
    final normalizedCourse =
        AcademicCatalog.normalizeCourse(currentCourse) ?? 'IT';
    final normalizedClass =
        AcademicCatalog.normalizeClassLevel(currentClassLevel) ?? 'FY';
    final dashboardData = PerformanceAnalyticsService.buildDashboardData(
      assessmentRecords: assessmentRecords,
      academicProgressRecords: academicProgressRecords,
      currentClassLevel: normalizedClass,
      benchmarkRecords: benchmarkRecords,
      predictionRecords: predictionRecords,
    );

    final scopedProgress =
        academicProgressRecords.where((record) {
          return AcademicCatalog.normalizeClassLevel(
                record['selected_class']?.toString(),
              ) ==
              normalizedClass;
        }).toList()..sort(
          (a, b) => _toDateTime(
            b['updatedAt'],
          ).compareTo(_toDateTime(a['updatedAt'])),
        );

    final focusedSemester = _resolveFocusedSemester(
      dashboardData: dashboardData,
      selectedSemester: selectedSemester,
    );
    final focusProgressRecord = _resolveFocusedProgressRecord(
      scopedProgress: scopedProgress,
      selectedSemester: selectedSemester,
    );
    final suggestions = _buildSuggestions(
      dashboardData: dashboardData,
      focusProgressRecord: focusProgressRecord,
      focusedSemester: focusedSemester,
    );

    final growthDelta = _calculateGrowthDelta(dashboardData);
    return ReportSnapshot(
      userName: _resolveUserName(userData),
      courseCode: normalizedCourse,
      courseLabel: AcademicCatalog.courseLabel(normalizedCourse),
      classLevel: normalizedClass,
      classLabel: AcademicCatalog.classLevelLabel(normalizedClass),
      selectedSemester: selectedSemester,
      selectedSemesterLabel: selectedSemester == null
          ? 'All Semesters'
          : 'Semester $selectedSemester',
      generatedAt: DateTime.now(),
      overallScore: dashboardData.overallCurrentScore,
      classTestPrediction: dashboardData.classTestPrediction,
      finalMarksPrediction: dashboardData.finalMarksPrediction,
      dashboardData: dashboardData,
      focusedSemester: focusedSemester,
      suggestions: suggestions,
      growthDelta: growthDelta,
      growthLabel: _growthLabel(growthDelta),
    );
  }

  static SemesterPerformancePoint? _resolveFocusedSemester({
    required PerformanceDashboardData dashboardData,
    required int? selectedSemester,
  }) {
    if (selectedSemester != null) {
      for (final point in dashboardData.semesterTrend) {
        if (point.semester == selectedSemester) {
          return point;
        }
      }
    }

    SemesterPerformancePoint? latest;
    for (final point in dashboardData.semesterTrend) {
      if (!point.hasData) {
        continue;
      }
      latest = point;
    }
    return latest ??
        (dashboardData.semesterTrend.isEmpty
            ? null
            : dashboardData.semesterTrend.last);
  }

  static Map<String, dynamic>? _resolveFocusedProgressRecord({
    required List<Map<String, dynamic>> scopedProgress,
    required int? selectedSemester,
  }) {
    for (final record in scopedProgress) {
      final semester = _toInt(record['selected_semester']);
      if (selectedSemester != null && semester != selectedSemester) {
        continue;
      }
      return record;
    }
    return scopedProgress.isEmpty ? null : scopedProgress.first;
  }

  static List<String> _buildSuggestions({
    required PerformanceDashboardData dashboardData,
    required Map<String, dynamic>? focusProgressRecord,
    required SemesterPerformancePoint? focusedSemester,
  }) {
    final suggestions = <String>[];
    final source = _progressSource(focusProgressRecord);
    final rawSuggestions = source['suggestions'];
    if (rawSuggestions is List) {
      for (final item in rawSuggestions) {
        final suggestion = item.toString().trim();
        if (suggestion.isNotEmpty) {
          suggestions.add(suggestion);
        }
      }
    }

    for (final area in dashboardData.areaAnalysis.weakAreas.take(3)) {
      suggestions.add(
        'Prioritize $area with topic-wise revision, a timed practice test, and previous papers.',
      );
    }
    for (final area in dashboardData.areaAnalysis.developingAreas.take(2)) {
      suggestions.add(
        'Convert $area into a strength with one focused quiz set and one recap session each week.',
      );
    }

    if (focusedSemester != null) {
      final matchingSummary = dashboardData.semesterSummaryRows.where((row) {
        return row.classLevel == focusedSemester.classLevel &&
            row.semester == focusedSemester.semester;
      });
      if (matchingSummary.isNotEmpty) {
        suggestions.add(matchingSummary.first.improvementSuggestion);
      }
    }

    if (dashboardData.finalMarksPrediction.hasData &&
        dashboardData.finalMarksPrediction.value < 60) {
      suggestions.add(
        'Create a KT recovery plan with weekly checkpoints for your lowest-scoring subjects.',
      );
    }

    final unique = <String>{};
    final cleaned = <String>[];
    for (final suggestion in suggestions) {
      if (unique.add(suggestion)) {
        cleaned.add(suggestion);
      }
      if (cleaned.length == 6) {
        break;
      }
    }

    if (cleaned.isEmpty) {
      return const [
        'Keep your revision cycle active with weekly assessments and previous semester papers.',
      ];
    }
    return cleaned;
  }

  static double _calculateGrowthDelta(PerformanceDashboardData dashboardData) {
    final semesterValues = dashboardData.semesterTrend
        .where((point) => point.hasData)
        .map((point) => point.averageScore)
        .where((value) => value > 0)
        .toList();
    if (semesterValues.length >= 2) {
      return semesterValues.last - semesterValues.first;
    }

    final assessmentValues = dashboardData.assessmentTrend
        .map((point) => point.score)
        .where((value) => value > 0)
        .toList();
    if (assessmentValues.length >= 2) {
      return assessmentValues.last - assessmentValues.first;
    }
    return 0.0;
  }

  static String _growthLabel(double delta) {
    if (delta > 2) {
      return 'Improving';
    }
    if (delta < -2) {
      return 'Needs Attention';
    }
    return 'Stable';
  }

  static String _resolveUserName(Map<String, dynamic> userData) {
    final first = userData['firstName']?.toString().trim() ?? '';
    final last = userData['lastName']?.toString().trim() ?? '';
    final combined = '$first $last'.trim();
    if (combined.isNotEmpty) {
      return combined;
    }
    final displayName = userData['displayName']?.toString().trim() ?? '';
    if (displayName.isNotEmpty) {
      return displayName;
    }
    final email = userData['email']?.toString().trim() ?? '';
    if (email.isNotEmpty) {
      return email;
    }
    return 'Student';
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
      return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}
