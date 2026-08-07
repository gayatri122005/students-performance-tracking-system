import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/academic_catalog.dart';
import 'academic_metrics_service.dart';

class AssessmentTrendPoint {
  final String id;
  final String label;
  final double score;
  final DateTime timestamp;
  final String performanceLevel;

  const AssessmentTrendPoint({
    required this.id,
    required this.label,
    required this.score,
    required this.timestamp,
    required this.performanceLevel,
  });
}

class SemesterPerformancePoint {
  final String semesterId;
  final String classLevel;
  final int semester;
  final String label;
  final double averageScore;
  final double gpa;
  final String grade;
  final String predictionResult;
  final DateTime? timestamp;
  final bool hasData;

  const SemesterPerformancePoint({
    required this.semesterId,
    required this.classLevel,
    required this.semester,
    required this.label,
    required this.averageScore,
    required this.gpa,
    required this.grade,
    required this.predictionResult,
    required this.timestamp,
    required this.hasData,
  });
}

class StrengthDistribution {
  final int strong;
  final int developing;
  final int weak;

  const StrengthDistribution({
    required this.strong,
    required this.developing,
    required this.weak,
  });
}

class AreaAnalysisSnapshot {
  final StrengthDistribution distribution;
  final List<String> strongAreas;
  final List<String> developingAreas;
  final List<String> weakAreas;

  const AreaAnalysisSnapshot({
    required this.distribution,
    required this.strongAreas,
    required this.developingAreas,
    required this.weakAreas,
  });
}

class PredictionGaugeSnapshot {
  final String label;
  final double value;
  final bool hasData;
  final String band;
  final double estimatedGpa;
  final double percentile;
  final double confidence;
  final String rationale;

  const PredictionGaugeSnapshot({
    required this.label,
    required this.value,
    required this.hasData,
    required this.band,
    required this.estimatedGpa,
    required this.percentile,
    required this.confidence,
    required this.rationale,
  });
}

class ClassAverageSlice {
  final String classLevel;
  final String label;
  final double average;
  final bool isActive;
  final bool hasCompletedPrediction;
  final String statusLabel;

  const ClassAverageSlice({
    required this.classLevel,
    required this.label,
    required this.average,
    required this.isActive,
    required this.hasCompletedPrediction,
    required this.statusLabel,
  });
}

class ClassPerformanceComparisonSnapshot {
  final double userAverage;
  final double activeClassAverage;
  final double percentile;
  final String sourceLabel;
  final List<ClassAverageSlice> slices;
  final int completedClassCount;
  final int pendingClassCount;

  const ClassPerformanceComparisonSnapshot({
    required this.userAverage,
    required this.activeClassAverage,
    required this.percentile,
    required this.sourceLabel,
    required this.slices,
    required this.completedClassCount,
    required this.pendingClassCount,
  });
}

class SemesterSummaryRow {
  final String classLevel;
  final String classLabel;
  final int semester;
  final double predictedPercentage;
  final double classTestPredictionScore;
  final double estimatedGpa;
  final String predictionResult;
  final List<double> assessmentScores;
  final String improvementSuggestion;
  final bool hasData;

  const SemesterSummaryRow({
    required this.classLevel,
    required this.classLabel,
    required this.semester,
    required this.predictedPercentage,
    required this.classTestPredictionScore,
    required this.estimatedGpa,
    required this.predictionResult,
    required this.assessmentScores,
    required this.improvementSuggestion,
    required this.hasData,
  });
}

class PerformanceDashboardData {
  final String? activeClassLevel;
  final List<AssessmentTrendPoint> assessmentTrend;
  final List<SemesterPerformancePoint> semesterTrend;
  final ClassPerformanceComparisonSnapshot classComparison;
  final PredictionGaugeSnapshot classTestPrediction;
  final PredictionGaugeSnapshot finalMarksPrediction;
  final AreaAnalysisSnapshot areaAnalysis;
  final List<SemesterSummaryRow> semesterSummaryRows;
  final double overallCurrentScore;

  const PerformanceDashboardData({
    required this.activeClassLevel,
    required this.assessmentTrend,
    required this.semesterTrend,
    required this.classComparison,
    required this.classTestPrediction,
    required this.finalMarksPrediction,
    required this.areaAnalysis,
    required this.semesterSummaryRows,
    required this.overallCurrentScore,
  });
}

