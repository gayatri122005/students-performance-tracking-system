import '../services/performance_analytics_service.dart';

class ReportSnapshot {
  final String userName;
  final String courseCode;
  final String courseLabel;
  final String classLevel;
  final String classLabel;
  final int? selectedSemester;
  final String selectedSemesterLabel;
  final DateTime generatedAt;
  final double overallScore;
  final PredictionGaugeSnapshot classTestPrediction;
  final PredictionGaugeSnapshot finalMarksPrediction;
  final PerformanceDashboardData dashboardData;
  final SemesterPerformancePoint? focusedSemester;
  final List<String> suggestions;
  final double growthDelta;
  final String growthLabel;

  const ReportSnapshot({
    required this.userName,
    required this.courseCode,
    required this.courseLabel,
    required this.classLevel,
    required this.classLabel,
    required this.selectedSemester,
    required this.selectedSemesterLabel,
    required this.generatedAt,
    required this.overallScore,
    required this.classTestPrediction,
    required this.finalMarksPrediction,
    required this.dashboardData,
    required this.focusedSemester,
    required this.suggestions,
    required this.growthDelta,
    required this.growthLabel,
  });
}
