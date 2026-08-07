class AcademicMetricsService {
  static double clampPercentage(double value) {
    if (value.isNaN) {
      return 0.0;
    }
    return value.clamp(0.0, 100.0).toDouble();
  }

  static double averagePercentage(Iterable<num> values) {
    var total = 0.0;
    var count = 0;

    for (final value in values) {
      total += value.toDouble();
      count++;
    }

    if (count == 0) {
      return 0.0;
    }

    return clampPercentage(total / count);
  }

  static double percentageToGpa(double percentage) {
    final normalized = clampPercentage(percentage) / 10;
    return double.parse(normalized.toStringAsFixed(2));
  }

  static String gradeFromPercentage(double percentage) {
    final normalized = clampPercentage(percentage);
    if (normalized >= 90) return 'A+';
    if (normalized >= 80) return 'A';
    if (normalized >= 70) return 'B+';
    if (normalized >= 60) return 'B';
    if (normalized >= 50) return 'C';
    if (normalized >= 40) return 'D';
    return 'F';
  }

  static String subjectRiskForPercentage(double percentage) {
    final normalized = clampPercentage(percentage);
    if (normalized < 40) return 'High Risk (KT)';
    if (normalized < 50) return 'Needs Improvement';
    if (normalized < 70) return 'Average';
    return 'Strong';
  }

  static String overallRiskForPercentages(Iterable<num> percentages) {
    final marks = percentages.map((value) => value.toDouble()).toList();
    if (marks.isEmpty) {
      return 'Unknown';
    }

    final average = averagePercentage(marks);
    final ktCount = marks.where((value) => value < 40).length;
    final weakCount = marks.where((value) => value < 50).length;

    if (ktCount > 0) {
      return 'High Risk (KT)';
    }
    if (weakCount > marks.length / 2) {
      return 'Needs Improvement';
    }
    if (average >= 70) {
      return 'Strong';
    }
    return 'Average';
  }

  static String assessmentPerformanceLevel(double percentage) {
    final normalized = clampPercentage(percentage);
    if (normalized >= 80) return 'Excellent';
    if (normalized >= 70) return 'Good';
    if (normalized >= 60) return 'Average';
    if (normalized >= 40) return 'Needs Improvement';
    return 'Poor';
  }

  static String predictionBand(double percentage) {
    final normalized = clampPercentage(percentage);
    if (normalized >= 85) return 'Very Strong';
    if (normalized >= 70) return 'Strong';
    if (normalized >= 55) return 'Moderate';
    if (normalized >= 40) return 'Needs Support';
    return 'At Risk';
  }

  static double defaultConfidence(double percentage) {
    final normalized = clampPercentage(percentage);
    if (normalized >= 75) return 84.0;
    if (normalized >= 60) return 72.0;
    if (normalized >= 45) return 61.0;
    return 52.0;
  }
}
