import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/semester_prediction_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/semester_prediction_service.dart';
import '../theme/app_ui.dart';
import 'semester_prediction_step2_screen.dart';

class SemesterPredictionOverviewScreen extends StatefulWidget {
  final String classLevel;
  final int semester;
  final String? initialPredictionType;
  final String? visiblePredictionType;
  final bool showContinueButton;
  final bool showHistoryButton;
  final bool showBackToSelectionButton;

  const SemesterPredictionOverviewScreen({
    super.key,
    required this.classLevel,
    required this.semester,
    this.initialPredictionType,
    this.visiblePredictionType,
    this.showContinueButton = false,
    this.showHistoryButton = false,
    this.showBackToSelectionButton = false,
  });

  @override
  State<SemesterPredictionOverviewScreen> createState() =>
      _SemesterPredictionOverviewScreenState();
}

class _SemesterPredictionOverviewScreenState
    extends State<SemesterPredictionOverviewScreen> {
  final _auth = AuthService();
  final _firestore = FirestoreService();

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const AppScreenShell(
        title: 'Semester Prediction Overview',
        child: Center(child: Text('Please sign in again to view predictions.')),
      );
    }

    final semesterId = _firestore.semesterDocumentId(
      classLevel: widget.classLevel,
      semester: widget.semester,
    );

    return AppScreenShell(
      title: widget.visiblePredictionType == 'class_test'
          ? 'Class Test Prediction Overview'
          : widget.visiblePredictionType == 'final_marks'
          ? 'Final Marks Prediction Overview'
          : 'Semester Prediction Overview',
      subtitle: widget.visiblePredictionType == 'class_test'
          ? 'Class-test results for the selected semester'
          : widget.visiblePredictionType == 'final_marks'
          ? 'Final-marks results for the selected semester'
          : 'Unified class-test and final-marks results for the selected semester',
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.academicProgressDoc(uid, semesterId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return _buildMessageCard(
              title: 'Prediction Data Unavailable',
              message:
                  'We could not load the latest semester prediction data right now. Please retry in a moment.',
            );
          }

          final data = snapshot.data?.data();
          if (data == null ||
              data['step1_data'] is! Map && data['step2_data'] is! Map) {
            return _buildMessageCard(
              title: 'No Prediction Data Found',
              message:
                  'No class test or final marks prediction is stored for Semester ${widget.semester} yet.',
            );
          }

          final classTestPrediction = data['step1_data'] is Map
              ? SemesterPrediction.fromAcademicProgressStep1(
                  data,
                  semesterDocId: semesterId,
                )
              : null;
          final finalMarksPrediction = data['step2_data'] is Map
              ? SemesterPrediction.fromAcademicProgressStep2(
                  data,
                  semesterDocId: semesterId,
                )
              : null;

          final displayedClassLevel =
              AcademicCatalog.normalizeClassLevel(
                data['selected_class']?.toString(),
              ) ??
              widget.classLevel;
          final displayedCourse =
              finalMarksPrediction?.course ??
              classTestPrediction?.course ??
              data['selected_course']?.toString() ??
              data['course']?.toString();
          final showClassTestSection =
              widget.visiblePredictionType == null ||
              widget.visiblePredictionType == 'class_test';
          final showFinalMarksSection =
              widget.visiblePredictionType == null ||
              widget.visiblePredictionType == 'final_marks';
          final visibleClassTestPrediction = showClassTestSection
              ? classTestPrediction
              : null;
          final visibleFinalMarksPrediction = showFinalMarksSection
              ? finalMarksPrediction
              : null;
          final hasBoth =
              visibleClassTestPrediction != null &&
              visibleFinalMarksPrediction != null;

          return ListView(
            children: [
              AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semester ${widget.semester} (${AcademicCatalog.classLevelLabel(displayedClassLevel)} - $displayedClassLevel)',
                      style: const TextStyle(
                        color: AppUiColors.title,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Course: ${AcademicCatalog.courseLabel(displayedCourse)}',
                      style: const TextStyle(color: AppUiColors.body),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (showClassTestSection)
                          _statusPill(
                            classTestPrediction != null
                                ? 'Class Test Prediction Available'
                                : 'Class Test Prediction Pending',
                          ),
                        if (showFinalMarksSection)
                          _statusPill(
                            finalMarksPrediction != null
                                ? 'Final Marks Prediction Available'
                                : 'Final Marks Prediction Pending',
                          ),
                        if (widget.initialPredictionType != null)
                          _statusPill(
                            widget.initialPredictionType == 'final_marks'
                                ? 'Latest action: Final Marks Prediction'
                                : 'Latest action: Class Test Prediction',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (visibleClassTestPrediction != null)
                _buildPredictionSection(
                  title: 'Class Test Prediction',
                  subtitle:
                      'Current class-test analysis, weak/strong areas, and subject-wise distribution.',
                  prediction: visibleClassTestPrediction,
                  emptyOutlookLabel:
                      'Next semester outlook is not available from this class-test result.',
                ),
              if (visibleClassTestPrediction != null &&
                  visibleFinalMarksPrediction != null)
                const SizedBox(height: 12),
              if (visibleFinalMarksPrediction != null)
                _buildPredictionSection(
                  title: 'Final Marks Prediction',
                  subtitle:
                      'Current final-marks analysis, weak/strong areas, and subject-wise distribution.',
                  prediction: visibleFinalMarksPrediction,
                  emptyOutlookLabel:
                      'This is the final semester. Next-semester outlook is not available.',
                ),
              if (hasBoth) ...[
                const SizedBox(height: 12),
                AppSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Combined View',
                        style: TextStyle(
                          color: AppUiColors.title,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Both class test and final marks predictions are available for Semester ${widget.semester}. Review both sections above to compare progress for the same subjects.',
                        style: const TextStyle(color: AppUiColors.body),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (widget.showContinueButton &&
                  visibleClassTestPrediction != null &&
                  visibleFinalMarksPrediction == null)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => SemesterPredictionStep2ActualScreen(
                            prediction: visibleClassTestPrediction,
                          ),
                        ),
                      );
                    },
                    child: const Text('Continue to Final Marks Prediction'),
                  ),
                ),
              if (widget.showHistoryButton)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed('/prediction-history'),
                    child: const Text('View Prediction History'),
                  ),
                ),
              if (widget.showHistoryButton && widget.showBackToSelectionButton)
                const SizedBox(height: 8),
              if (widget.showBackToSelectionButton)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pushReplacementNamed('/semester-selection'),
                    child: const Text('Back to Semester Selection'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMessageCard({
    required String title,
    required String message,
  }) {
    return ListView(
      children: [
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppUiColors.title,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: const TextStyle(color: AppUiColors.body),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPredictionSection({
    required String title,
    required String subtitle,
    required SemesterPrediction prediction,
    required String emptyOutlookLabel,
  }) {
    final marks = prediction.subjectMarks;
    final risk = prediction.subjectRisk;
    final strongSubjects = risk.entries
        .where((e) => e.value == 'Strong')
        .map((e) => e.key)
        .toList();
    final weakAreas = risk.entries
        .where(
          (e) => e.value == 'High Risk (KT)' || e.value == 'Needs Improvement',
        )
        .map((e) => e.key)
        .toList();
    final improvementAreas = risk.entries
        .where((e) => e.value == 'Average')
        .map((e) => e.key)
        .toList();
    final average = SemesterPredictionService.estimateAveragePercentage(marks);
    final nextForecast =
        SemesterPredictionService.forecastNextSemesterFromMetrics(
          semester: prediction.semester,
          subjectMarks: marks,
          overallRiskLevel: prediction.overallRiskLevel,
        );

    return Column(
      children: [
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: AppUiColors.title,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  _riskBadge(prediction.overallRiskLevel),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: const TextStyle(color: AppUiColors.body),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _metricTile(
                      label: 'Average',
                      value: '${average.toStringAsFixed(1)}%',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricTile(
                      label: 'Estimated GPA',
                      value: prediction.gpaEstimate.toStringAsFixed(2),
                    ),
                  ),
                ],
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
                'Subject-wise Bar Chart',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _axisPill('Y-axis: Score (%)'),
                  _axisPill('X-axis: Subjects'),
                  _axisPill('Tap or hover to inspect values'),
                ],
              ),
              const SizedBox(height: 10),
              _subjectBarChart(marks, risk),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _areaCard(
          title: 'Strong Areas',
          emptyText: 'No strong areas yet. Keep practicing.',
          items: strongSubjects,
          color: const Color(0xFF2E7D32),
          icon: Icons.trending_up_rounded,
        ),
        const SizedBox(height: 12),
        _areaCard(
          title: 'Weak Areas',
          emptyText: 'No high-risk weak areas found.',
          items: weakAreas,
          color: const Color(0xFFC62828),
          icon: Icons.warning_amber_rounded,
        ),
        const SizedBox(height: 12),
        _areaCard(
          title: 'Improvement Suggestions',
          emptyText: 'No medium-priority improvement areas found.',
          items: improvementAreas,
          color: const Color(0xFFEF6C00),
          icon: Icons.auto_graph_rounded,
        ),
        const SizedBox(height: 12),
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Study Recommendations',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              ...prediction.suggestions.map(
                (suggestion) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 18,
                          color: Color(0xFFB26A00),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(suggestion)),
                    ],
                  ),
                ),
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
                'Next Semester Performance Outlook',
                style: TextStyle(
                  color: AppUiColors.title,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              if (nextForecast == null)
                Text(emptyOutlookLabel)
              else ...[
                Text('Predicted Semester: Sem ${nextForecast.semester}'),
                Text(
                  'Expected Percentage: ${nextForecast.predictedPercentage.toStringAsFixed(1)}%',
                ),
                Text(
                  'Expected GPA: ${nextForecast.predictedGpa.toStringAsFixed(2)}',
                ),
                const SizedBox(height: 6),
                Text(nextForecast.guidance),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9FF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppUiColors.body,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _subjectBarChart(Map<String, double> marks, Map<String, String> risk) {
    final items = marks.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    if (items.isEmpty) {
      return const Text('No subject marks available to visualize.');
    }

    const chartHeight = 132.0;
    const chartWidthPerItem = 54.0;
    const yAxisLabels = [100, 75, 50, 25, 0];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDCE5F3)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 188,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 28,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: yAxisLabels
                        .map(
                          (value) => Text(
                            '$value',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppUiColors.body,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: items.length * chartWidthPerItem,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: List.generate(
                                5,
                                (_) => Container(
                                  height: 1,
                                  color: const Color(0xFFE3EAF5),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: items.map((entry) {
                              final barColor = _riskColor(risk[entry.key] ?? '');
                              final height = (entry.value / 100.0 * chartHeight)
                                  .clamp(12.0, chartHeight);
                              final shortName = _shortSubject(entry.key);
                              return SizedBox(
                                width: chartWidthPerItem,
                                child: Tooltip(
                                  message:
                                      '${entry.key}: ${entry.value.toStringAsFixed(1)}% (${risk[entry.key] ?? 'Pending'})',
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${entry.value.toStringAsFixed(0)}%',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppUiColors.body,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: 32,
                                        height: height,
                                        decoration: BoxDecoration(
                                          color: barColor,
                                          borderRadius: BorderRadius.circular(10),
                                          boxShadow: [
                                            BoxShadow(
                                              color: barColor.withValues(alpha: 0.18),
                                              blurRadius: 8,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      SizedBox(
                                        width: 48,
                                        child: Text(
                                          shortName,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: AppUiColors.body,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Subjects',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppUiColors.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _axisPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9FF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppUiColors.body,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _shortSubject(String full) {
    final words = full.split(' ').where((word) => word.isNotEmpty).toList();
    if (words.isEmpty) return full;
    if (words.length == 1) {
      return words.first.length > 6 ? words.first.substring(0, 6) : words.first;
    }
    if (words.length == 2) {
      final first = words.first.length > 4
          ? words.first.substring(0, 4)
          : words.first;
      final second = words.last.length > 4
          ? words.last.substring(0, 4)
          : words.last;
      return '$first\n$second';
    }
    final a = words[0].isNotEmpty ? words[0][0].toUpperCase() : '';
    final b = words[1].isNotEmpty ? words[1][0].toUpperCase() : '';
    return '$a$b';
  }

  Widget _metricTile({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD8E4FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppUiColors.body, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _areaCard({
    required String title,
    required String emptyText,
    required List<String> items,
    required Color color,
    required IconData icon,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: AppUiColors.title,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text(emptyText)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: items
                  .map(
                    (item) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: color.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        item,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _riskBadge(String risk) {
    final color = _riskColor(risk);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        risk,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Color _riskColor(String risk) {
    if (risk == 'Strong') return const Color(0xFF2E7D32);
    if (risk == 'Average') return const Color(0xFFEF6C00);
    if (risk == 'Needs Improvement') return const Color(0xFFE65100);
    if (risk == 'High Risk (KT)') return const Color(0xFFC62828);
    return AppUiColors.primaryBlue;
  }
}
