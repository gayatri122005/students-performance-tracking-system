import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/academic_catalog.dart';
import '../models/semester_prediction_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../models/assessment_result_model.dart';
import '../theme/app_ui.dart';
import 'assessment_detail_screen.dart';
import 'semester_prediction_overview_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _firestore = FirestoreService();
  final uid = AuthService().currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'History',
      subtitle: 'Assessment and prediction records',
      child: uid == null
          ? const Center(child: Text('Not logged in'))
          : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _firestore.userDoc(uid!).snapshots(),
              builder: (context, userSnapshot) {
                final currentSelection = _firestore
                    .resolveCurrentSelectionFromUserData(
                      userSnapshot.data?.data(),
                    );
                final currentClass = currentSelection['selectedClass']
                    ?.toString();

                if (currentClass == null) {
                  return ListView(
                    children: const [
                      AppSurfaceCard(
                        child: Text(
                          'Select your class from the dashboard sidebar to view class-specific history.',
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: TabBar(
                        controller: _tabController,
                        labelColor: AppUiColors.primaryBlue,
                        unselectedLabelColor: AppUiColors.body,
                        indicatorColor: AppUiColors.primaryBlue,
                        tabs: const [
                          Tab(text: 'Assessments'),
                          Tab(text: 'Predictions'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildAssessmentsTab(currentClass),
                          _buildPredictionsTab(currentClass),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildAssessmentsTab(String currentClass) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .assessmentHistoryRef(uid!)
          .orderBy('timestamp', descending: true)
          .limit(30)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = (snapshot.data?.docs ??
                const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
            .where((doc) {
              return AcademicCatalog.normalizeClassLevel(
                    doc.data()['classLevel']?.toString(),
                  ) ==
                  currentClass;
            })
            .toList();
        if (docs.isEmpty) {
          return Center(
            child: Text('No assessment records found for $currentClass'),
          );
        }
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data();
            final result = AssessmentResult.fromMap(data);
            final date = result.timestamp;
            final strongAreas = _toStringList(
              data['strongestAreas'] ?? data['strongAreas'],
            );
            final classTestBand =
                (data['classTestPrediction'] as Map?)?['predictionBand']
                    ?.toString() ??
                '-';
            final finalMarksBand =
                (data['finalMarksPrediction'] as Map?)?['predictionBand']
                    ?.toString() ??
                '-';
            return AppSurfaceCard(
              padding: const EdgeInsets.all(10),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${result.percentageScore.toStringAsFixed(1)}% (${result.performanceLevel})',
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${date.toLocal()}'.split('.').first),
                      const SizedBox(height: 4),
                      Text(
                        'Strengths: ${strongAreas.isEmpty ? 'Not available' : strongAreas.take(2).join(', ')}',
                      ),
                      Text(
                        'Weak areas: ${result.weakAreas.isEmpty ? 'Not available' : result.weakAreas.take(2).join(', ')}',
                      ),
                      Text(
                        'Predictions: Class Test $classTestBand | Final $finalMarksBand',
                      ),
                    ],
                  ),
                ),
                onTap: () async {
                  final res = await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AssessmentDetailScreen(
                        result: result,
                        assessmentData: data,
                      ),
                    ),
                  );
                  if (res is Map && res['delete'] == true) {
                    await _firestore.deleteAssessmentCascade(
                      uid: uid!,
                      assessmentId: doc.id,
                    );
                    setState(() {});
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPredictionsTab(String currentClass) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore.academicProgressStream(uid!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs =
            snapshot.data?.docs ??
            const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        final classTestItems = <_StoredPredictionItem>[];
        final finalMarksItems = <_StoredPredictionItem>[];

        for (final doc in docs) {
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
              _StoredPredictionItem(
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
              _StoredPredictionItem(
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
            child: Text('No prediction records found for $currentClass'),
          );
        }
        return ListView(
          children: [
            _buildPredictionSection(
              title: 'Class Test Predictions',
              emptyLabel:
                  'No class test predictions stored for the active class yet.',
              items: classTestItems,
            ),
            const SizedBox(height: 12),
            _buildPredictionSection(
              title: 'Final Marks Predictions',
              emptyLabel:
                  'No final marks predictions stored for the active class yet.',
              items: finalMarksItems,
            ),
          ],
        );
      },
    );
  }

  Widget _buildPredictionSection({
    required String title,
    required String emptyLabel,
    required List<_StoredPredictionItem> items,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 17,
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
            ...items.map(_buildPredictionTile),
        ],
      ),
    );
  }

  Widget _buildPredictionTile(_StoredPredictionItem item) {
    final prediction = item.prediction;
    final percentage = prediction.subjectMarks.isEmpty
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
          title: Text(
            'Sem ${prediction.semester} | ${percentage.toStringAsFixed(1)}%',
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${prediction.classLevel} | ${item.isFinalOverview ? 'Final Marks Prediction' : 'Class Test Prediction'}',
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

  List<String> _toStringList(dynamic raw) {
    if (raw is! Iterable) return const <String>[];
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  String _formatTimestamp(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

class _StoredPredictionItem {
  final SemesterPrediction prediction;
  final bool isFinalOverview;
  final DateTime timestamp;
  final bool canContinueToFinal;

  const _StoredPredictionItem({
    required this.prediction,
    required this.isFinalOverview,
    required this.timestamp,
    this.canContinueToFinal = false,
  });
}