class PerformanceAnalyticsService {
  static PerformanceDashboardData buildDashboardData({
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    required String? currentClassLevel,
    required List<Map<String, dynamic>> benchmarkRecords,
    List<Map<String, dynamic>> predictionRecords = const <Map<String, dynamic>>[],
  }) {
    final normalizedClass = AcademicCatalog.normalizeClassLevel(
      currentClassLevel,
    );
    final sortedAssessments = assessmentRecords.toList()
      ..sort(
        (a, b) =>
            _toDateTime(a['timestamp']).compareTo(_toDateTime(b['timestamp'])),
      );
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

    final scopedAssessments = sortedAssessments.where((record) {
      if (normalizedClass == null) {
        return true;
      }
      return AcademicCatalog.normalizeClassLevel(
            record['classLevel']?.toString(),
          ) ==
          normalizedClass;
    }).toList();
    final scopedProgress = sortedProgress.where((record) {
      if (normalizedClass == null) {
        return true;
      }
      return AcademicCatalog.normalizeClassLevel(
            record['selected_class']?.toString(),
          ) ==
          normalizedClass;
    }).toList();

    final assessmentTrend = scopedAssessments.map((record) {
      final timestamp = _toDateTime(record['timestamp']);
      return AssessmentTrendPoint(
        id:
            record['assessmentId']?.toString() ??
            record['id']?.toString() ??
            timestamp.millisecondsSinceEpoch.toString(),
        label: _shortDate(timestamp),
        score: _toDouble(record['percentageScore'] ?? record['score']),
        timestamp: timestamp,
        performanceLevel:
            record['performanceLevel']?.toString() ??
            _bandFor(_toDouble(record['percentageScore'] ?? record['score'])),
      );
    }).toList();

    final semesterTrend = _buildSemesterTrend(progressRecords: sortedProgress);
    final latestScopedAssessment = scopedAssessments.isEmpty
        ? null
        : scopedAssessments.last;
    final latestScopedProgress = scopedProgress.isEmpty
        ? null
        : scopedProgress.last;
    final overallCurrentScore = latestScopedAssessment != null
        ? _toDouble(
            latestScopedAssessment['percentageScore'] ??
                latestScopedAssessment['score'],
          )
        : (semesterTrend.lastWhere(
            (item) => item.hasData,
            orElse: () => semesterTrend.isNotEmpty
                ? semesterTrend.last
                : const SemesterPerformancePoint(
                    semesterId: '',
                    classLevel: '',
                    semester: 0,
                    label: '',
                    averageScore: 0,
                    gpa: 0,
                    grade: 'N/A',
                    predictionResult: 'Pending',
                    timestamp: null,
                    hasData: false,
                  ),
          )).averageScore;

    final classComparison = _buildClassComparison(
      predictionRecords: predictionRecords,
      userAverageFallback: _userAverageAcrossAllRecords(
        assessmentRecords: sortedAssessments,
        academicProgressRecords: sortedProgress,
      ),
      activeClassLevel: normalizedClass,
    );

    final classTestPrediction = _buildPredictionGauge(
      label: 'Class Test Prediction',
      prediction: _asMap(latestScopedAssessment?['classTestPrediction']),
      progressStepData: _stepData(latestScopedProgress, 'step1_data'),
      activeClassAverage: classComparison.activeClassAverage,
      defaultRationale:
          'Estimated from your recent assessments and current semester performance.',
    );
    final finalMarksPrediction = _buildPredictionGauge(
      label: 'Final Marks Prediction',
      prediction: _asMap(latestScopedAssessment?['finalMarksPrediction']),
      progressStepData: _stepData(latestScopedProgress, 'step2_data'),
      activeClassAverage: classComparison.activeClassAverage,
      defaultRationale:
          'Estimated from assessment history, current GPA trend, and weak areas.',
    );

    final areaAnalysis = _buildAreaAnalysis(
      assessmentRecords: scopedAssessments,
      latestProgressRecord: latestScopedProgress,
      classTestPrediction: classTestPrediction,
      finalMarksPrediction: finalMarksPrediction,
    );

    final semesterSummaryRows = _buildSemesterSummaryRows(
      progressRecords: sortedProgress,
      assessmentRecords: sortedAssessments,
    );

    return PerformanceDashboardData(
      activeClassLevel: normalizedClass,
      assessmentTrend: assessmentTrend,
      semesterTrend: semesterTrend,
      classComparison: classComparison,
      classTestPrediction: classTestPrediction,
      finalMarksPrediction: finalMarksPrediction,
      areaAnalysis: areaAnalysis,
      semesterSummaryRows: semesterSummaryRows,
      overallCurrentScore: overallCurrentScore,
    );
  }

