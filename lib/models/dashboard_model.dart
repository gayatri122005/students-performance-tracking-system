class DashboardSnapshot {
  final String currentSemesterLabel;
  final int currentSemester;
  final String? currentSemesterId;
  final double assessmentScore;
  final double previousAssessmentScore;
  final double semesterAverageScore;
  final String ktRiskLabel;
  final int activeKtCount;
  final int atRiskSubjectCount;
  final DateTime? lastAssessmentDate;
  final List<DashboardPerformancePoint> performancePoints;
  final List<DashboardSubjectStat> subjectBreakdown;
  final List<DashboardSemesterSubjects> semesterSubjects;
  final List<DashboardSuggestion> suggestions;
  final List<DashboardQuickCard> quickCards;

  const DashboardSnapshot({
    required this.currentSemesterLabel,
    required this.currentSemester,
    required this.currentSemesterId,
    required this.assessmentScore,
    required this.previousAssessmentScore,
    required this.semesterAverageScore,
    required this.ktRiskLabel,
    required this.activeKtCount,
    required this.atRiskSubjectCount,
    required this.lastAssessmentDate,
    required this.performancePoints,
    required this.subjectBreakdown,
    required this.semesterSubjects,
    required this.suggestions,
    required this.quickCards,
  });
}

class DashboardPerformancePoint {
  final String semesterId;
  final int semester;
  final String label;
  final double semesterScore;
  final double classTestPredictionScore;
  final bool hasClassTestPrediction;
  final double finalMarksPredictionScore;
  final bool hasFinalMarksPrediction;
  final double recommendedAssessmentScore;
  final double theory;
  final double lab;
  final double quizzes;
  final double projects;
  final double total;
  final bool hasExplicitComponents;

  const DashboardPerformancePoint({
    required this.semesterId,
    required this.semester,
    required this.label,
    required this.semesterScore,
    required this.classTestPredictionScore,
    required this.hasClassTestPrediction,
    required this.finalMarksPredictionScore,
    required this.hasFinalMarksPrediction,
    required this.recommendedAssessmentScore,
    required this.theory,
    required this.lab,
    required this.quizzes,
    required this.projects,
    required this.total,
    required this.hasExplicitComponents,
  });
}

class DashboardSubjectStat {
  final String name;
  final double score;
  final String riskLabel;
  final bool isStrong;
  final bool isWeak;

  const DashboardSubjectStat({
    required this.name,
    required this.score,
    required this.riskLabel,
    required this.isStrong,
    required this.isWeak,
  });
}

class DashboardSemesterSubjects {
  final String semesterId;
  final String label;
  final List<DashboardSubjectStat> subjects;

  const DashboardSemesterSubjects({
    required this.semesterId,
    required this.label,
    required this.subjects,
  });
}

class DashboardSuggestion {
  final String id;
  final String title;
  final String detail;
  final String tag;
  final String? routeName;

  const DashboardSuggestion({
    required this.id,
    required this.title,
    required this.detail,
    required this.tag,
    this.routeName,
  });
}

class DashboardQuickCard {
  final String id;
  final String title;
  final String subtitle;
  final String caption;
  final String type;
  final String? routeName;
  final DateTime? date;

  const DashboardQuickCard({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.caption,
    required this.type,
    this.routeName,
    this.date,
  });
}
