import 'package:flutter/material.dart';

import '../models/assessment_result_model.dart';
import '../models/question_model.dart';
import '../services/assessment_prediction_service.dart';
import '../theme/app_ui.dart';

class PerformanceAnalysisScreen extends StatelessWidget {
  final AssessmentResult result;
  final List<Question> questions;
  final List<int?> userAnswers;
  final bool isInitialAssessmentFlow;

  const PerformanceAnalysisScreen({
    super.key,
    required this.result,
    required this.questions,
    required this.userAnswers,
    this.isInitialAssessmentFlow = false,
  });

  @override
  Widget build(BuildContext context) {
    final total = result.totalQuestions;
    final correct = result.correctAnswers;
    final incorrect = total - correct;
    final strongestAreas = _buildStrongestAreas();
    final improvementAreas = result.weakAreas;
    final interestInsights = _buildInterestInsights(strongestAreas);
    final predictionBundle = AssessmentPredictionService.buildPredictionBundle(
      result: result,
      strongestAreas: strongestAreas,
      interestInsights: interestInsights,
    );
    final classTestPrediction =
        predictionBundle['classTestPrediction'] as Map<String, dynamic>;
    final finalMarksPrediction =
        predictionBundle['finalMarksPrediction'] as Map<String, dynamic>;

    return PopScope(
      canPop: !isInitialAssessmentFlow,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isInitialAssessmentFlow) {
          _openDashboard(context);
        }
      },
      child: AppScreenShell(
        title: isInitialAssessmentFlow
            ? 'Initial Assessment Performance'
            : 'Performance Analysis',
        subtitle: isInitialAssessmentFlow
            ? 'Your first-time assessment insights and improvement summary'
            : 'Detailed breakdown of your results',
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSurfaceCard(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        AppUiColors.primaryBlue,
                        AppUiColors.secondaryBlue,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${result.percentageScore.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$correct/$total Correct  |  $incorrect Incorrect',
                        style: const TextStyle(
                          fontSize: 18,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          result.performanceLevel,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _summaryChip(
                    title: 'Strong Areas',
                    value: strongestAreas.isEmpty
                        ? 'Building'
                        : strongestAreas.join(', '),
                    accent: const Color(0xFF1B8E4B),
                  ),
                  _summaryChip(
                    title: 'Weak Areas',
                    value: improvementAreas.isEmpty
                        ? 'No major weak areas'
                        : improvementAreas.join(', '),
                    accent: const Color(0xFFE0564A),
                  ),
                  _summaryChip(
                    title: 'Improvement Areas',
                    value: improvementAreas.isEmpty
                        ? 'Maintain consistency'
                        : improvementAreas.join(', '),
                    accent: const Color(0xFF0F8B8D),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Performance Summary',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text('Total Questions: $total'),
              Text('Correct Answers: $correct'),
              Text('Incorrect Answers: $incorrect'),
              Text('Overall Level: ${result.performanceLevel}'),
              Text(
                'Time Spent: ${result.timeSpentSeconds ~/ 60}m ${result.timeSpentSeconds % 60}s',
              ),
              if (strongestAreas.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Strongest Areas: ${strongestAreas.join(', ')}'),
              ],
              const SizedBox(height: 24),
              const Text(
                'Predicted Outcomes',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _buildPredictionTile(
                title: 'Class Test Prediction',
                percentage: (classTestPrediction['predictedPercentage'] as num)
                    .toDouble(),
                band: classTestPrediction['predictionBand']?.toString() ?? '-',
                confidence: (classTestPrediction['confidenceScore'] as num)
                    .toDouble(),
                rationale: classTestPrediction['rationale']?.toString() ?? '',
              ),
              const SizedBox(height: 10),
              _buildPredictionTile(
                title: 'Final Marks Prediction',
                percentage: (finalMarksPrediction['predictedPercentage'] as num)
                    .toDouble(),
                band: finalMarksPrediction['predictionBand']?.toString() ?? '-',
                confidence: (finalMarksPrediction['confidenceScore'] as num)
                    .toDouble(),
                rationale: finalMarksPrediction['rationale']?.toString() ?? '',
              ),
              const SizedBox(height: 24),
              const Text(
                'Category Performance',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...result.categoryScores.entries.map((entry) {
                final category = entry.key;
                final score = entry.value;
                final totalForCategory = result.categoryTotals[category]!;
                final percentage = score / totalForCategory * 100;
                return _buildCategoryTile(
                  category,
                  score,
                  totalForCategory,
                  percentage,
                );
              }),
              const SizedBox(height: 24),
              const Text(
                'Improvement Areas',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (result.weakAreas.isEmpty)
                const Text('No major weak areas detected in this attempt.')
              else
                ...result.weakAreas.map(
                  (area) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.red.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.trending_down_rounded,
                            color: Colors.red,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              area,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              const Text(
                'Interest-Based Insights',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...interestInsights.map(
                (insight) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.insights_rounded, color: Colors.indigo),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          insight,
                          style: const TextStyle(fontSize: 15, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Suggestions For Improvement',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...result.suggestions.map(
                (suggestion) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lightbulb_outline, color: Colors.amber),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          suggestion,
                          style: const TextStyle(fontSize: 15, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Question-wise Review',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: questions.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final q = questions[index];
                  final int? userIndex = userAnswers[index];
                  final answered = userIndex != null;
                  final isCorrect = answered && userIndex == q.correctAnswer;
                  final userText = answered
                      ? q.options[userIndex]
                      : 'Not answered';
                  final correctText = q.options[q.correctAnswer];
                  return AppSurfaceCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q${index + 1}. ${q.text}',
                          style: const TextStyle(
                            color: AppUiColors.title,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Your Answer: $userText',
                          style: TextStyle(
                            color: isCorrect
                                ? Colors.green[700]
                                : Colors.red[700],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('Correct Answer: $correctText'),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _openDashboard(context),
                  child: Text(
                    isInitialAssessmentFlow
                        ? 'Continue to Dashboard'
                        : 'Open Dashboard',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openDashboard(BuildContext context) {
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil('/dashboard', (route) => false);
  }

  Widget _buildCategoryTile(
    String category,
    int score,
    int total,
    double percentage,
  ) {
    Color getColor(double pct) {
      if (pct >= 80) return Colors.green;
      if (pct >= 60) return Colors.orange;
      return Colors.red;
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppUiColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                category,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$score/$total (${percentage.toStringAsFixed(0)}%)',
                style: const TextStyle(fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: percentage / 100,
              minHeight: 8,
              backgroundColor: Colors.grey[300],
              valueColor: AlwaysStoppedAnimation(getColor(percentage)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPredictionTile({
    required String title,
    required double percentage,
    required String band,
    required double confidence,
    required String rationale,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${percentage.toStringAsFixed(1)}%  |  $band',
            style: const TextStyle(
              color: AppUiColors.primaryBlue,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text('Confidence: ${confidence.toStringAsFixed(0)}%'),
          const SizedBox(height: 6),
          Text(rationale),
        ],
      ),
    );
  }

  Widget _summaryChip({
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  List<String> _buildStrongestAreas() {
    final ranked = result.categoryScores.entries.map((entry) {
      final total = result.categoryTotals[entry.key] ?? 0;
      final percentage = total == 0 ? 0.0 : (entry.value / total) * 100;
      return MapEntry(entry.key, percentage);
    }).toList()..sort((a, b) => b.value.compareTo(a.value));

    final strongest = ranked
        .where((entry) => entry.value >= 70)
        .map((entry) => entry.key)
        .toList();
    if (strongest.isNotEmpty) {
      return strongest;
    }
    return ranked.take(2).map((entry) => entry.key).toList();
  }

  List<String> _buildInterestInsights(List<String> strongestAreas) {
    final insights = <String>[
      if (strongestAreas.isNotEmpty)
        'Your answer patterns suggest stronger confidence in ${strongestAreas.join(', ')}.',
      if (result.weakAreas.isNotEmpty)
        'Targeted practice in ${result.weakAreas.join(', ')} can improve your next submission.',
      if (result.timeSpentSeconds <= 150)
        'You moved through the assessment quickly, which can indicate confidence but may also hide avoidable mistakes.',
      if (result.timeSpentSeconds > 240)
        'You used most of the timer, so timed practice may help convert understanding into faster answers.',
    ];

    return insights.isEmpty
        ? const ['Your interests look evenly spread across the covered topics.']
        : insights;
  }
}