  static Map<String, dynamic> serializeDashboardData(
    PerformanceDashboardData data,
  ) {
    return {
      'activeClassLevel': data.activeClassLevel,
      'overallCurrentScore': data.overallCurrentScore,
      'assessmentTrend': data.assessmentTrend
          .map(
            (point) => {
              'id': point.id,
              'label': point.label,
              'score': point.score,
              'timestamp': point.timestamp.toIso8601String(),
              'performanceLevel': point.performanceLevel,
            },
          )
          .toList(),
      'semesterTrend': data.semesterTrend
          .map(
            (point) => {
              'semesterId': point.semesterId,
              'classLevel': point.classLevel,
              'semester': point.semester,
              'label': point.label,
              'averageScore': point.averageScore,
              'gpa': point.gpa,
              'grade': point.grade,
              'predictionResult': point.predictionResult,
              'timestamp': point.timestamp?.toIso8601String(),
              'hasData': point.hasData,
            },
          )
          .toList(),
      'classComparison': {
        'userAverage': data.classComparison.userAverage,
        'activeClassAverage': data.classComparison.activeClassAverage,
        'percentile': data.classComparison.percentile,
        'sourceLabel': data.classComparison.sourceLabel,
        'completedClassCount': data.classComparison.completedClassCount,
        'pendingClassCount': data.classComparison.pendingClassCount,
        'slices': data.classComparison.slices
            .map(
              (slice) => {
                'classLevel': slice.classLevel,
                'label': slice.label,
                'average': slice.average,
                'isActive': slice.isActive,
                'hasCompletedPrediction': slice.hasCompletedPrediction,
                'statusLabel': slice.statusLabel,
              },
            )
            .toList(),
      },
      'classTestPrediction': _serializePredictionGauge(
        data.classTestPrediction,
      ),
      'finalMarksPrediction': _serializePredictionGauge(
        data.finalMarksPrediction,
      ),
      'areaAnalysis': {
        'distribution': {
          'strong': data.areaAnalysis.distribution.strong,
          'developing': data.areaAnalysis.distribution.developing,
          'weak': data.areaAnalysis.distribution.weak,
        },
        'strongAreas': data.areaAnalysis.strongAreas,
        'developingAreas': data.areaAnalysis.developingAreas,
        'weakAreas': data.areaAnalysis.weakAreas,
      },
      'semesterSummaryRows': data.semesterSummaryRows
          .map(
            (row) => {
              'classLevel': row.classLevel,
              'classLabel': row.classLabel,
              'semester': row.semester,
              'predictedPercentage': row.predictedPercentage,
              'classTestPredictionScore': row.classTestPredictionScore,
              'estimatedGpa': row.estimatedGpa,
              'predictionResult': row.predictionResult,
              'assessmentScores': row.assessmentScores,
              'improvementSuggestion': row.improvementSuggestion,
              'hasData': row.hasData,
            },
          )
          .toList(),
    };
  }

