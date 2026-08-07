import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/performance_analytics_service.dart';
import '../theme/app_ui.dart';

const _performanceChartLeftPadding = 48.0;
const _performanceChartRightPadding = 18.0;

class PerformanceScreen extends StatefulWidget {
  final Map<String, dynamic>? storedSnapshot;
  final String titleText;
  final String? subtitleText;

  const PerformanceScreen({
    super.key,
    this.storedSnapshot,
    this.titleText = 'Performance',
    this.subtitleText =
        'Assessment trends, semester comparisons, predictions, and academic insights',
  });

  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  final _auth = AuthService();
  final _firestore = FirestoreService();
  int? _selectedAssessmentIndex;
  int? _selectedSemesterIndex;

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return AppScreenShell(
        title: widget.titleText,
        child: Center(child: Text('Not logged in')),
      );
    }

    if (widget.storedSnapshot != null) {
      final dashboardData = PerformanceAnalyticsService.deserializeDashboardData(
        widget.storedSnapshot!,
      );
      return AppScreenShell(
        title: widget.titleText,
        subtitle: widget.subtitleText,
        child: _buildDashboardDataView(
          dashboardData: dashboardData,
          currentClass: dashboardData.activeClassLevel,
        ),
      );
    }

    return AppScreenShell(
      title: widget.titleText,
      subtitle: widget.subtitleText,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.userDoc(uid).snapshots(),
        builder: (context, userSnapshot) {
          if (userSnapshot.hasError) {
            return _buildLoadErrorState(
              title: 'Could not load your performance workspace.',
              subtitle:
                  'Please retry when your connection is stable and your account session is active.',
            );
          }
          final currentSelection = _firestore
              .resolveCurrentSelectionFromUserData(userSnapshot.data?.data());
          final currentClass = currentSelection['selectedClass']?.toString();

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
                          title: 'Performance analytics are unavailable right now.',
                          subtitle:
                              'A data stream failed while loading your assessments, predictions, or semester records.',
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

                      return _buildPerformanceView(
                        currentClass: currentClass,
                        assessmentDocs:
                            assessmentSnapshot.data?.docs ??
                            const <
                              QueryDocumentSnapshot<Map<String, dynamic>>
                            >[],
                        progressDocs:
                            progressSnapshot.data?.docs ??
                            const <
                              QueryDocumentSnapshot<Map<String, dynamic>>
                            >[],
                        predictionDocs:
                            predictionSnapshot.data?.docs ??
                            const <
                              QueryDocumentSnapshot<Map<String, dynamic>>
                            >[],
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
          Text(
            subtitle,
            style: const TextStyle(color: AppUiColors.body),
          ),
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

  Widget _buildPerformanceView({
    required String? currentClass,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> assessmentDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> progressDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> predictionDocs,
  }) {
    if (currentClass == null) {
      return const Center(
        child: Text(
          'Select your class from the dashboard sidebar to view performance analytics.',
        ),
      );
    }

    final assessmentRecords = assessmentDocs
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();
    final progressRecords = progressDocs
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();
    final predictionRecords = predictionDocs
        .map((doc) => {...doc.data(), 'id': doc.id})
        .toList();

    if (assessmentRecords.isEmpty &&
        progressRecords.isEmpty &&
        predictionRecords.isEmpty) {
      return Center(
        child: Text('No performance data available for $currentClass yet'),
      );
    }

    final dashboardData = PerformanceAnalyticsService.buildDashboardData(
      assessmentRecords: assessmentRecords,
      academicProgressRecords: progressRecords,
      currentClassLevel: currentClass,
      benchmarkRecords: const <Map<String, dynamic>>[],
      predictionRecords: predictionRecords,
    );

    return _buildDashboardDataView(
      dashboardData: dashboardData,
      currentClass: currentClass,
    );
  }

  Widget _buildDashboardDataView({
    required PerformanceDashboardData dashboardData,
    required String? currentClass,
  }) {
    final assessmentPoints = dashboardData.assessmentTrend;
    final semesterPoints = dashboardData.semesterTrend;
    final effectiveAssessmentIndex = assessmentPoints.isEmpty
        ? null
        : ((_selectedAssessmentIndex != null &&
                  _selectedAssessmentIndex! < assessmentPoints.length)
              ? _selectedAssessmentIndex
              : assessmentPoints.length - 1);
    final effectiveSemesterIndex = semesterPoints.isEmpty
        ? null
        : ((_selectedSemesterIndex != null &&
                  _selectedSemesterIndex! < semesterPoints.length)
              ? _selectedSemesterIndex
              : semesterPoints.lastIndexWhere((item) => item.hasData) >= 0
              ? semesterPoints.lastIndexWhere((item) => item.hasData)
              : 0);
    final selectedAssessment = effectiveAssessmentIndex == null
        ? null
        : assessmentPoints[effectiveAssessmentIndex];
    final selectedSemester = effectiveSemesterIndex == null
        ? null
        : semesterPoints[effectiveSemesterIndex];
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

    return ListView(
      children: [
        _buildSectionIntro(
          title: 'Charts & Visualizations',
          subtitle:
              'Assessment and semester charts are framed for easier reading on phones and larger screens.',
        ),
        const SizedBox(height: 12),
        _buildAssessmentTrendCard(
          assessmentPoints: assessmentPoints,
          effectiveAssessmentIndex: effectiveAssessmentIndex,
          selectedAssessment: selectedAssessment,
          chartHeight: assessmentChartHeight,
        ),
        const SizedBox(height: 12),
        _buildSemesterComparisonCard(
          semesterPoints: semesterPoints,
          effectiveSemesterIndex: effectiveSemesterIndex,
          selectedSemester: selectedSemester,
          chartHeight: semesterChartHeight,
        ),
        const SizedBox(height: 12),
        _buildClassComparisonCard(dashboardData.classComparison),
        const SizedBox(height: 12),
        _buildPredictionsCard(
          dashboardData.classTestPrediction,
          dashboardData.finalMarksPrediction,
        ),
        const SizedBox(height: 12),
        _buildAreaAnalysisCard(dashboardData.areaAnalysis),
        const SizedBox(height: 12),
        _buildSemesterSummaryTable(dashboardData.semesterSummaryRows),
      ],
    );
  }

  Widget _buildAssessmentTrendCard({
    required List<AssessmentTrendPoint> assessmentPoints,
    required int? effectiveAssessmentIndex,
    required AssessmentTrendPoint? selectedAssessment,
    required double chartHeight,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Assessment Trends',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Bar chart of all previous assessment scores for the active class.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 12),
          _chartAxisGuide(
            yAxisLabel: 'Score (%)',
            xAxisLabel: 'Assessments',
            hint: 'Tap a bar to inspect the recorded score.',
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  if (assessmentPoints.isEmpty) return;
                  final index = _resolveChartIndex(
                    localX: details.localPosition.dx,
                    chartWidth: constraints.maxWidth,
                    count: assessmentPoints.length,
                    leftPadding: _performanceChartLeftPadding,
                    rightPadding: _performanceChartRightPadding,
                  );
                  if (index == null) return;
                  setState(() => _selectedAssessmentIndex = index);
                },
                child: _chartFrame(
                  context,
                  child: SizedBox(
                    height: chartHeight,
                    child: CustomPaint(
                      painter: _AssessmentBarChartPainter(
                        points: assessmentPoints,
                        selectedIndex: effectiveAssessmentIndex,
                      ),
                      child: assessmentPoints.isEmpty
                          ? const Center(
                              child: Text(
                                'Assessment trend data will appear after you complete assessments.',
                                style: TextStyle(color: AppUiColors.body),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
          if (assessmentPoints.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(assessmentPoints.length, (index) {
                final point = assessmentPoints[index];
                return ChoiceChip(
                  label: Text(point.label),
                  selected: effectiveAssessmentIndex == index,
                  onSelected: (_) {
                    setState(() => _selectedAssessmentIndex = index);
                  },
                );
              }),
            ),
          ],
          if (selectedAssessment != null) ...[
            const SizedBox(height: 12),
            _selectionSummaryCard(
              title: 'Selected Assessment',
              subtitle:
                  '${selectedAssessment.score.toStringAsFixed(1)}% | ${selectedAssessment.performanceLevel} | ${_formatDate(selectedAssessment.timestamp)}',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSemesterComparisonCard({
    required List<SemesterPerformancePoint> semesterPoints,
    required int? effectiveSemesterIndex,
    required SemesterPerformancePoint? selectedSemester,
    required double chartHeight,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Semester-wise Comparison',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Bar chart of semester performance across all semesters.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 12),
          _chartAxisGuide(
            yAxisLabel: 'Score (%)',
            xAxisLabel: 'Semesters',
            hint: 'Tap a semester bar to compare it with the rest.',
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  if (semesterPoints.isEmpty) return;
                  final index = _resolveChartIndex(
                    localX: details.localPosition.dx,
                    chartWidth: constraints.maxWidth,
                    count: semesterPoints.length,
                    leftPadding: _performanceChartLeftPadding,
                    rightPadding: _performanceChartRightPadding,
                  );
                  if (index == null) return;
                  setState(() => _selectedSemesterIndex = index);
                },
                child: _chartFrame(
                  context,
                  child: SizedBox(
                    height: chartHeight,
                    child: CustomPaint(
                      painter: _SemesterBarChartPainter(
                        points: semesterPoints,
                        selectedIndex: effectiveSemesterIndex,
                      ),
                      child: semesterPoints.isEmpty
                          ? const Center(
                              child: Text(
                                'Semester analytics will appear after prediction data is synced.',
                                style: TextStyle(color: AppUiColors.body),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
          if (semesterPoints.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(semesterPoints.length, (index) {
                final point = semesterPoints[index];
                return ChoiceChip(
                  label: Text(point.label),
                  selected: effectiveSemesterIndex == index,
                  onSelected: (_) {
                    setState(() => _selectedSemesterIndex = index);
                  },
                );
              }),
            ),
          ],
          if (selectedSemester != null) ...[
            const SizedBox(height: 12),
            _selectionSummaryCard(
              title: 'Selected Semester',
              subtitle: selectedSemester.hasData
                  ? '${selectedSemester.label} | ${selectedSemester.averageScore.toStringAsFixed(1)}% | GPA ${selectedSemester.gpa.toStringAsFixed(2)} | ${selectedSemester.predictionResult}'
                  : '${selectedSemester.label} | No prediction record available yet',
            ),
          ],
        ],
      ),
    );
  }

  Widget _chartAxisGuide({
    required String yAxisLabel,
    required String xAxisLabel,
    required String hint,
  }) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        _axisPill('Y-axis: $yAxisLabel'),
        _axisPill('X-axis: $xAxisLabel'),
        _axisPill(hint),
      ],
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

  int? _resolveChartIndex({
    required double localX,
    required double chartWidth,
    required int count,
    required double leftPadding,
    required double rightPadding,
  }) {
    if (count <= 0) {
      return null;
    }
    final usableWidth = math.max(1.0, chartWidth - leftPadding - rightPadding);
    final clampedX = (localX - leftPadding).clamp(0.0, usableWidth - 0.001);
    final slotWidth = usableWidth / count;
    return (clampedX / slotWidth).floor().clamp(0, count - 1);
  }

  Widget _buildClassComparisonCard(
    ClassPerformanceComparisonSnapshot classComparison,
  ) {
    final completedSlices = classComparison.slices
        .where((slice) => slice.hasCompletedPrediction)
        .toList();
    final pendingSlices = classComparison.slices
        .where((slice) => !slice.hasCompletedPrediction)
        .toList();

    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Class-wise Performance',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pie chart of completed class predictions. Pending classes stay listed separately until final marks predictions are completed.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 720;
              final chart = _chartFrame(
                context,
                child: SizedBox(
                  width: stacked ? double.infinity : 220,
                  height: 220,
                  child: CustomPaint(
                    painter: _ClassComparisonPiePainter(
                      slices: completedSlices,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Completed Classes',
                            style: TextStyle(color: AppUiColors.body),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            completedSlices.isEmpty
                                ? 'Pending'
                                : '${classComparison.userAverage.toStringAsFixed(1)}%',
                            style: const TextStyle(
                              color: AppUiColors.title,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${classComparison.completedClassCount}/3 classes',
                            style: const TextStyle(color: AppUiColors.body),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              final detailsContent = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _metricTile(
                        title: 'Completed Classes',
                        value: '${classComparison.completedClassCount}',
                        accent: AppUiColors.primaryBlue,
                      ),
                      _metricTile(
                        title: 'Pending Classes',
                        value: '${classComparison.pendingClassCount}',
                        accent: const Color(0xFFF2A93B),
                      ),
                      _metricTile(
                        title: 'Active Class',
                        value: classComparison.slices
                            .firstWhere(
                              (slice) => slice.isActive,
                              orElse: () => classComparison.slices.first,
                            )
                            .statusLabel,
                        accent: const Color(0xFF0F8B8D),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...classComparison.slices.map((slice) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: slice.hasCompletedPrediction
                                  ? _sliceColor(slice.classLevel)
                                  : const Color(0xFFD7E1EE),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              slice.label,
                              style: TextStyle(
                                color: slice.isActive
                                    ? AppUiColors.title
                                    : AppUiColors.body,
                                fontWeight: slice.isActive
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            slice.statusLabel,
                            style: TextStyle(
                              color: slice.hasCompletedPrediction
                                  ? AppUiColors.title
                                  : AppUiColors.body,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (pendingSlices.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: pendingSlices
                          .map(
                            (slice) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF6F8FB),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFD7E1EE),
                                ),
                              ),
                              child: Text('${slice.label}: Pending'),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    'Source: ${classComparison.sourceLabel}',
                    style: const TextStyle(color: AppUiColors.body),
                  ),
                ],
              );

              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    chart,
                    const SizedBox(height: 12),
                    detailsContent,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  chart,
                  const SizedBox(width: 18),
                  Expanded(child: detailsContent),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPredictionsCard(
    PredictionGaugeSnapshot classTestPrediction,
    PredictionGaugeSnapshot finalMarksPrediction,
  ) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Performance Predictions',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Predicted class test and final marks outlook with GPA and percentile estimates.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 760;
              if (stacked) {
                return Column(
                  children: [
                    _predictionCard(classTestPrediction),
                    const SizedBox(height: 12),
                    _predictionCard(finalMarksPrediction),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _predictionCard(classTestPrediction)),
                  const SizedBox(width: 12),
                  Expanded(child: _predictionCard(finalMarksPrediction)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAreaAnalysisCard(AreaAnalysisSnapshot areaAnalysis) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Strength vs Weakness Analysis',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Classification based on assessment history, progress records, and prediction outlook.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 760;
              final chart = _chartFrame(
                context,
                child: SizedBox(
                  width: stacked ? double.infinity : 180,
                  height: 180,
                  child: CustomPaint(
                    painter: _DistributionPiePainter(
                      distribution: areaAnalysis.distribution,
                    ),
                  ),
                ),
              );
              final content = Expanded(
                child: Column(
                  children: [
                    _areaGroup(
                      title: 'Strong Areas',
                      color: const Color(0xFF1B8E4B),
                      items: areaAnalysis.strongAreas,
                    ),
                    const SizedBox(height: 10),
                    _areaGroup(
                      title: 'Developing Areas',
                      color: const Color(0xFFF2A93B),
                      items: areaAnalysis.developingAreas,
                    ),
                    const SizedBox(height: 10),
                    _areaGroup(
                      title: 'Weak Areas',
                      color: const Color(0xFFE0564A),
                      items: areaAnalysis.weakAreas,
                    ),
                  ],
                ),
              );

              if (stacked) {
                return Column(
                  children: [chart, const SizedBox(height: 12), content],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [chart, const SizedBox(width: 18), content],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSemesterSummaryTable(List<SemesterSummaryRow> rows) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Semester Summary Table',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Predicted percentage, class test prediction, assessment scores, and suggestions across FY, SY, and TY.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          ...['FY', 'SY', 'TY'].map((classLevel) {
            final classRows = rows
                .where((row) => row.classLevel == classLevel)
                .toList();
            if (classRows.isEmpty) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${classRows.first.classLabel} ($classLevel)',
                    style: const TextStyle(
                      color: AppUiColors.title,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 18,
                      headingRowColor: WidgetStateProperty.all(
                        const Color(0xFFF4F8FF),
                      ),
                      columns: const [
                        DataColumn(label: Text('Semester')),
                        DataColumn(label: Text('Predicted %')),
                        DataColumn(label: Text('CT Pred.')),
                        DataColumn(label: Text('Assessments')),
                        DataColumn(label: Text('Est. GPA')),
                        DataColumn(label: Text('Suggestion')),
                      ],
                      rows: classRows.map((row) {
                        return DataRow(
                          cells: [
                            DataCell(
                              Text(
                                'Sem ${row.semester}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                row.hasData
                                    ? '${row.predictedPercentage.toStringAsFixed(1)}%'
                                    : 'Pending',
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
                                            .map(
                                              (score) =>
                                                  score.toStringAsFixed(0),
                                            )
                                            .join(', '),
                                  style: const TextStyle(
                                    color: AppUiColors.body,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                row.hasData
                                    ? row.estimatedGpa.toStringAsFixed(2)
                                    : '-',
                              ),
                            ),
                            DataCell(
                              SizedBox(
                                width: 260,
                                child: Text(
                                  row.improvementSuggestion,
                                  style: const TextStyle(
                                    color: AppUiColors.body,
                                  ),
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
          }),
        ],
      ),
    );
  }

  Widget _predictionCard(PredictionGaugeSnapshot prediction) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            prediction.label,
            style: const TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _chartFrame(
            context,
            child: SizedBox(
              height: 150,
              child: CustomPaint(
                painter: _PredictionGaugePainter(
                  value: prediction.value,
                  isPending: !prediction.hasData,
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        prediction.hasData
                            ? '${prediction.value.toStringAsFixed(0)}%'
                            : 'Pending',
                        style: const TextStyle(
                          color: AppUiColors.title,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        prediction.band,
                        style: const TextStyle(color: AppUiColors.body),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _metricTile(
                title: 'Estimated GPA',
                value: prediction.hasData
                    ? prediction.estimatedGpa.toStringAsFixed(2)
                    : '--',
                accent: const Color(0xFF0F8B8D),
              ),
              _metricTile(
                title: 'Percentile',
                value: prediction.hasData
                    ? '${prediction.percentile.toStringAsFixed(0)}th'
                    : '--',
                accent: const Color(0xFFF2A93B),
              ),
              _metricTile(
                title: 'Confidence',
                value: prediction.hasData
                    ? '${prediction.confidence.toStringAsFixed(0)}%'
                    : '--',
                accent: AppUiColors.primaryBlue,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            prediction.rationale,
            style: const TextStyle(color: AppUiColors.body, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _areaGroup({
    required String title,
    required Color color,
    required List<String> items,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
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

  Widget _metricTile({
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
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

  Widget _buildSectionIntro({
    required String title,
    required String subtitle,
  }) {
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

  Widget _chartFrame(BuildContext context, {required Widget child}) {
    final compact = MediaQuery.sizeOf(context).width < 420;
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

  Widget _selectionSummaryCard({
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAFF),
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
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: AppUiColors.body)),
        ],
      ),
    );
  }

  Color _sliceColor(String classLevel) {
    switch (classLevel) {
      case 'FY':
        return AppUiColors.primaryBlue;
      case 'SY':
        return const Color(0xFF0F8B8D);
      default:
        return const Color(0xFFF2A93B);
    }
  }

  String _formatDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }
}

class _AssessmentBarChartPainter extends CustomPainter {
  final List<AssessmentTrendPoint> points;
  final int? selectedIndex;

  const _AssessmentBarChartPainter({
    required this.points,
    required this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const left = _performanceChartLeftPadding;
    const bottom = 48.0;
    const top = 24.0;
    const right = _performanceChartRightPadding;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final axisPaint = Paint()
      ..color = const Color(0xFFD5DFEE)
      ..strokeWidth = 1.2;
    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF7)
      ..strokeWidth = 1;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    textPainter.text = const TextSpan(
      text: 'Score (%)',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    textPainter.layout(maxWidth: 56);
    textPainter.paint(canvas, const Offset(2, 2));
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

    if (points.isEmpty) return;

    for (var i = 0; i <= 4; i++) {
      final value = 100 - (i * 25);
      final y = top + (chartHeight * (i / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: '$value',
        style: const TextStyle(color: AppUiColors.body, fontSize: 10),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(2, y - 7));
    }

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(34.0, slotWidth * 0.5);
    final labelStep = points.length <= 5 || slotWidth >= 56 ? 1 : 2;
    const labelStyle = TextStyle(color: AppUiColors.body, fontSize: 10);
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final isSelected = selectedIndex == i;
      final value = point.score.clamp(0.0, 100.0);
      final barHeight = (value / 100) * chartHeight;
      final x = left + ((i + 0.5) * slotWidth);
      if (isSelected) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x - (slotWidth * 0.42),
              top / 2,
              slotWidth * 0.84,
              chartHeight + 18,
            ),
            const Radius.circular(16),
          ),
          Paint()..color = AppUiColors.primaryBlue.withValues(alpha: 0.08),
        );
      }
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
          ..color = isSelected
              ? const Color(0xFF0F8B8D)
              : AppUiColors.primaryBlue,
      );
      canvas.drawLine(
        Offset(x, size.height - bottom),
        Offset(x, size.height - bottom + 5),
        axisPaint,
      );

      if (i % labelStep == 0 || isSelected) {
        final labelPainter = TextPainter(
          text: TextSpan(text: point.label, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 40);
        labelPainter.paint(
          canvas,
          Offset(x - (labelPainter.width / 2), size.height - bottom + 6),
        );
      }
      if (isSelected) {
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
    }

    textPainter.text = const TextSpan(
      text: 'Assessments',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset((size.width - textPainter.width) / 2, size.height - 18),
    );
  }

  @override
  bool shouldRepaint(covariant _AssessmentBarChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}

class _SemesterBarChartPainter extends CustomPainter {
  final List<SemesterPerformancePoint> points;
  final int? selectedIndex;

  const _SemesterBarChartPainter({
    required this.points,
    required this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const left = _performanceChartLeftPadding;
    const bottom = 48.0;
    const top = 24.0;
    const right = _performanceChartRightPadding;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final axisPaint = Paint()
      ..color = const Color(0xFFD5DFEE)
      ..strokeWidth = 1.2;
    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF7)
      ..strokeWidth = 1;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    textPainter.text = const TextSpan(
      text: 'Score (%)',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    textPainter.layout(maxWidth: 56);
    textPainter.paint(canvas, const Offset(2, 2));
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

    if (points.isEmpty) return;

    for (var i = 0; i <= 4; i++) {
      final value = 100 - (i * 25);
      final y = top + (chartHeight * (i / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: '$value',
        style: const TextStyle(color: AppUiColors.body, fontSize: 10),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(2, y - 7));
    }

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(34.0, slotWidth * 0.5);
    final labelStep = points.length <= 5 || slotWidth >= 56 ? 1 : 2;
    final labelStyle = const TextStyle(color: AppUiColors.body, fontSize: 10);
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final value = point.averageScore.clamp(0.0, 100.0);
      final barHeight = (value / 100) * chartHeight;
      final x = left + ((i + 0.5) * slotWidth);
      if (selectedIndex == i) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x - (slotWidth * 0.42),
              top / 2,
              slotWidth * 0.84,
              chartHeight + 18,
            ),
            const Radius.circular(16),
          ),
          Paint()..color = AppUiColors.primaryBlue.withValues(alpha: 0.08),
        );
      }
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
          ..color = selectedIndex == i
              ? const Color(0xFF0F8B8D)
              : (point.hasData
                    ? AppUiColors.primaryBlue
                    : const Color(0xFFD5DFEE)),
      );
      canvas.drawLine(
        Offset(x, size.height - bottom),
        Offset(x, size.height - bottom + 5),
        axisPaint,
      );

      if (i % labelStep == 0 || selectedIndex == i) {
        final labelPainter = TextPainter(
          text: TextSpan(text: point.label, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 48);
        labelPainter.paint(
          canvas,
          Offset(x - (labelPainter.width / 2), size.height - bottom + 6),
        );
      }
      if (selectedIndex == i && point.hasData) {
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

    textPainter.text = const TextSpan(
      text: 'Semesters',
      style: TextStyle(
        color: AppUiColors.body,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset((size.width - textPainter.width) / 2, size.height - 18),
    );
  }

  @override
  bool shouldRepaint(covariant _SemesterBarChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}

class _ClassComparisonPiePainter extends CustomPainter {
  final List<ClassAverageSlice> slices;

  const _ClassComparisonPiePainter({required this.slices});

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(
      0,
      (runningTotal, slice) => runningTotal + slice.average,
    );
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) / 2.4,
    );

    if (total <= 0) {
      canvas.drawCircle(
        rect.center,
        rect.width / 2,
        Paint()..color = const Color(0xFFE8EDF5),
      );
      return;
    }

    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = (slice.average / total) * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        sweep,
        true,
        Paint()..color = _colorFor(slice.classLevel),
      );
      start += sweep;
    }

    canvas.drawCircle(
      rect.center,
      rect.width * 0.28,
      Paint()..color = Colors.white,
    );
  }

  Color _colorFor(String classLevel) {
    switch (classLevel) {
      case 'FY':
        return AppUiColors.primaryBlue;
      case 'SY':
        return const Color(0xFF0F8B8D);
      default:
        return const Color(0xFFF2A93B);
    }
  }

  @override
  bool shouldRepaint(covariant _ClassComparisonPiePainter oldDelegate) {
    return oldDelegate.slices != slices;
  }
}

class _DistributionPiePainter extends CustomPainter {
  final StrengthDistribution distribution;

  const _DistributionPiePainter({required this.distribution});

  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      distribution.strong.toDouble(),
      distribution.developing.toDouble(),
      distribution.weak.toDouble(),
    ];
    final colors = const [
      Color(0xFF1B8E4B),
      Color(0xFFF2A93B),
      Color(0xFFE0564A),
    ];
    final total = values.fold<double>(
      0,
      (runningTotal, value) => runningTotal + value,
    );
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) / 2.3,
    );

    if (total <= 0) {
      canvas.drawCircle(
        rect.center,
        rect.width / 2,
        Paint()..color = const Color(0xFFE8EDF5),
      );
      return;
    }

    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * math.pi * 2;
      canvas.drawArc(rect, start, sweep, true, Paint()..color = colors[i]);
      start += sweep;
    }

    canvas.drawCircle(
      rect.center,
      rect.width * 0.28,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _DistributionPiePainter oldDelegate) {
    return oldDelegate.distribution != distribution;
  }
}

class _PredictionGaugePainter extends CustomPainter {
  final double value;
  final bool isPending;

  const _PredictionGaugePainter({
    required this.value,
    required this.isPending,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.32;
    final background = Paint()
      ..color = const Color(0xFFE1E8F2)
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final foreground = Paint()
      ..color = isPending ? const Color(0xFFB8C5D6) : _colorForValue(value)
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, background);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * (value.clamp(0, 100) / 100),
      false,
      foreground,
    );
  }

  Color _colorForValue(double score) {
    if (score >= 75) return const Color(0xFF1B8E4B);
    if (score >= 55) return const Color(0xFFF2A93B);
    return const Color(0xFFE0564A);
  }

  @override
  bool shouldRepaint(covariant _PredictionGaugePainter oldDelegate) {
    return oldDelegate.value != value || oldDelegate.isPending != isPending;
  }
}
