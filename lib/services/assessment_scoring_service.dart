import '../models/assessment_result_model.dart';
import '../models/question_model.dart';
import 'academic_metrics_service.dart';

class AssessmentScoringService {
  /// Calculate assessment score and generate detailed feedback
  static AssessmentResult calculateScore({
    required String uid,
    required List<Question> questions,
    required List<int?>
    userAnswers, // indexed by question, null if not answered
    required int timeSpentSeconds,
  }) {
    if (questions.isEmpty) {
      return AssessmentResult(
        uid: uid,
        timestamp: DateTime.now(),
        totalQuestions: 0,
        correctAnswers: 0,
        percentageScore: 0.0,
        categoryScores: const <String, int>{},
        categoryTotals: const <String, int>{},
        weakAreas: const <String>[],
        performanceLevel: AcademicMetricsService.assessmentPerformanceLevel(
          0.0,
        ),
        suggestions: const <String>[
          'No valid questions were available for scoring.',
        ],
        timeSpentSeconds: timeSpentSeconds,
      );
    }

    int correctCount = 0;
    final Map<String, int> categoryScores = {};
    final Map<String, int> categoryTotals = {};

    for (final q in questions) {
      categoryTotals[q.category] ??= 0;
      categoryTotals[q.category] = categoryTotals[q.category]! + 1;
      categoryScores[q.category] ??= 0;
    }

    for (int i = 0; i < questions.length; i++) {
      final question = questions[i];
      final userAnswer = i < userAnswers.length ? userAnswers[i] : null;

      if (userAnswer == question.correctAnswer) {
        correctCount++;
        categoryScores[question.category] =
            categoryScores[question.category]! + 1;
      }
    }

    final percentageScore = AcademicMetricsService.clampPercentage(
      (correctCount / questions.length) * 100,
    );

    final List<String> weakAreas = [];
    categoryScores.forEach((category, score) {
      final categoryTotal = categoryTotals[category]!;
      final categoryPercentage = AcademicMetricsService.clampPercentage(
        (score / categoryTotal) * 100,
      );
      if (categoryPercentage < 60) {
        weakAreas.add(category);
      }
    });

    final performanceLevel = AcademicMetricsService.assessmentPerformanceLevel(
      percentageScore,
    );

    final List<String> suggestions = _generateSuggestions(
      weakAreas,
      performanceLevel,
      categoryScores,
      categoryTotals,
    );

    return AssessmentResult(
      uid: uid,
      timestamp: DateTime.now(),
      totalQuestions: questions.length,
      correctAnswers: correctCount,
      percentageScore: percentageScore,
      categoryScores: categoryScores,
      categoryTotals: categoryTotals,
      weakAreas: weakAreas,
      performanceLevel: performanceLevel,
      suggestions: suggestions,
      timeSpentSeconds: timeSpentSeconds,
    );
  }

  /// Generate personalized study suggestions
  static List<String> _generateSuggestions(
    List<String> weakAreas,
    String performanceLevel,
    Map<String, int> categoryScores,
    Map<String, int> categoryTotals,
  ) {
    final suggestions = <String>[];

    // General performance feedback
    switch (performanceLevel) {
      case 'Excellent':
        suggestions.add(
          'Outstanding performance! Keep up this level of preparation.',
        );
        break;
      case 'Good':
        suggestions.add(
          'Good foundation! Focus on the weak areas to improve further.',
        );
        break;
      case 'Average':
        suggestions.add(
          'Your performance is average. Significant preparation needed.',
        );
        suggestions.add(
          'Allocate more time to core concepts and practice problems.',
        );
        break;
      case 'Needs Improvement':
        suggestions.add('Your score indicates need for serious preparation.');
        suggestions.add(
          'Review fundamentals and practice problem-solving extensively.',
        );
        break;
      case 'Poor':
        suggestions.add(
          'Your score is concerning. Immediate and intensive preparation required.',
        );
        break;
    }

    // Category-specific suggestions
    final categoryAdvice = {
      'DSA':
          'Practice data structure operations (arrays, stacks, queues) and sorting/searching algorithms.',
      'OOP':
          'Review class concepts, inheritance, polymorphism, and design patterns.',
      'Database':
          'Focus on SQL queries, normalization, transactions, and indexing.',
      'Networking':
          'Study TCP/IP, subnetting, protocols, and network layering.',
      'Programming':
          'Practice coding in your preferred language and debug code efficiently.',
    };

    // Add specific advice for weak areas
    for (final category in weakAreas) {
      if (categoryAdvice.containsKey(category)) {
        suggestions.add('$category: ${categoryAdvice[category]}');
      }
    }

    // Time management advice
    if (weakAreas.length >= 3) {
      suggestions.add(
        'You need to strengthen multiple areas. Create a structured study plan.',
      );
    }

    // Encourage continued practice
    suggestions.add(
      'Retake this assessment after studying to track your improvement.',
    );

    return suggestions;
  }
}