  static PerformanceDashboardData deserializeDashboardData(
    Map<String, dynamic> map,
  ) {
    final classComparisonMap =
        _asMap(map['classComparison']) ?? const <String, dynamic>{};
    final areaAnalysisMap =
        _asMap(map['areaAnalysis']) ?? const <String, dynamic>{};
    final distributionMap =
        _asMap(areaAnalysisMap['distribution']) ?? const <String, dynamic>{};

    return PerformanceDashboardData(
      activeClassLevel: map['activeClassLevel']?.toString(),
      assessmentTrend: _asList(map['assessmentTrend'])
          .map((raw) => _asMap(raw) ?? const <String, dynamic>{})
          .map(
            (point) => AssessmentTrendPoint(
              id: point['id']?.toString() ?? '',
              label: point['label']?.toString() ?? '',
              score: _toDouble(point['score']),
              timestamp: _toDateTime(point['timestamp']),
              performanceLevel:
                  point['performanceLevel']?.toString() ?? 'Unrated',
            ),
          )
          .toList(),
      semesterTrend: _asList(map['semesterTrend'])
          .map((raw) => _asMap(raw) ?? const <String, dynamic>{})
          .map(
            (point) => SemesterPerformancePoint(
              semesterId: point['semesterId']?.toString() ?? '',
              classLevel: point['classLevel']?.toString() ?? '',
              semester: _toInt(point['semester']),
              label: point['label']?.toString() ?? '',
              averageScore: _toDouble(point['averageScore']),
              gpa: _toDouble(point['gpa']),
              grade: point['grade']?.toString() ?? 'N/A',
              predictionResult:
                  point['predictionResult']?.toString() ?? 'Pending',
              timestamp: _toNullableDateTime(point['timestamp']),
              hasData: point['hasData'] == true,
            ),
          )
          .toList(),
      classComparison: ClassPerformanceComparisonSnapshot(
        userAverage: _toDouble(classComparisonMap['userAverage']),
        activeClassAverage: _toDouble(classComparisonMap['activeClassAverage']),
        percentile: _toDouble(classComparisonMap['percentile']),
        sourceLabel:
            classComparisonMap['sourceLabel']?.toString() ?? 'Stored snapshot',
        completedClassCount: _toInt(classComparisonMap['completedClassCount']),
        pendingClassCount: _toInt(classComparisonMap['pendingClassCount']),
        slices: _asList(classComparisonMap['slices'])
            .map((raw) => _asMap(raw) ?? const <String, dynamic>{})
            .map(
              (slice) => ClassAverageSlice(
                classLevel: slice['classLevel']?.toString() ?? '',
                label: slice['label']?.toString() ?? '',
                average: _toDouble(slice['average']),
                isActive: slice['isActive'] == true,
                hasCompletedPrediction: slice['hasCompletedPrediction'] != false,
                statusLabel:
                    slice['statusLabel']?.toString() ??
                    (slice['hasCompletedPrediction'] == false
                        ? 'Pending'
                        : '${_toDouble(slice['average']).toStringAsFixed(1)}%'),
              ),
            )
            .toList(),
      ),
      classTestPrediction: _deserializePredictionGauge(
        _asMap(map['classTestPrediction']) ?? const <String, dynamic>{},
      ),
      finalMarksPrediction: _deserializePredictionGauge(
        _asMap(map['finalMarksPrediction']) ?? const <String, dynamic>{},
      ),
      areaAnalysis: AreaAnalysisSnapshot(
        distribution: StrengthDistribution(
          strong: _toInt(distributionMap['strong']),
          developing: _toInt(distributionMap['developing']),
          weak: _toInt(distributionMap['weak']),
        ),
        strongAreas: _asStringList(areaAnalysisMap['strongAreas']),
        developingAreas: _asStringList(areaAnalysisMap['developingAreas']),
        weakAreas: _asStringList(areaAnalysisMap['weakAreas']),
      ),
      semesterSummaryRows: _asList(map['semesterSummaryRows'])
          .map((raw) => _asMap(raw) ?? const <String, dynamic>{})
          .map(
            (row) => SemesterSummaryRow(
              classLevel: row['classLevel']?.toString() ?? '',
              classLabel: row['classLabel']?.toString() ?? '',
              semester: _toInt(row['semester']),
              predictedPercentage: _toDouble(row['predictedPercentage']),
              classTestPredictionScore: _toDouble(
                row['classTestPredictionScore'],
              ),
              estimatedGpa: _toDouble(row['estimatedGpa']),
              predictionResult:
                  row['predictionResult']?.toString() ?? 'Pending',
              assessmentScores: _asList(
                row['assessmentScores'],
              ).map(_toDouble).toList(),
              improvementSuggestion:
                  row['improvementSuggestion']?.toString() ?? '',
              hasData: row['hasData'] == true,
            ),
          )
          .toList(),
      overallCurrentScore: _toDouble(map['overallCurrentScore']),
    );
  }

