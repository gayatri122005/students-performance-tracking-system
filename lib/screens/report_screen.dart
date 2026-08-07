import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/report_snapshot.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/performance_analytics_service.dart';
import '../services/report_analytics_service.dart';
import '../services/report_pdf_service.dart';
import '../theme/app_ui.dart';

const _reportChartLeftPadding = 48.0;
const _reportChartRightPadding = 18.0;

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _auth = AuthService();
  final _firestore = FirestoreService();
  int? _selectedSemester;
  bool _isExporting = false;

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const AppScreenShell(
        title: 'Report',
        child: Center(child: Text('Not logged in')),
      );
    }

    return AppScreenShell(
      title: 'Report',
      subtitle:
          'Performance summary, academic insights, and downloadable PDF export',
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.userDoc(uid).snapshots(),
        builder: (context, userSnapshot) {
          if (userSnapshot.hasError) {
            return _buildLoadErrorState(
              title: 'Could not load your report workspace.',
              subtitle:
                  'Please retry after checking your connection and sign-in session.',
            );
          }
          if (userSnapshot.connectionState == ConnectionState.waiting &&
              !userSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final userData =
              userSnapshot.data?.data() ?? const <String, dynamic>{};
          final currentSelection = _firestore
              .resolveCurrentSelectionFromUserData(userData);
          final currentClass = currentSelection['selectedClass']?.toString();
          final currentCourse = currentSelection['course']?.toString();
          final effectiveSemester =
              _selectedSemester ?? currentSelection['selectedSemester'] as int?;

          if (currentClass == null) {
            return ListView(
              children: const [
                AppSurfaceCard(
                  child: Text(
                    'Select your class from the dashboard sidebar before opening your report.',
                  ),
                ),
              ],
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore.userAssessmentsQuery(uid).snapshots(),
            builder: (context, assessmentSnapshot) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _firestore.academicProgressStream(uid),
                builder: (context, progressSnapshot) {
                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _firestore.userPredictionsRef(uid).snapshots(),
                    builder: (context, predictionSnapshot) {
                      if (assessmentSnapshot.hasError ||
                          progressSnapshot.hasError ||
                          predictionSnapshot.hasError) {
                        return _buildLoadErrorState(
                          title: 'Report data is unavailable right now.',
                          subtitle:
                              'One of the report data streams failed while fetching your assessments, semester records, or predictions.',
                        );
                      }
                      if ((assessmentSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !assessmentSnapshot.hasData) ||
                          (progressSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !progressSnapshot.hasData) ||
                          (predictionSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !predictionSnapshot.hasData)) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final assessmentRecords =
                          (assessmentSnapshot.data?.docs ??
                                  const <
                                    QueryDocumentSnapshot<Map<String, dynamic>>
                                  >[])
                              .map((doc) => {...doc.data(), 'id': doc.id})
                              .toList();
                      final progressRecords =
                          (progressSnapshot.data?.docs ??
                                  const <
                                    QueryDocumentSnapshot<Map<String, dynamic>>
                                  >[])
                              .map((doc) => {...doc.data(), 'id': doc.id})
                              .toList();
                      final predictionRecords =
                          (predictionSnapshot.data?.docs ??
                                  const <
                                    QueryDocumentSnapshot<Map<String, dynamic>>
                                  >[])
                              .map((doc) => {...doc.data(), 'id': doc.id})
                              .toList();

                      final snapshot = ReportAnalyticsService.buildSnapshot(
                        userData: userData,
                        assessmentRecords: assessmentRecords,
                        academicProgressRecords: progressRecords,
                        benchmarkRecords: const <Map<String, dynamic>>[],
                        predictionRecords: predictionRecords,
                        currentCourse: currentCourse,
                        currentClassLevel: currentClass,
                        selectedSemester: effectiveSemester,
                      );

                      return Column(
                        children: [
                          _buildFilterCard(
                            currentClass: currentClass,
                            semesters: AcademicCatalog.getAvailableSemesters(
                              currentClass,
                            ),
                            effectiveSemester: effectiveSemester,
                            onExport: () => _generateReport(snapshot),
                            onShare: () => _generateReport(
                              snapshot,
                              shareAfterGeneration: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child:
                                (assessmentRecords.isEmpty &&
                                    progressRecords.isEmpty &&
                                    predictionRecords.isEmpty)
                                ? Center(
                                    child: Text(
                                      'No report data is available for $currentClass yet.',
                                    ),
                                  )
                                : _buildReportView(snapshot),
                          ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildLoadErrorState({
    required String title,
    required String subtitle,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(subtitle, style: const TextStyle(color: AppUiColors.body)),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterCard({
    required String currentClass,
    required List<int> semesters,
    required int? effectiveSemester,
    required VoidCallback onExport,
    required VoidCallback onShare,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Exportable Academic Report',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Current scope: $currentClass${effectiveSemester == null ? '' : ' | Semester $effectiveSemester'}',
            style: const TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 760;
              final dropdown = DropdownButtonFormField<int?>(
                initialValue: effectiveSemester,
                decoration: const InputDecoration(
                  labelText: 'Semester scope',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('All semesters'),
                  ),
                  ...semesters.map(
                    (semester) => DropdownMenuItem<int?>(
                      value: semester,
                      child: Text('Semester $semester'),
                    ),
                  ),
                ],
                onChanged: (value) {
                  setState(() {
                    _selectedSemester = value;
                  });
                },
              );

              final actions = Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _isExporting ? null : onExport,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded),
                    label: const Text('Download PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isExporting ? null : onShare,
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share PDF'),
                  ),
                ],
              );

              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [dropdown, const SizedBox(height: 12), actions],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: dropdown),
                  const SizedBox(width: 14),
                  actions,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReportView(ReportSnapshot snapshot) {
    final assessmentChartHeight = _responsiveChartHeight(
      context,
      compact: 214,
      regular: 236,
    );
    final semesterChartHeight = _responsiveChartHeight(
      context,
      compact: 222,
      regular: 244,
    );
    final growthChartHeight = _responsiveChartHeight(
      context,
      compact: 214,
      regular: 236,
    );

    return ListView(
      children: [
        _buildDetailsCard(snapshot),
        const SizedBox(height: 12),
        _buildPerformanceSummaryCard(snapshot),
        const SizedBox(height: 12),
        _buildSectionIntro(
          title: 'Charts & Visualizations',
          subtitle:
              'Assessment, semester, and growth charts are optimized for both phones and larger screens.',
        ),
        const SizedBox(height: 12),
        _buildChartCard(
          title: 'Assessment Trends',
          subtitle:
              'Bar chart of individual assessment scores in chronological order.',
          yAxisLabel: 'Score (%)',
          xAxisLabel: 'Assessments',
          child: SizedBox(
            height: assessmentChartHeight,
            child: CustomPaint(
              painter: _ReportAssessmentBarPainter(
                points: snapshot.dashboardData.assessmentTrend,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildChartCard(
          title: 'Semester-wise Performance',
          subtitle: 'Bar chart of semester performance across all semesters.',
          yAxisLabel: 'Score (%)',
          xAxisLabel: 'Semesters',
          child: SizedBox(
            height: semesterChartHeight,
            child: CustomPaint(
              painter: _ReportSemesterBarPainter(
                points: snapshot.dashboardData.semesterTrend,
                highlightedSemester: snapshot.focusedSemester?.semester,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildChartCard(
          title: 'Growth Graph',
          subtitle:
              'Line chart showing overall growth and changes across semesters.',
          yAxisLabel: 'Score (%)',
          xAxisLabel: 'Semesters',
          child: SizedBox(
            height: growthChartHeight,
            child: CustomPaint(
              painter: _ReportGrowthLinePainter(
                points: snapshot.dashboardData.semesterTrend,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildAnalysisCard(snapshot),
        const SizedBox(height: 12),
        _buildSuggestionsCard(snapshot),
        const SizedBox(height: 12),
        _buildSemesterSummaryCard(snapshot),
      ],
    );
  }

  Widget _buildDetailsCard(ReportSnapshot snapshot) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'User & Academic Details',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _responsiveMetricGrid(
            children: [
              _metricTile(title: 'Name', value: snapshot.userName),
              _metricTile(
                title: 'Course',
                value: '${snapshot.courseCode} | ${snapshot.courseLabel}',
                accent: const Color(0xFF0F8B8D),
              ),
              _metricTile(
                title: 'Current Class',
                value: '${snapshot.classLevel} | ${snapshot.classLabel}',
                accent: const Color(0xFFF2A93B),
              ),
              _metricTile(
                title: 'Selected Semester',
                value: snapshot.selectedSemesterLabel,
                accent: const Color(0xFF6D7A92),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPerformanceSummaryCard(ReportSnapshot snapshot) {
    final focusedSemester = snapshot.focusedSemester;
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Performance Summary',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Growth status: ${snapshot.growthLabel} (${snapshot.growthDelta >= 0 ? '+' : ''}${snapshot.growthDelta.toStringAsFixed(1)} pts)',
            style: const TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          _responsiveMetricGrid(
            children: [
              _metricTile(
                title: 'Overall Score',
                value: '${snapshot.overallScore.toStringAsFixed(1)}%',
              ),
              _metricTile(
                title: 'Class Test Prediction',
                value: snapshot.classTestPrediction.hasData
                    ? '${snapshot.classTestPrediction.value.toStringAsFixed(1)}%'
                    : 'Pending',
                accent: const Color(0xFF0F8B8D),
              ),
              _metricTile(
                title: 'Final Marks Prediction',
                value: snapshot.finalMarksPrediction.hasData
                    ? '${snapshot.finalMarksPrediction.value.toStringAsFixed(1)}%'
                    : 'Pending',
                accent: const Color(0xFFF2A93B),
              ),
              _metricTile(
                title: 'Estimated GPA',
                value: snapshot.finalMarksPrediction.hasData
                    ? snapshot.finalMarksPrediction.estimatedGpa
                          .toStringAsFixed(2)
                    : '--',
                accent: const Color(0xFF6D7A92),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF7FAFF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppUiColors.border),
            ),
            child: Text(
              focusedSemester == null
                  ? 'No semester-focused summary is available yet.'
                  : focusedSemester.hasData
                  ? 'Focused semester: ${focusedSemester.label} | ${focusedSemester.averageScore.toStringAsFixed(1)}% | GPA ${focusedSemester.gpa.toStringAsFixed(2)} | ${focusedSemester.predictionResult}'
                  : 'Focused semester: ${focusedSemester.label} | Prediction data pending',
              style: const TextStyle(color: AppUiColors.body, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard({
    required String title,
    required String subtitle,
    required String yAxisLabel,
    required String xAxisLabel,
    required Widget child,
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
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: AppUiColors.body)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _axisPill('Y-axis: $yAxisLabel'),
              _axisPill('X-axis: $xAxisLabel'),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 420;
              return Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  compact ? 8 : 12,
                  compact ? 10 : 12,
                  compact ? 8 : 12,
                  compact ? 6 : 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBFDFF),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppUiColors.border),
                ),
                child: child,
              );
            },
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

  Widget _buildAnalysisCard(ReportSnapshot snapshot) {
    final analysis = snapshot.dashboardData.areaAnalysis;
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Subject-wise Analysis',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 760;
              final strong = _analysisGroup(
                title: 'Strong Subjects',
                color: const Color(0xFF1B8E4B),
                items: analysis.strongAreas,
              );
              final weak = _analysisGroup(
                title: 'Weak Subjects',
                color: const Color(0xFFE0564A),
                items: analysis.weakAreas,
              );

              if (stacked) {
                return Column(
                  children: [strong, const SizedBox(height: 10), weak],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: strong),
                  const SizedBox(width: 10),
                  Expanded(child: weak),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsCard(ReportSnapshot snapshot) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Suggestions & Recommendations',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          ...snapshot.suggestions.map(
            (suggestion) => Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FBFE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppUiColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      color: Color(0x1A1F5FE5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: AppUiColors.primaryBlue,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      suggestion,
                      style: const TextStyle(
                        color: AppUiColors.body,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSemesterSummaryCard(ReportSnapshot snapshot) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Semester Summary',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 18,
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF4F8FF)),
              columns: const [
                DataColumn(label: Text('Class')),
                DataColumn(label: Text('Semester')),
                DataColumn(label: Text('Predicted %')),
                DataColumn(label: Text('GPA')),
                DataColumn(label: Text('CT Pred.')),
                DataColumn(label: Text('Assessments')),
                DataColumn(label: Text('Suggestion')),
              ],
              rows: snapshot.dashboardData.semesterSummaryRows.map((row) {
                final isFocused =
                    row.semester == snapshot.focusedSemester?.semester &&
                    row.classLevel == snapshot.focusedSemester?.classLevel;
                return DataRow(
                  color: isFocused
                      ? WidgetStateProperty.all(const Color(0xFFF5FAFF))
                      : null,
                  cells: [
                    DataCell(
                      Text(
                        row.classLevel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(Text('Sem ${row.semester}')),
                    DataCell(
                      Text(
                        row.hasData
                            ? '${row.predictedPercentage.toStringAsFixed(1)}%'
                            : 'Pending',
                      ),
                    ),
                    DataCell(
                      Text(
                        row.hasData ? row.estimatedGpa.toStringAsFixed(2) : '-',
                      ),
                    ),
                    DataCell(
                      Text(
                        row.hasData && row.classTestPredictionScore > 0
                            ? '${row.classTestPredictionScore.toStringAsFixed(1)}%'
                            : '-',
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: 140,
                        child: Text(
                          row.assessmentScores.isEmpty
                              ? 'No scores'
                              : row.assessmentScores
                                    .map((score) => score.toStringAsFixed(0))
                                    .join(', '),
                          style: const TextStyle(color: AppUiColors.body),
                        ),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: 280,
                        child: Text(
                          row.improvementSuggestion,
                          style: const TextStyle(color: AppUiColors.body),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricTile({
    required String title,
    required String value,
    Color accent = AppUiColors.primaryBlue,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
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
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _responsiveMetricGrid({required List<Widget> children}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final columns = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 420
            ? 2
            : 1;
        final itemWidth =
            (constraints.maxWidth - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: children
              .map((child) => SizedBox(width: itemWidth, child: child))
              .toList(),
        );
      },
    );
  }

  Widget _buildSectionIntro({required String title, required String subtitle}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: AppUiColors.body, height: 1.35),
          ),
        ],
      ),
    );
  }

  double _responsiveChartHeight(
    BuildContext context, {
    required double compact,
    required double regular,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 380) {
      return compact;
    }
    if (width < 760) {
      return (compact + regular) / 2;
    }
    return regular;
  }

  Widget _analysisGroup({
    required String title,
    required Color color,
    required List<String> items,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Text(
              'No data available yet.',
              style: TextStyle(color: AppUiColors.body),
            )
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
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: color.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Text(
                        item,
                        style: const TextStyle(color: AppUiColors.title),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Future<void> _generateReport(
    ReportSnapshot snapshot, {
    bool shareAfterGeneration = false,
  }) async {
    setState(() {
      _isExporting = true;
    });

    try {
      final generatedFile = await ReportPdfService.generateAndSave(snapshot);
      if (!mounted) {
        return;
      }

      if (shareAfterGeneration || generatedFile.savedPath == null) {
        await ReportPdfService.share(generatedFile);
      }
      if (!mounted) {
        return;
      }

      final message = generatedFile.savedPath == null
          ? 'Download Successful'
          : 'Download Successful: '; //${generatedFile.savedPath}
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            action: shareAfterGeneration || generatedFile.savedPath == null
                ? null
                : SnackBarAction(
                    label: 'Share',
                    onPressed: () {
                      unawaited(ReportPdfService.share(generatedFile));
                    },
                  ),
          ),
        );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Failed to generate report PDF: $error')),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
        });
      }
    }
  }
}

class _ReportAssessmentBarPainter extends CustomPainter {
  final List<AssessmentTrendPoint> points;

  const _ReportAssessmentBarPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    const left = _reportChartLeftPadding;
    const bottom = 48.0;
    const top = 24.0;
    const right = _reportChartRightPadding;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final axisPaint = Paint()
      ..color = const Color(0xFFD5DFEE)
      ..strokeWidth = 1.2;
    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF7)
      ..strokeWidth = 1;
    final axisLabelPainter = TextPainter(textDirection: TextDirection.ltr);
    axisLabelPainter.text = const TextSpan(
      text: 'Score (%)',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    axisLabelPainter.layout(maxWidth: 56);
    axisLabelPainter.paint(canvas, const Offset(2, 2));
    canvas.drawLine(
      Offset(left, top),
      Offset(left, size.height - bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(left, size.height - bottom),
      Offset(size.width - right, size.height - bottom),
      axisPaint,
    );

    if (points.isEmpty) {
      _paintEmptyText(
        canvas,
        size,
        'Complete assessments to unlock report trends.',
      );
      return;
    }

    for (var i = 0; i <= 4; i++) {
      final value = 100 - (i * 25);
      final y = top + (chartHeight * (i / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      axisLabelPainter.text = TextSpan(
        text: '$value',
        style: const TextStyle(color: AppUiColors.body, fontSize: 10),
      );
      axisLabelPainter.layout();
      axisLabelPainter.paint(canvas, Offset(2, y - 7));
    }

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(36.0, slotWidth * 0.5);
    final labelStep = points.length <= 5 || slotWidth >= 56 ? 1 : 2;
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final value = point.score.clamp(0.0, 100.0);
      final barHeight = (value / 100) * chartHeight;
      final x = left + ((i + 0.5) * slotWidth);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - (barWidth / 2),
          size.height - bottom - barHeight,
          barWidth,
          barHeight,
        ),
        const Radius.circular(8),
      );
      canvas.drawRRect(rect, Paint()..color = AppUiColors.primaryBlue);
      canvas.drawLine(
        Offset(x, size.height - bottom),
        Offset(x, size.height - bottom + 5),
        axisPaint,
      );
      if (i % labelStep == 0) {
        final textPainter = TextPainter(
          text: TextSpan(
            text: point.label,
            style: const TextStyle(color: AppUiColors.body, fontSize: 10),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 40);
        textPainter.paint(
          canvas,
          Offset(x - (textPainter.width / 2), size.height - bottom + 6),
        );
      }

      final valuePainter = TextPainter(
        text: TextSpan(
          text: '${point.score.toStringAsFixed(0)}%',
          style: const TextStyle(
            color: AppUiColors.title,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 44);
      valuePainter.paint(
        canvas,
        Offset(
          x - (valuePainter.width / 2),
          size.height - bottom - barHeight - 18,
        ),
      );
    }

    axisLabelPainter.text = const TextSpan(
      text: 'Assessments',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    axisLabelPainter.layout();
    axisLabelPainter.paint(
      canvas,
      Offset((size.width - axisLabelPainter.width) / 2, size.height - 18),
    );
  }

  void _paintEmptyText(Canvas canvas, Size size, String message) {
    final painter = TextPainter(
      text: TextSpan(
        text: message,
        style: const TextStyle(color: AppUiColors.body),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 32);
    painter.paint(
      canvas,
      Offset(
        (size.width - painter.width) / 2,
        (size.height - painter.height) / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _ReportAssessmentBarPainter oldDelegate) {
    return oldDelegate.points != points;
  }
}

class _ReportSemesterBarPainter extends CustomPainter {
  final List<SemesterPerformancePoint> points;
  final int? highlightedSemester;

  const _ReportSemesterBarPainter({
    required this.points,
    required this.highlightedSemester,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const left = _reportChartLeftPadding;
    const bottom = 48.0;
    const top = 24.0;
    const right = _reportChartRightPadding;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final axisPaint = Paint()
      ..color = const Color(0xFFD5DFEE)
      ..strokeWidth = 1.2;
    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF7)
      ..strokeWidth = 1;
    final axisLabelPainter = TextPainter(textDirection: TextDirection.ltr);
    axisLabelPainter.text = const TextSpan(
      text: 'Score (%)',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    axisLabelPainter.layout(maxWidth: 56);
    axisLabelPainter.paint(canvas, const Offset(2, 2));
    canvas.drawLine(
      Offset(left, top),
      Offset(left, size.height - bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(left, size.height - bottom),
      Offset(size.width - right, size.height - bottom),
      axisPaint,
    );

    if (points.isEmpty) {
      final painter = TextPainter(
        text: const TextSpan(
          text:
              'Semester performance will appear once prediction data is available.',
          style: TextStyle(color: AppUiColors.body),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width - 24);
      painter.paint(
        canvas,
        Offset(
          (size.width - painter.width) / 2,
          (size.height - painter.height) / 2,
        ),
      );
      return;
    }

    for (var i = 0; i <= 4; i++) {
      final value = 100 - (i * 25);
      final y = top + (chartHeight * (i / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      axisLabelPainter.text = TextSpan(
        text: '$value',
        style: const TextStyle(color: AppUiColors.body, fontSize: 10),
      );
      axisLabelPainter.layout();
      axisLabelPainter.paint(canvas, Offset(2, y - 7));
    }

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(36.0, slotWidth * 0.5);
    final labelStep = points.length <= 5 || slotWidth >= 56 ? 1 : 2;
    final labelStyle = const TextStyle(color: AppUiColors.body, fontSize: 10);
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final value = point.averageScore.clamp(0.0, 100.0);
      final barHeight = (value / 100) * chartHeight;
      final x = left + ((i + 0.5) * slotWidth);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - (barWidth / 2),
          size.height - bottom - barHeight,
          barWidth,
          barHeight,
        ),
        const Radius.circular(8),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..color = point.hasData
              ? (point.semester == highlightedSemester
                    ? const Color(0xFF0F8B8D)
                    : AppUiColors.primaryBlue)
              : const Color(0xFFD5DFEE),
      );
      canvas.drawLine(
        Offset(x, size.height - bottom),
        Offset(x, size.height - bottom + 5),
        axisPaint,
      );

      if (i % labelStep == 0 || point.semester == highlightedSemester) {
        final labelPainter = TextPainter(
          text: TextSpan(text: point.label, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 48);
        labelPainter.paint(
          canvas,
          Offset(x - (labelPainter.width / 2), size.height - bottom + 6),
        );
      }
      if (point.hasData) {
        final valuePainter = TextPainter(
          text: TextSpan(
            text: '${point.averageScore.toStringAsFixed(0)}%',
            style: const TextStyle(
              color: AppUiColors.title,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 44);
        valuePainter.paint(
          canvas,
          Offset(
            x - (valuePainter.width / 2),
            size.height - bottom - barHeight - 18,
          ),
        );
      }
    }

    axisLabelPainter.text = const TextSpan(
      text: 'Semesters',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    axisLabelPainter.layout();
    axisLabelPainter.paint(
      canvas,
      Offset((size.width - axisLabelPainter.width) / 2, size.height - 18),
    );
  }

  @override
  bool shouldRepaint(covariant _ReportSemesterBarPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.highlightedSemester != highlightedSemester;
  }
}

class _ReportGrowthLinePainter extends CustomPainter {
  final List<SemesterPerformancePoint> points;

  const _ReportGrowthLinePainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    const left = _reportChartLeftPadding;
    const bottom = 48.0;
    const top = 24.0;
    const right = _reportChartRightPadding;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final axisPaint = Paint()
      ..color = const Color(0xFFD5DFEE)
      ..strokeWidth = 1.2;
    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF7)
      ..strokeWidth = 1;
    final axisLabelPainter = TextPainter(textDirection: TextDirection.ltr);
    axisLabelPainter.text = const TextSpan(
      text: 'Score (%)',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    axisLabelPainter.layout(maxWidth: 56);
    axisLabelPainter.paint(canvas, const Offset(2, 2));
    canvas.drawLine(
      Offset(left, top),
      Offset(left, size.height - bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(left, size.height - bottom),
      Offset(size.width - right, size.height - bottom),
      axisPaint,
    );

    final growthPoints = points.where((point) => point.hasData).toList();
    if (growthPoints.isEmpty) {
      _paintEmptyText(
        canvas,
        size,
        'Growth data will appear once semester records are available.',
      );
      return;
    }

    final minValue = growthPoints
        .map((point) => point.averageScore)
        .reduce(math.min);
    final maxValue = growthPoints
        .map((point) => point.averageScore)
        .reduce(math.max);
    final range = math.max(10.0, (maxValue - minValue).abs());
    final offsets = <Offset>[];
    final labelStep =
        growthPoints.length <= 5 || chartWidth / growthPoints.length >= 44
        ? 1
        : 2;

    for (var i = 0; i < growthPoints.length; i++) {
      final denominator = growthPoints.length == 1
          ? 1
          : growthPoints.length - 1;
      final x = left + (i / denominator) * chartWidth;
      final normalized = (growthPoints[i].averageScore - minValue) / range;
      final y = size.height - bottom - (normalized * chartHeight);
      offsets.add(Offset(x, y));
    }

    for (var step = 0; step <= 4; step++) {
      final value = maxValue - ((maxValue - minValue) * (step / 4));
      final y = top + (chartHeight * (step / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      axisLabelPainter.text = TextSpan(
        text: '${value.round()}',
        style: const TextStyle(color: AppUiColors.body, fontSize: 10),
      );
      axisLabelPainter.layout();
      axisLabelPainter.paint(canvas, Offset(2, y - 7));
    }

    if (offsets.length > 1) {
      final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (var i = 0; i < offsets.length - 1; i++) {
        final current = offsets[i];
        final next = offsets[i + 1];
        final controlX = (current.dx + next.dx) / 2;
        linePath.quadraticBezierTo(controlX, current.dy, next.dx, next.dy);
      }
      canvas.drawPath(
        linePath,
        Paint()
          ..color = const Color(0xFF0F8B8D)
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke,
      );
    }

    for (var i = 0; i < offsets.length; i++) {
      canvas.drawLine(
        Offset(offsets[i].dx, size.height - bottom),
        Offset(offsets[i].dx, size.height - bottom + 5),
        axisPaint,
      );
      canvas.drawCircle(
        offsets[i],
        4.5,
        Paint()..color = AppUiColors.primaryBlue,
      );
      canvas.drawCircle(offsets[i], 2.2, Paint()..color = Colors.white);
      final valuePainter = TextPainter(
        text: TextSpan(
          text: '${growthPoints[i].averageScore.toStringAsFixed(0)}%',
          style: const TextStyle(
            color: AppUiColors.title,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 44);
      valuePainter.paint(
        canvas,
        Offset(offsets[i].dx - (valuePainter.width / 2), offsets[i].dy - 18),
      );
      if (i % labelStep == 0 || i == offsets.length - 1) {
        final labelPainter = TextPainter(
          text: TextSpan(
            text: growthPoints[i].label,
            style: const TextStyle(color: AppUiColors.body, fontSize: 10),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 48);
        labelPainter.paint(
          canvas,
          Offset(
            offsets[i].dx - (labelPainter.width / 2),
            size.height - bottom + 6,
          ),
        );
      }
    }

    axisLabelPainter.text = const TextSpan(
      text: 'Semesters',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    axisLabelPainter.layout();
    axisLabelPainter.paint(
      canvas,
      Offset((size.width - axisLabelPainter.width) / 2, size.height - 18),
    );
  }

  void _paintEmptyText(Canvas canvas, Size size, String message) {
    final painter = TextPainter(
      text: TextSpan(
        text: message,
        style: const TextStyle(color: AppUiColors.body),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 32);
    painter.paint(
      canvas,
      Offset(
        (size.width - painter.width) / 2,
        (size.height - painter.height) / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _ReportGrowthLinePainter oldDelegate) {
    return oldDelegate.points != points;
  }
}
