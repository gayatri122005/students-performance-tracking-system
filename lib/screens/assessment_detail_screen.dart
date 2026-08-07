import 'package:flutter/material.dart';

import '../models/assessment_result_model.dart';
import '../theme/app_ui.dart';

class AssessmentDetailScreen extends StatelessWidget {
  final AssessmentResult result;
  final Map<String, dynamic> assessmentData;

  const AssessmentDetailScreen({
    super.key,
    required this.result,
    required this.assessmentData,
  });

  @override
  Widget build(BuildContext context) {
    final strongAreas = _toStringList(
      assessmentData['strongestAreas'] ?? assessmentData['strongAreas'],
    );
    final weakAreas = result.weakAreas;
    final responses = _asMap(assessmentData['responses']);
    final questionReview = _toMapList(
      assessmentData['questionReview'] ?? responses['questionReview'],
    );
    final classTestPrediction = _asMap(assessmentData['classTestPrediction']);
    final finalMarksPrediction = _asMap(assessmentData['finalMarksPrediction']);

    return AppScreenShell(
      title: 'Assessment Details',
      actions: [
        IconButton(
          icon: const Icon(Icons.delete, color: Colors.white),
          onPressed: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Delete record?'),
                content: const Text('This cannot be undone.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            );
            if (!context.mounted) return;
            if (confirmed == true) {
              Navigator.of(context).pop({'delete': true});
            }
          },
        ),
      ],
      child: ListView(
        children: [
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Date: ${result.timestamp.toLocal()}'),
                const SizedBox(height: 8),
                Text('Score: ${result.percentageScore.toStringAsFixed(1)}%'),
                Text('Performance: ${result.performanceLevel}'),
                Text(
                  'Time spent: ${result.timeSpentSeconds ~/ 60}m ${result.timeSpentSeconds % 60}s',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Summary Insights',
                  style: TextStyle(
                    color: AppUiColors.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Strong areas: ${strongAreas.isEmpty ? 'Not available' : strongAreas.join(', ')}',
                ),
                const SizedBox(height: 6),
                Text(
                  'Weak areas: ${weakAreas.isEmpty ? 'Not available' : weakAreas.join(', ')}',
                ),
                if (result.suggestions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Suggestions',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  ...result.suggestions.map((suggestion) => Text('- $suggestion')),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Predictions',
                  style: TextStyle(
                    color: AppUiColors.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                _predictionLine(
                  label: 'Class Test Prediction',
                  prediction: classTestPrediction,
                ),
                const SizedBox(height: 8),
                _predictionLine(
                  label: 'Final Marks Prediction',
                  prediction: finalMarksPrediction,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Category Breakdown',
                  style: TextStyle(
                    color: AppUiColors.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                ...result.categoryScores.keys.map((category) {
                  final correct = result.categoryScores[category] ?? 0;
                  final total = result.categoryTotals[category] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('$category: $correct / $total'),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Question Review',
                  style: TextStyle(
                    color: AppUiColors.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (questionReview.isEmpty)
                  const Text('Detailed question review was not found for this attempt.')
                else
                  ...questionReview.asMap().entries.map((entry) {
                    final index = entry.key;
                    final item = entry.value;
                    final questionText =
                        item['questionText']?.toString() ?? 'Question';
                    final userAnswer =
                        item['selectedAnswer']?.toString() ?? 'Not answered';
                    final correctAnswer =
                        item['correctAnswer']?.toString() ?? 'Not available';
                    final isCorrect = item['isCorrect'] == true;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isCorrect
                            ? const Color(0xFFEFFAF1)
                            : const Color(0xFFFFF1F1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isCorrect
                              ? const Color(0xFFB8E0C0)
                              : const Color(0xFFF2B8B5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Q${index + 1}. $questionText',
                            style: const TextStyle(
                              color: AppUiColors.title,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('Your answer: $userAnswer'),
                          const SizedBox(height: 4),
                          Text('Correct answer: $correctAnswer'),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _predictionLine({
    required String label,
    required Map<String, dynamic> prediction,
  }) {
    if (prediction.isEmpty) {
      return Text('$label: Not available');
    }

    final percentage =
        (prediction['predictedPercentage'] as num?)?.toDouble() ?? 0.0;
    final band = prediction['predictionBand']?.toString() ?? '-';
    final rationale = prediction['rationale']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label: ${percentage.toStringAsFixed(1)}% ($band)',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (rationale.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(rationale),
        ],
      ],
    );
  }

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return const <String, dynamic>{};
  }

  List<Map<String, dynamic>> _toMapList(dynamic raw) {
    if (raw is! Iterable) return const <Map<String, dynamic>>[];
    return raw.map((value) {
      if (value is Map<String, dynamic>) {
        return value;
      }
      if (value is Map) {
        return Map<String, dynamic>.from(value);
      }
      return const <String, dynamic>{};
    }).toList();
  }

  List<String> _toStringList(dynamic raw) {
    if (raw is! Iterable) return const <String>[];
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }
}
