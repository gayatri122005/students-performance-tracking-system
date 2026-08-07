import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/semester_prediction_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../theme/app_ui.dart';
import 'semester_prediction_overview_screen.dart';

class PredictionHistoryScreen extends StatefulWidget {
  const PredictionHistoryScreen({super.key});

  @override
  State<PredictionHistoryScreen> createState() => _PredictionHistoryScreenState();
}

class _PredictionHistoryScreenState extends State<PredictionHistoryScreen> {
  final _firestore = FirestoreService();
  final _auth = AuthService();

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const AppScreenShell(
        title: 'Prediction History',
        child: Center(child: Text('Not logged in')),
      );
    }

    return AppScreenShell(
      title: 'Prediction History',
      subtitle: 'Class-test and final-marks predictions for the active class',
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.userDoc(uid).snapshots(),
        builder: (context, userSnapshot) {
          final currentSelection = _firestore.resolveCurrentSelectionFromUserData(
            userSnapshot.data?.data(),
          );
          final currentClass = currentSelection['selectedClass']?.toString();

          if (currentClass == null) {
            return ListView(
              children: const [
                AppSurfaceCard(
                  child: Text(
                    'Select your class from the dashboard sidebar to view class-specific prediction history.',
                  ),
                ),
              ],
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore.academicProgressStream(uid),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final classTestItems = <_PredictionHistoryItem>[];
              final finalMarksItems = <_PredictionHistoryItem>[];

              for (final doc in snapshot.data?.docs ??
                  const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
                final data = doc.data();
                final recordClass = AcademicCatalog.normalizeClassLevel(
                  data['selected_class']?.toString(),
                );
                if (recordClass != currentClass) {
                  continue;
                }

                if (data['step1_data'] is Map) {
                  final prediction = SemesterPrediction.fromAcademicProgressStep1(
                    data,
                    semesterDocId: doc.id,
                  );
                  classTestItems.add(
                    _PredictionHistoryItem(
                      prediction: prediction,
                      isFinalOverview: false,
                      timestamp: prediction.createdAt,
                      canContinueToFinal: data['step2_completed'] != true,
                    ),
                  );
                }

                if (data['step2_data'] is Map) {
                  final prediction = SemesterPrediction.fromAcademicProgressStep2(
                    data,
                    semesterDocId: doc.id,
                  );
                  finalMarksItems.add(
                    _PredictionHistoryItem(
                      prediction: prediction,
                      isFinalOverview: true,
                      timestamp: prediction.completedAt ?? prediction.createdAt,
                    ),
                  );
                }
              }

              classTestItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));
              finalMarksItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));

              if (classTestItems.isEmpty && finalMarksItems.isEmpty) {
                return Center(
                  child: Text(
                    'No prediction records found for $currentClass yet',
                  ),
                );
              }

              return ListView(
                children: [
                  _buildSection(
                    title: 'Class Test Predictions',
                    emptyLabel:
                        'No class test predictions stored for this class yet.',
                    items: classTestItems,
                  ),
                  const SizedBox(height: 12),
                  _buildSection(
                    title: 'Final Marks Predictions',
                    emptyLabel:
                        'No final marks predictions stored for this class yet.',
                    items: finalMarksItems,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required String emptyLabel,
    required List<_PredictionHistoryItem> items,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Text(
              emptyLabel,
              style: const TextStyle(color: AppUiColors.body),
            )
          else
            ...items.map(_buildHistoryTile),
        ],
      ),
    );
  }

  Widget _buildHistoryTile(_PredictionHistoryItem item) {
    final prediction = item.prediction;
    final average = prediction.subjectMarks.isEmpty
        ? 0.0
        : prediction.subjectMarks.values.reduce((a, b) => a + b) /
              prediction.subjectMarks.length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8FBFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppUiColors.border),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: Icon(
            item.isFinalOverview
                ? Icons.workspace_premium_rounded
                : Icons.analytics_rounded,
            color: AppUiColors.primaryBlue,
          ),
          title: Text(
            'Sem ${prediction.semester} | ${average.toStringAsFixed(1)}%',
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.isFinalOverview
                      ? 'Final Marks Prediction'
                      : 'Class Test Prediction',
                ),
                const SizedBox(height: 4),
                Text('Result: ${prediction.overallRiskLevel}'),
                const SizedBox(height: 4),
                Text(_formatTimestamp(item.timestamp)),
              ],
            ),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SemesterPredictionOverviewScreen(
                  classLevel: prediction.classLevel,
                  semester: prediction.semester,
                  initialPredictionType: item.isFinalOverview
                      ? 'final_marks'
                      : 'class_test',
                  visiblePredictionType: item.isFinalOverview
                      ? 'final_marks'
                      : 'class_test',
                  showContinueButton: false,
                  showHistoryButton: false,
                  showBackToSelectionButton: false,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

class _PredictionHistoryItem {
  final SemesterPrediction prediction;
  final bool isFinalOverview;
  final DateTime timestamp;
  final bool canContinueToFinal;

  const _PredictionHistoryItem({
    required this.prediction,
    required this.isFinalOverview,
    required this.timestamp,
    this.canContinueToFinal = false,
  });
}