  static List<SemesterPerformancePoint> _buildSemesterTrend({
    required List<Map<String, dynamic>> progressRecords,
  }) {
    const semesters = [1, 2, 3, 4, 5, 6];
    final latestBySemester = <int, Map<String, dynamic>>{};
    for (final record in progressRecords) {
      final semester = _toInt(record['selected_semester']);
      if (semester <= 0) continue;
      latestBySemester[semester] = record;
    }

    return semesters.map((semester) {
      final record = latestBySemester[semester];
      final source = record == null ? null : _progressSource(record);
      final performance = _asMap(source?['performance']);
      return SemesterPerformancePoint(
        semesterId:
            record?['semester_id']?.toString() ??
            '${AcademicCatalog.classLevelForSemester(semester)}_Sem$semester',
        classLevel: AcademicCatalog.classLevelForSemester(semester),
        semester: semester,
        label: 'Sem $semester',
        averageScore: _toDouble(performance?['average_percentage']),
        gpa: _toDouble(performance?['gpa']),
        grade: performance?['grade']?.toString() ?? 'N/A',
        predictionResult: source?['prediction_result']?.toString() ?? 'Pending',
        timestamp: record == null
            ? null
            : _toNullableDateTime(source?['timestamp'] ?? record['updatedAt']),
        hasData: record != null,
      );
    }).toList();
  }

  static ClassPerformanceComparisonSnapshot _buildClassComparison({
    required List<Map<String, dynamic>> predictionRecords,
    required double userAverageFallback,
    required String? activeClassLevel,
  }) {
    final completedPredictionsByClass = <String, List<double>>{};
    for (final record in predictionRecords) {
      final classLevel = AcademicCatalog.normalizeClassLevel(
        record['classLevel']?.toString(),
      );
      if (classLevel == null) {
        continue;
      }

      final predictionType = record['predictionType']?.toString().trim();
      final finalMarksCompleted = record['finalMarksCompleted'] == true;
      final finalMarksPrediction = _toDouble(
        record['finalMarksPrediction'] ?? record['predictedPercentage'],
      );
      if (!finalMarksCompleted ||
          predictionType != 'final_marks' ||
          finalMarksPrediction <= 0) {
        continue;
      }

      completedPredictionsByClass.putIfAbsent(classLevel, () => <double>[]).add(
        finalMarksPrediction,
      );
    }

    final slices = AcademicCatalog.classLevels.map((option) {
      final values = completedPredictionsByClass[option.code] ?? const <double>[];
      final hasCompletedPrediction = values.isNotEmpty;
      final average = hasCompletedPrediction
          ? values.reduce((total, value) => total + value) / values.length
          : 0.0;
      return ClassAverageSlice(
        classLevel: option.code,
        label: option.code,
        average: average,
        isActive: option.code == activeClassLevel,
        hasCompletedPrediction: hasCompletedPrediction,
        statusLabel: hasCompletedPrediction
            ? '${average.toStringAsFixed(1)}%'
            : 'Pending',
      );
    }).toList();

    final completedSlices = slices
        .where((slice) => slice.hasCompletedPrediction)
        .toList();
    final activeSlice = slices.firstWhere(
      (slice) => slice.classLevel == activeClassLevel,
      orElse: () => slices.first,
    );
    final userAverage = completedSlices.isNotEmpty
        ? completedSlices
              .map((slice) => slice.average)
              .reduce((total, value) => total + value) /
            completedSlices.length
        : userAverageFallback;
    final activeAverage = activeSlice.hasCompletedPrediction
        ? activeSlice.average
        : userAverage;
    final diff = userAverage - activeAverage;
    final percentile = (50 + (diff * 2)).clamp(1, 99).toDouble();

    return ClassPerformanceComparisonSnapshot(
      userAverage: userAverage,
      activeClassAverage: activeAverage,
      percentile: percentile,
      sourceLabel: 'Completed final marks predictions',
      slices: slices,
      completedClassCount: completedSlices.length,
      pendingClassCount: slices.length - completedSlices.length,
    );
  }

