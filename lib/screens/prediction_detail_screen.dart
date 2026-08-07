import 'package:flutter/material.dart';
import '../models/semester_prediction_model.dart';
import '../theme/app_ui.dart';

class PredictionDetailScreen extends StatelessWidget {
  final SemesterPrediction prediction;

  const PredictionDetailScreen({super.key, required this.prediction});

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Prediction Details',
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
      child: AppSurfaceCard(
        child: ListView(
          children: [
            Text('Semester: ${prediction.semester} (${prediction.classLevel})'),
            const SizedBox(height: 8),
            Text('Status: ${prediction.status}'),
            const SizedBox(height: 8),
            Text('Created: ${prediction.createdAt.toLocal()}'),
            if (prediction.completedAt != null)
              Text('Completed: ${prediction.completedAt!.toLocal()}'),
            const SizedBox(height: 12),
            const Text(
              'Marks & risk levels:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            ...prediction.subjectMarks.keys.map((sub) {
              final mark = prediction.subjectMarks[sub]!;
              final risk = prediction.subjectRisk[sub]!;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('$sub: ${mark.toStringAsFixed(1)}% ($risk)'),
              );
            }),
            const SizedBox(height: 12),
            Text('Overall risk: ${prediction.overallRiskLevel}'),
            Text('GPA est: ${prediction.gpaEstimate.toStringAsFixed(2)}'),
            if (prediction.suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Suggestions:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              ...prediction.suggestions.map((s) => Text('- $s')),
            ],
            if (prediction.finalMarks != null) ...[
              const SizedBox(height: 12),
              const Text(
                'Final marks:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              ...prediction.finalMarks!.entries.map(
                (e) => Text('${e.key}: ${e.value}%'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
