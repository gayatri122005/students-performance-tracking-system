import 'dart:math' as math;

import '../models/assessment_result_model.dart';
import 'academic_metrics_service.dart';

class AssessmentPredictionService {
  static Map<String, dynamic> buildPredictionBundle({
    required AssessmentResult result,
    required List<String> strongestAreas,
    required List<String> interestInsights,
  }) {
    final categoryBalance = _averageCategoryPercentage(result);
    final timeManagement = _timeManagementScore(result);
    final weaknessPenalty = result.weakAreas.length * 6.0;

    final classTestPercentage = _clampPercentage(
      (result.percentageScore * 0.72) +
          (categoryBalance * 0.18) +
          (timeManagement * 0.10) -
          weaknessPenalty,
    );

    final growthBuffer = switch (result.performanceLevel) {
      'Excellent' => 8.0,
      'Good' => 6.0,
      'Average' => 4.0,
      'Needs Improvement' => 2.0,
      _ => 1.0,
    };

    final finalMarksPercentage = _clampPercentage(
      (classTestPercentage * 0.82) +
          (categoryBalance * 0.10) +
          growthBuffer -
          (result.weakAreas.length * 2.5),
    );

    final confidence = _clampPercentage(
      78.0 -
          (result.weakAreas.length * 8.0) +
          (strongestAreas.length * 4.0) +
          ((timeManagement - 70.0) * 0.15),
    );

    final classTestPrediction = <String, dynamic>{
      'predictionType': 'class_test',
      'predictedPercentage': classTestPercentage,
      'predictionBand': AcademicMetricsService.predictionBand(
        classTestPercentage,
      ),
      'confidenceScore': confidence,
      'basedOn': 'assessment',
      'rationale': _buildRationale(
        label: 'Class Test',
        strongestAreas: strongestAreas,
        weakAreas: result.weakAreas,
      ),
    };

    final finalMarksPrediction = <String, dynamic>{
      'predictionType': 'final_marks',
      'predictedPercentage': finalMarksPercentage,
      'predictionBand': AcademicMetricsService.predictionBand(
        finalMarksPercentage,
      ),
      'confidenceScore': confidence,
      'basedOn': 'assessment',
      'rationale': _buildRationale(
        label: 'Final Marks',
        strongestAreas: strongestAreas,
        weakAreas: result.weakAreas,
      ),
    };

    return {
      'source': 'assessment_submission',
      'generatedAt': DateTime.now().toIso8601String(),
      'classTestPrediction': classTestPrediction,
      'finalMarksPrediction': finalMarksPrediction,
      'performanceMetrics': {
        'score': result.percentageScore,
        'performanceLevel': result.performanceLevel,
        'correctAnswers': result.correctAnswers,
        'totalQuestions': result.totalQuestions,
        'timeSpentSeconds': result.timeSpentSeconds,
        'strengths': strongestAreas,
        'weaknesses': result.weakAreas,
        'suggestions': result.suggestions,
        'interestInsights': interestInsights,
        'categoryScores': result.categoryScores,
        'categoryTotals': result.categoryTotals,
      },
    };
  }

  static double _averageCategoryPercentage(AssessmentResult result) {
    if (result.categoryScores.isEmpty) {
      return result.percentageScore;
    }

    final percentages = result.categoryScores.entries.map((entry) {
      final total = result.categoryTotals[entry.key] ?? 0;
      if (total <= 0) {
        return 0.0;
      }
      return (entry.value / total) * 100;
    }).toList();

    if (percentages.isEmpty) {
      return result.percentageScore;
    }

    return percentages.reduce((a, b) => a + b) / percentages.length;
  }

  static double _timeManagementScore(AssessmentResult result) {
    const expectedDuration = 5 * 60.0;
    if (result.timeSpentSeconds <= 0) {
      return 60.0;
    }

    final ratio = result.timeSpentSeconds / expectedDuration;
    if (ratio >= 0.45 && ratio <= 0.85) {
      return 88.0;
    }
    if (ratio > 0.85) {
      return 78.0;
    }
    if (ratio >= 0.30) {
      return 74.0;
    }
    return 66.0;
  }

  static String _buildRationale({
    required String label,
    required List<String> strongestAreas,
    required List<String> weakAreas,
  }) {
    final strengthsText = strongestAreas.isEmpty
        ? 'balanced topic coverage'
        : 'strength in ${strongestAreas.join(', ')}';
    final weaknessText = weakAreas.isEmpty
        ? 'no major weak areas detected'
        : 'attention still needed in ${weakAreas.join(', ')}';

    return '$label prediction is based on $strengthsText, while $weaknessText.';
  }

  static double _clampPercentage(double value) {
    return AcademicMetricsService.clampPercentage(
      math.max(0, math.min(100, value)).toDouble(),
    );
  }
}