  static PredictionGaugeSnapshot _buildPredictionGauge({
    required String label,
    required Map<String, dynamic>? prediction,
    required Map<String, dynamic>? progressStepData,
    required double activeClassAverage,
    required String defaultRationale,
  }) {
    final performance = _asMap(progressStepData?['performance']);
    final percentage = _toDouble(
      prediction?['predictedPercentage'] ?? performance?['average_percentage'],
    );
    final hasData = percentage > 0;
    final estimatedGpa = _toDouble(
      prediction?['gpaEstimate'] ?? performance?['gpa'],
    );
    final band = !hasData
        ? 'Pending'
        : prediction?['predictionBand']?.toString() ??
              progressStepData?['prediction_result']?.toString() ??
              _bandFor(percentage);
    final confidence = hasData
        ? _toDouble(prediction?['confidenceScore'])
        : 0.0;
    final percentile = hasData
        ? (50 + ((percentage - activeClassAverage) * 2)).clamp(1, 99).toDouble()
        : 0.0;

    return PredictionGaugeSnapshot(
      label: label,
      value: percentage,
      hasData: hasData,
      band: band,
      estimatedGpa: hasData
          ? (estimatedGpa > 0
                ? estimatedGpa
                : AcademicMetricsService.percentageToGpa(percentage))
          : 0.0,
      percentile: percentile,
      confidence: hasData
          ? (confidence > 0
                ? confidence
                : AcademicMetricsService.defaultConfidence(percentage))
          : 0.0,
      rationale: hasData
          ? (prediction?['rationale']?.toString() ?? defaultRationale)
          : 'Complete this semester prediction to unlock the chart and confidence details.',
    );
  }

  static AreaAnalysisSnapshot _buildAreaAnalysis({
    required List<Map<String, dynamic>> assessmentRecords,
    required Map<String, dynamic>? latestProgressRecord,
    required PredictionGaugeSnapshot classTestPrediction,
    required PredictionGaugeSnapshot finalMarksPrediction,
  }) {
    final strongAreas = <String>{};
    final developingAreas = <String>{};
    final weakAreas = <String>{};

    final progressSource = latestProgressRecord == null
        ? null
        : _progressSource(latestProgressRecord);
    final subjectRisk = _asStringMap(progressSource?['subject_risk']);
    final percentages = _asDoubleMap(progressSource?['percentages']);

    if (subjectRisk.isNotEmpty || percentages.isNotEmpty) {
      final subjects = {...subjectRisk.keys, ...percentages.keys}.toList()
        ..sort();
      for (final subject in subjects) {
        final score = percentages[subject] ?? 0.0;
        final risk = subjectRisk[subject]?.toLowerCase() ?? '';
        if (risk.contains('strong') || score >= 75) {
          strongAreas.add(subject);
        } else if (risk.contains('high') ||
            risk.contains('need') ||
            score < 60) {
          weakAreas.add(subject);
        } else {
          developingAreas.add(subject);
        }
      }
    }

    final latestAssessment = assessmentRecords.isEmpty
        ? null
        : assessmentRecords.last;
    final performanceMetrics = _asMap(latestAssessment?['performanceMetrics']);
    final storedStrengths = _asStringList(
      performanceMetrics?['strengths'] ??
          performanceMetrics?['interestInsights'],
    );
    final storedWeaknesses = _asStringList(
      performanceMetrics?['weaknesses'] ?? latestAssessment?['weakAreas'],
    );
    for (final area in storedStrengths) {
      strongAreas.add(area);
      weakAreas.remove(area);
      developingAreas.remove(area);
    }
    for (final area in storedWeaknesses) {
      weakAreas.add(area);
      strongAreas.remove(area);
      developingAreas.remove(area);
    }

    _classifyPrediction(
      label: 'Class Test Trajectory',
      prediction: classTestPrediction,
      strongAreas: strongAreas,
      developingAreas: developingAreas,
      weakAreas: weakAreas,
    );
    _classifyPrediction(
      label: 'Final Marks Outlook',
      prediction: finalMarksPrediction,
      strongAreas: strongAreas,
      developingAreas: developingAreas,
      weakAreas: weakAreas,
    );

    final distribution = StrengthDistribution(
      strong: strongAreas.length,
      developing: developingAreas.length,
      weak: weakAreas.length,
    );

    return AreaAnalysisSnapshot(
      distribution: distribution,
      strongAreas: strongAreas.toList()..sort(),
      developingAreas: developingAreas.toList()..sort(),
      weakAreas: weakAreas.toList()..sort(),
    );
  }

  static List<SemesterSummaryRow> _buildSemesterSummaryRows({
    required List<Map<String, dynamic>> progressRecords,
    required List<Map<String, dynamic>> assessmentRecords,
  }) {
    final latestBySemesterId = <String, Map<String, dynamic>>{};
    for (final record in progressRecords) {
      final classLevel = AcademicCatalog.normalizeClassLevel(
        record['selected_class']?.toString(),
      );
      final semester = _toInt(record['selected_semester']);
      if (classLevel == null || semester <= 0) continue;
      latestBySemesterId['${classLevel}_$semester'] = record;
    }

    final rows = <SemesterSummaryRow>[];
    for (final classOption in AcademicCatalog.classLevels) {
      for (final semester in classOption.semesters) {
        final record = latestBySemesterId['${classOption.code}_$semester'];
        final source = record == null ? null : _progressSource(record);
        final performance = _asMap(source?['performance']);
        final predictedPercentage = _toDouble(
          performance?['average_percentage'],
        );
        final classTestPerformance = _asMap(
          _stepData(record, 'step1_data')?['performance'],
        );
        final semesterId =
            record?['semester_id']?.toString() ??
            '${classOption.code}_Sem$semester';
        final relatedAssessments =
            assessmentRecords.where((assessment) {
              final recordSemester = _toInt(assessment['semester']);
              final recordSemesterId = assessment['semesterId']?.toString();
              final recordClassLevel = AcademicCatalog.normalizeClassLevel(
                assessment['classLevel']?.toString(),
              );
              return (recordSemester == semester ||
                      recordSemesterId == semesterId) &&
                  recordClassLevel == classOption.code;
            }).toList()..sort(
              (a, b) => _toDateTime(
                a['timestamp'],
              ).compareTo(_toDateTime(b['timestamp'])),
            );
        final latestAssessment = relatedAssessments.isEmpty
            ? null
            : relatedAssessments.last;
        final predictionResult =
            source?['prediction_result']?.toString() ?? 'Pending';
        rows.add(
          SemesterSummaryRow(
            classLevel: classOption.code,
            classLabel: classOption.label,
            semester: semester,
            predictedPercentage: predictedPercentage,
            classTestPredictionScore: _toDouble(
              classTestPerformance?['average_percentage'] ??
                  _asMap(
                    latestAssessment?['classTestPrediction'],
                  )?['predictedPercentage'],
            ),
            estimatedGpa: _toDouble(performance?['gpa']),
            predictionResult: predictionResult,
            assessmentScores: relatedAssessments
                .map(
                  (assessment) => _toDouble(
                    assessment['percentageScore'] ?? assessment['score'],
                  ),
                )
                .where((value) => value > 0)
                .toList(),
            improvementSuggestion: _suggestionForProgress(
              semester: semester,
              source: source,
              percentage: predictedPercentage,
            ),
            hasData: record != null,
          ),
        );
      }
    }
    return rows;
  }

  static Map<String, dynamic> defaultBenchmarkForClass(String? classLevel) {
    switch (AcademicCatalog.normalizeClassLevel(classLevel)) {
      case 'FY':
        return {
          'benchmarkAveragePercentage': 62.0,
          'classAveragePercentage': 58.0,
          'benchmarkLabel': 'FY benchmark',
          'sourceLabel': 'Default academic benchmark',
        };
      case 'SY':
        return {
          'benchmarkAveragePercentage': 66.0,
          'classAveragePercentage': 61.0,
          'benchmarkLabel': 'SY benchmark',
          'sourceLabel': 'Default academic benchmark',
        };
      case 'TY':
        return {
          'benchmarkAveragePercentage': 70.0,
          'classAveragePercentage': 65.0,
          'benchmarkLabel': 'TY benchmark',
          'sourceLabel': 'Default academic benchmark',
        };
      default:
        return {
          'benchmarkAveragePercentage': 65.0,
          'classAveragePercentage': 60.0,
          'benchmarkLabel': 'Overall benchmark',
          'sourceLabel': 'Default academic benchmark',
        };
    }
  }

  static double _userAverageAcrossAllRecords({
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
  }) {
    final assessmentScores = assessmentRecords
        .map(
          (record) => _toDouble(record['percentageScore'] ?? record['score']),
        )
        .where((score) => score > 0)
        .toList();
    final progressScores = academicProgressRecords
        .map(
          (record) => _toDouble(
            _asMap(
              _progressSource(record)['performance'],
            )?['average_percentage'],
          ),
        )
        .where((score) => score > 0)
        .toList();
    final values = [...assessmentScores, ...progressScores];
    if (values.isEmpty) {
      return 0.0;
    }
    return values.reduce((a, b) => a + b) / values.length;
  }

  static void _classifyPrediction({
    required String label,
    required PredictionGaugeSnapshot prediction,
    required Set<String> strongAreas,
    required Set<String> developingAreas,
    required Set<String> weakAreas,
  }) {
    if (prediction.value >= 75) {
      strongAreas.add(label);
      weakAreas.remove(label);
      developingAreas.remove(label);
      return;
    }
    if (prediction.value < 55) {
      weakAreas.add(label);
      strongAreas.remove(label);
      developingAreas.remove(label);
      return;
    }
    developingAreas.add(label);
    strongAreas.remove(label);
    weakAreas.remove(label);
  }

  static String _suggestionForProgress({
    required int semester,
    required Map<String, dynamic>? source,
    required double percentage,
  }) {
    if (source == null) {
      return 'Complete semester prediction and practice previous question papers for Sem $semester.';
    }
    final riskMap = _asStringMap(source['subject_risk']);
    final weakSubject = riskMap.entries
        .firstWhere(
          (entry) =>
              entry.value.toLowerCase().contains('high') ||
              entry.value.toLowerCase().contains('need'),
          orElse: () => const MapEntry('', ''),
        )
        .key;
    if (percentage < 55) {
      return weakSubject.isNotEmpty
          ? 'Rebuild $weakSubject basics and solve previous papers for Sem $semester.'
          : 'Focus on weak topics and solve previous papers for Sem $semester.';
    }
    if (percentage < 70) {
      return weakSubject.isNotEmpty
          ? 'Strengthen $weakSubject with quizzes and targeted revision.'
          : 'Increase topic practice and attempt one timed paper each week.';
    }
    return 'Maintain momentum with revision tests and previous papers before exams.';
  }

  static String _shortDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month';
  }

  static String _bandFor(double percentage) {
    return AcademicMetricsService.predictionBand(percentage);
  }

  static Map<String, dynamic> _progressSource(Map<String, dynamic> record) {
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

  static Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  static List<dynamic> _asList(dynamic raw) {
    if (raw is List) {
      return raw;
    }
    return const <dynamic>[];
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

  static List<String> _asStringList(dynamic raw) {
    if (raw is! List) {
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

  static Map<String, dynamic> _serializePredictionGauge(
    PredictionGaugeSnapshot prediction,
  ) {
    return {
      'label': prediction.label,
      'value': prediction.value,
      'hasData': prediction.hasData,
      'band': prediction.band,
      'estimatedGpa': prediction.estimatedGpa,
      'percentile': prediction.percentile,
      'confidence': prediction.confidence,
      'rationale': prediction.rationale,
    };
  }

  static PredictionGaugeSnapshot _deserializePredictionGauge(
    Map<String, dynamic> map,
  ) {
    return PredictionGaugeSnapshot(
      label: map['label']?.toString() ?? '',
      value: _toDouble(map['value']),
      hasData: map['hasData'] == true,
      band: map['band']?.toString() ?? 'Pending',
      estimatedGpa: _toDouble(map['estimatedGpa']),
      percentile: _toDouble(map['percentile']),
      confidence: _toDouble(map['confidence']),
      rationale: map['rationale']?.toString() ?? '',
    );
  }
}
