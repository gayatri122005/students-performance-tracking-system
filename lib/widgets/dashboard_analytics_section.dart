import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../models/dashboard_model.dart';
import '../services/dashboard_analytics_service.dart';
import '../services/firestore_service.dart';
import '../theme/app_ui.dart';
import 'loading.dart';

class DashboardAnalyticsSection extends StatefulWidget {
  final String uid;
  final FirestoreService firestore;
  final Map<String, dynamic> currentSelection;

  const DashboardAnalyticsSection({
    super.key,
    required this.uid,
    required this.firestore,
    required this.currentSelection,
  });

  @override
  State<DashboardAnalyticsSection> createState() =>
      _DashboardAnalyticsSectionState();
}

class _DashboardAnalyticsSectionState extends State<DashboardAnalyticsSection> {
  int? _selectedChartIndex;
  String? _selectedSemesterId;

  static const _panelColor = Color(0xFFF8FAFE);
  static const _panelBorder = AppUiColors.border;
  static const _mutedText = AppUiColors.body;
  static const _strongText = AppUiColors.title;
  static const _mint = Color(0xFF2F9D62);
  static const _blue = AppUiColors.primaryBlue;
  static const _amber = Color(0xFFF2A93B);
  static const _coral = Color(0xFFE56A5D);
  static const _predictionChartLeftPadding = 48.0;
  static const _predictionChartRightPadding = 18.0;
  static const _trendChartLeftPadding = 48.0;
  static const _trendChartRightPadding = 18.0;

  @override
  Widget build(BuildContext context) {
    final selectedClass = AcademicCatalog.normalizeClassLevel(
      widget.currentSelection['selectedClass']?.toString(),
    );
    if (selectedClass == null) {
      return const AppSurfaceCard(
        child: Text(
          'Select your class from the dashboard sidebar to view class-specific analytics.',
        ),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: widget.firestore
          .userAssessmentsQuery(widget.uid)
          .orderBy('timestamp', descending: true)
          .limit(16)
          .snapshots(),
      builder: (context, assessmentSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: widget.firestore.academicProgressStream(widget.uid),
          builder: (context, progressSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: widget.firestore.dashboardEventsStream(),
              builder: (context, eventsSnapshot) {
                if ((assessmentSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !assessmentSnapshot.hasData) ||
                    (progressSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !progressSnapshot.hasData) ||
                    (eventsSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !eventsSnapshot.hasData)) {
                  return const AppLoadingState(
                    title: 'Loading Dashboard',
                    message:
                        'Preparing current semester insights, performance analytics, and quick actions.',
                  );
                }

                if (assessmentSnapshot.hasError || progressSnapshot.hasError) {
                  return AppSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Dashboard data is unavailable right now.',
                          style: TextStyle(
                            color: AppUiColors.title,

                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Please retry when your network is stable or after more academic records are synced.',
                          style: TextStyle(color: AppUiColors.body),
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
                final eventRecords =
                    (eventsSnapshot.data?.docs ??
                            const <
                              QueryDocumentSnapshot<Map<String, dynamic>>
                            >[])
                        .map((doc) => {...doc.data(), 'id': doc.id})
                        .toList();

                if (progressRecords.isEmpty && assessmentRecords.isEmpty) {
                  return const AppSurfaceCard(
                    child: Text(
                      'Your advanced dashboard will appear once semester progress or assessments are available.',
                    ),
                  );
                }

                final dashboard = DashboardAnalyticsService.build(
                  assessmentRecords: assessmentRecords,
                  academicProgressRecords: progressRecords,
                  eventRecords: eventRecords,
                  currentSelection: widget.currentSelection,
                );

                final effectiveChartIndex = dashboard.performancePoints.isEmpty
                    ? null
                    : ((_selectedChartIndex != null &&
                              _selectedChartIndex! <
                                  dashboard.performancePoints.length)
                          ? _selectedChartIndex
                          : dashboard.performancePoints.length - 1);
                final selectedPoint = effectiveChartIndex == null
                    ? null
                    : dashboard.performancePoints[effectiveChartIndex];
                final effectiveSemesterId =
                    _selectedSemesterId ??
                    dashboard.currentSemesterId ??
                    (dashboard.semesterSubjects.isNotEmpty
                        ? dashboard.semesterSubjects.last.semesterId
                        : null);
                final selectedSemesterSubjects = dashboard.semesterSubjects
                    .firstWhere(
                      (item) => item.semesterId == effectiveSemesterId,
                      orElse: () => dashboard.semesterSubjects.isNotEmpty
                          ? dashboard.semesterSubjects.last
                          : const DashboardSemesterSubjects(
                              semesterId: '',
                              label: '',
                              subjects: <DashboardSubjectStat>[],
                            ),
                    );

                return _buildDashboardBody(
                  dashboard: dashboard,
                  selectedPoint: selectedPoint,
                  effectiveChartIndex: effectiveChartIndex,
                  selectedSemesterSubjects: selectedSemesterSubjects,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildDashboardBody({
    required DashboardSnapshot dashboard,
    required DashboardPerformancePoint? selectedPoint,
    required int? effectiveChartIndex,
    required DashboardSemesterSubjects selectedSemesterSubjects,
  }) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, animationValue, child) {
        return Transform.translate(
          offset: Offset(0, 18 * (1 - animationValue)),
          child: Opacity(opacity: animationValue, child: child),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _overviewBanner(dashboard),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 640) {
                return Column(
                  children: [
                    _assessmentOverviewCard(dashboard),
                    const SizedBox(height: 14),
                    _ktRiskCard(dashboard),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _assessmentOverviewCard(dashboard)),
                  const SizedBox(width: 14),
                  Expanded(child: _ktRiskCard(dashboard)),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          _sectionCard(
            title: 'Performance Overview',
            subtitle:
                'Review the latest recorded score, semester-wise predictions, and final-marks trends without chart clutter.',
            child: _performanceOverviewCard(
              dashboard: dashboard,
              selectedPoint: selectedPoint,
              effectiveChartIndex: effectiveChartIndex,
            ),
          ),
          const SizedBox(height: 18),
          _sectionCard(
            title: 'Subject-wise Breakdown',
            subtitle:
                'Track strong and weak subjects for the selected semester.',
            action: PopupMenuButton<String>(
              onSelected: (value) =>
                  setState(() => _selectedSemesterId = value),
              color: AppUiColors.surface,
              surfaceTintColor: Colors.transparent,
              itemBuilder: (context) => dashboard.semesterSubjects
                  .map(
                    (entry) => PopupMenuItem(
                      value: entry.semesterId,
                      child: Text(entry.label),
                    ),
                  )
                  .toList(),
              child: _pillButton(
                label: selectedSemesterSubjects.label.isEmpty
                    ? dashboard.currentSemesterLabel
                    : selectedSemesterSubjects.label,
              ),
            ),
            child: _subjectBreakdownCard(selectedSemesterSubjects.subjects),
          ),
          const SizedBox(height: 18),
          _sectionCard(
            title: 'Suggestions & Insights',
            subtitle:
                'Actionable next steps based on recent weak areas and trends.',
            child: _suggestionsCard(dashboard.suggestions),
          ),
          const SizedBox(height: 18),
          _sectionCard(
            title: 'Quick Access',
            subtitle:
                'Open key academic actions, alerts, and personalized support quickly.',
            child: _quickAccessGrid(
              dashboard.quickCards,
              dashboard: dashboard,
              selectedSemesterSubjects: selectedSemesterSubjects,
            ),
          ),
        ],
      ),
    );
  }

  Widget _overviewBanner(DashboardSnapshot dashboard) {
    return AppSurfaceCard(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [Color(0xFFF4F8FF), Color(0xFFEEF5FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xFFD9E6FF)),
        ),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current Semester Overview',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppUiColors.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  dashboard.currentSemesterLabel,
                  style: const TextStyle(
                    color: AppUiColors.primaryBlue,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            _tagPill('Score ${dashboard.assessmentScore.toStringAsFixed(0)}%'),
            _tagPill('KT Risk ${dashboard.ktRiskLabel}'),
            if (dashboard.lastAssessmentDate != null)
              _tagPill('Updated ${_formatDate(dashboard.lastAssessmentDate!)}'),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required Widget child,
    String? subtitle,
    Widget? action,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(title: title, action: action),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(color: AppUiColors.body, height: 1.35),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _assessmentOverviewCard(DashboardSnapshot dashboard) {
    final delta = dashboard.assessmentScore - dashboard.previousAssessmentScore;
    return _glassPanel(
      gradient: const LinearGradient(
        colors: [Color(0xFFF4F8FF), Color(0xFFEAF1FF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_outlined, color: _blue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Assessment Score',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: _strongText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                delta >= 0
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                color: delta >= 0 ? _mint : _coral,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${dashboard.assessmentScore.toStringAsFixed(0)}%',
                      style: const TextStyle(
                        color: _blue,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Previous: ${dashboard.previousAssessmentScore.toStringAsFixed(0)}%',
                      style: TextStyle(
                        color: delta >= 0
                            ? _mutedText
                            : const Color(0xFFD7A4A4),
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 100,
                height: 100,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 100,
                      height: 100,
                      child: CircularProgressIndicator(
                        value: (dashboard.assessmentScore / 100).clamp(
                          0.0,
                          1.0,
                        ),
                        strokeWidth: 9,
                        backgroundColor: const Color(0xFFDCE7FF),
                        valueColor: const AlwaysStoppedAnimation(_blue),
                      ),
                    ),
                    Text(
                      '${dashboard.assessmentScore.toStringAsFixed(0)}/100',
                      style: const TextStyle(
                        color: _strongText,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ktRiskCard(DashboardSnapshot dashboard) {
    return _glassPanel(
      gradient: LinearGradient(
        colors: [
          _riskColor(dashboard.ktRiskLabel).withValues(alpha: 0.10),
          const Color(0xFFF7FAFF),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: _riskColor(dashboard.ktRiskLabel),
              ),
              const SizedBox(width: 10),
              Text(
                'KT Risk',
                style: TextStyle(
                  color: _strongText,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  dashboard.ktRiskLabel,
                  style: TextStyle(
                    color: _riskColor(dashboard.ktRiskLabel),
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (dashboard.lastAssessmentDate != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Last assessment',
                      style: TextStyle(color: _mutedText),
                    ),
                    Text(
                      _formatDate(dashboard.lastAssessmentDate!),
                      style: const TextStyle(color: _strongText),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: AppUiColors.border),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 420) {
                return Column(
                  children: [
                    _metricStat(
                      'Active KT',
                      dashboard.activeKtCount.toString(),
                    ),
                    const SizedBox(height: 12),
                    _metricStat(
                      'At-Risk',
                      dashboard.atRiskSubjectCount.toString(),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: _metricStat(
                      'Active KT',
                      dashboard.activeKtCount.toString(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _metricStat(
                      'At-Risk',
                      dashboard.atRiskSubjectCount.toString(),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _performanceOverviewCard({
    required DashboardSnapshot dashboard,
    required DashboardPerformancePoint? selectedPoint,
    required int? effectiveChartIndex,
  }) {
    final points = dashboard.performancePoints;
    final finalTrendPoints = points
        .where((point) => point.hasFinalMarksPrediction)
        .toList();
    final predictionChartHeight = _responsiveChartHeight(
      context,
      compact: 226,
      regular: 272,
    );
    final finalTrendChartHeight = _responsiveChartHeight(
      context,
      compact: 214,
      regular: 254,
    );

    return Column(
      children: [
        _glassPanel(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          gradient: const LinearGradient(
            colors: [Color(0xFFF7FAFF), Color(0xFFF4FAF6), Color(0xFFFFF8F0)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          child: _responsiveMetricWrap(
            context,
            children: [
              _predictionMetricCard(
                label: 'Recorded Score',
                value: selectedPoint == null
                    ? 'Pending'
                    : '${selectedPoint.semesterScore.toStringAsFixed(0)}%',
                accent: _blue,
                caption: selectedPoint?.label ?? 'Current semester',
              ),
              _predictionMetricCard(
                label: 'Class Test',
                value: selectedPoint == null
                    ? 'Pending'
                    : _predictionValueLabel(
                        selectedPoint.classTestPredictionScore,
                        hasData: selectedPoint.hasClassTestPrediction,
                      ),
                accent: _mint,
                caption: 'Semester-wise prediction',
              ),
              _predictionMetricCard(
                label: 'Final Marks',
                value: selectedPoint == null
                    ? 'Pending'
                    : _predictionValueLabel(
                        selectedPoint.finalMarksPredictionScore,
                        hasData: selectedPoint.hasFinalMarksPrediction,
                      ),
                accent: _amber,
                caption: 'Semester-wise prediction',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _glassPanel(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          gradient: const LinearGradient(
            colors: [Color(0xFFF6F9FF), Color(0xFFF3F9FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Semester-wise Prediction Chart',
                style: TextStyle(
                  color: _strongText,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Compare class test and final marks predictions semester by semester.',
                style: TextStyle(color: _mutedText),
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 14,
                runSpacing: 8,
                children: [
                  _LegendDot(label: 'Class Test Prediction', color: _mint),
                  _LegendDot(label: 'Final Marks Prediction', color: _amber),
                ],
              ),
              const SizedBox(height: 12),
              _chartAxisGuide(
                yAxisLabel: 'Score (%)',
                xAxisLabel: 'Semesters',
                hint: 'Tap a semester to inspect both predictions.',
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  return _chartFrame(
                    context,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        final index = _resolveChartIndex(
                          localX: details.localPosition.dx,
                          chartWidth: constraints.maxWidth,
                          count: points.length,
                          leftPadding: _predictionChartLeftPadding,
                          rightPadding: _predictionChartRightPadding,
                        );
                        if (index == null) {
                          return;
                        }
                        setState(() {
                          _selectedChartIndex = index;
                          _selectedSemesterId = points[index].semesterId;
                        });
                      },
                      child: SizedBox(
                        height: predictionChartHeight,
                        child: points.isEmpty
                            ? const Center(
                                child: Text(
                                  'Semester predictions will appear after progress records are available.',
                                  style: TextStyle(color: AppUiColors.body),
                                ),
                              )
                            : TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: const Duration(milliseconds: 450),
                                curve: Curves.easeOutCubic,
                                builder: (context, animationValue, _) {
                                  return CustomPaint(
                                    painter: _PredictionComparisonChartPainter(
                                      points: points,
                                      selectedIndex: effectiveChartIndex,
                                      animationValue: animationValue,
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  );
                },
              ),
              if (selectedPoint != null) ...[
                const SizedBox(height: 14),
                _predictionDetailCard(selectedPoint),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _glassPanel(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          gradient: const LinearGradient(
            colors: [Color(0xFFFFFBF5), Color(0xFFFFF7EC)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Final Marks Prediction Trend',
                style: TextStyle(
                  color: _strongText,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Track how final marks predictions move across completed semesters.',
                style: TextStyle(color: _mutedText),
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 14,
                runSpacing: 8,
                children: [
                  _LegendDot(label: 'Final Marks Trend', color: _amber),
                ],
              ),
              const SizedBox(height: 14),
              _chartAxisGuide(
                yAxisLabel: 'Score (%)',
                xAxisLabel: 'Semesters',
                hint: 'Tap a point to inspect the final marks forecast.',
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  return _chartFrame(
                    context,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        if (finalTrendPoints.isEmpty) return;
                        final index = _resolveChartIndex(
                          localX: details.localPosition.dx,
                          chartWidth: constraints.maxWidth,
                          count: finalTrendPoints.length,
                          leftPadding: _trendChartLeftPadding,
                          rightPadding: _trendChartRightPadding,
                        );
                        if (index == null) {
                          return;
                        }
                        final selectedTrendPoint = finalTrendPoints[index];
                        final sourceIndex = points.indexWhere(
                          (point) =>
                              point.semesterId == selectedTrendPoint.semesterId,
                        );
                        setState(() {
                          _selectedChartIndex = sourceIndex >= 0
                              ? sourceIndex
                              : 0;
                          _selectedSemesterId = selectedTrendPoint.semesterId;
                        });
                      },
                      child: SizedBox(
                        height: finalTrendChartHeight,
                        child: finalTrendPoints.isEmpty
                            ? const Center(
                                child: Text(
                                  'Final marks trend will appear after final semester predictions are saved.',
                                  style: TextStyle(color: AppUiColors.body),
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: const Duration(milliseconds: 500),
                                curve: Curves.easeOutCubic,
                                builder: (context, animationValue, _) {
                                  return CustomPaint(
                                    painter: _FinalPredictionTrendPainter(
                                      points: finalTrendPoints,
                                      selectedSemesterId:
                                          selectedPoint?.semesterId,
                                      animationValue: animationValue,
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  );
                },
              ),
              if (selectedPoint != null) ...[
                const SizedBox(height: 14),
                _finalTrendDetailCard(selectedPoint),
              ],
            ],
          ),
        ),
      ],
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
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _detailPill('Y-axis: $yAxisLabel'),
        _detailPill('X-axis: $xAxisLabel'),
        _detailPill(hint),
      ],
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
    final segmentWidth = usableWidth / count;
    return (clampedX / segmentWidth).floor().clamp(0, count - 1);
  }

  Widget _predictionMetricCard({
    required String label,
    required String value,
    required Color accent,
    required String caption,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              color: _mutedText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: _strongText,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            style: const TextStyle(color: _mutedText, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _predictionDetailCard(DashboardPerformancePoint point) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            point.label,
            style: const TextStyle(
              color: _strongText,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          _detailPill('Recorded ${point.semesterScore.toStringAsFixed(0)}%'),
          _detailPill(
            'Class Test ${_predictionValueLabel(point.classTestPredictionScore, hasData: point.hasClassTestPrediction)}',
          ),
          _detailPill(
            'Final Marks ${_predictionValueLabel(point.finalMarksPredictionScore, hasData: point.hasFinalMarksPrediction)}',
          ),
        ],
      ),
    );
  }

  Widget _finalTrendDetailCard(DashboardPerformancePoint point) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Trend focus: ${point.label}',
            style: const TextStyle(
              color: _strongText,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          _detailPill(
            point.hasFinalMarksPrediction
                ? 'Final Marks ${point.finalMarksPredictionScore.toStringAsFixed(0)}%'
                : 'Final Marks Pending',
          ),
          _detailPill('Recorded ${point.semesterScore.toStringAsFixed(0)}%'),
        ],
      ),
    );
  }

  Widget _detailPill(String label) {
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
          color: _mutedText,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _predictionValueLabel(double value, {required bool hasData}) {
    if (!hasData) {
      return 'Pending';
    }
    return '${value.toStringAsFixed(0)}%';
  }

  Widget _subjectBreakdownCard(List<DashboardSubjectStat> subjects) {
    return _glassPanel(
      child: subjects.isEmpty
          ? const Text(
              'No subject-level marks are available for this semester yet.',
              style: TextStyle(color: _mutedText),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 520;
                return Column(
                  children: subjects
                      .map(
                        (subject) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: compact
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      subject.name,
                                      style: TextStyle(
                                        color: subject.isStrong
                                            ? _blue
                                            : (subject.isWeak
                                                  ? _coral
                                                  : _strongText),
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: (subject.score / 100).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        minHeight: 10,
                                        backgroundColor: const Color(
                                          0xFFE6ECF5,
                                        ),
                                        valueColor: AlwaysStoppedAnimation(
                                          subject.isWeak ? _amber : _blue,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      subject.riskLabel,
                                      style: const TextStyle(
                                        color: _mutedText,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Text(
                                          '${subject.score.toStringAsFixed(0)}%',
                                          style: const TextStyle(
                                            color: _strongText,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        _ratingStars(subject.score),
                                      ],
                                    ),
                                  ],
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            subject.name,
                                            style: TextStyle(
                                              color: subject.isStrong
                                                  ? _blue
                                                  : (subject.isWeak
                                                        ? _coral
                                                        : _strongText),
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            child: LinearProgressIndicator(
                                              value: (subject.score / 100)
                                                  .clamp(0.0, 1.0),
                                              minHeight: 10,
                                              backgroundColor: const Color(
                                                0xFFE6ECF5,
                                              ),
                                              valueColor:
                                                  AlwaysStoppedAnimation(
                                                    subject.isWeak
                                                        ? _amber
                                                        : _blue,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            subject.riskLabel,
                                            style: const TextStyle(
                                              color: _mutedText,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    SizedBox(
                                      width: 54,
                                      child: Text(
                                        '${subject.score.toStringAsFixed(0)}%',
                                        style: const TextStyle(
                                          color: _strongText,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _ratingStars(subject.score),
                                  ],
                                ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
    );
  }

  Widget _suggestionsCard(List<DashboardSuggestion> suggestions) {
    return Column(
      children: suggestions.isEmpty
          ? const [
              Text(
                'Suggestions will appear after the system detects performance trends and weak areas.',
                style: TextStyle(color: _mutedText),
              ),
            ]
          : suggestions
                .map(
                  (suggestion) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: suggestion.routeName == null
                          ? null
                          : () => Navigator.of(
                              context,
                            ).pushNamed(suggestion.routeName!),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7FAFF),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppUiColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE9F7EE),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.check_circle_rounded,
                                color: _mint,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    suggestion.title,
                                    style: const TextStyle(
                                      color: _strongText,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    suggestion.detail,
                                    style: const TextStyle(color: _mutedText),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            _tagPill(suggestion.tag),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
    );
  }

  Widget _quickAccessGrid(
    List<DashboardQuickCard> cards, {
    required DashboardSnapshot dashboard,
    required DashboardSemesterSubjects selectedSemesterSubjects,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 760 ? 1 : 2;
        final spacing = 14.0;
        final cardWidth = columns == 1
            ? constraints.maxWidth
            : (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map(
                (card) => SizedBox(
                  width: cardWidth,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => _handleQuickAccessTap(
                      card,
                      dashboard: dashboard,
                      selectedSemesterSubjects: selectedSemesterSubjects,
                    ),
                    child: _glassPanel(
                      padding: const EdgeInsets.all(16),
                      gradient: LinearGradient(
                        colors: _cardToneFor(card.type),
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  card.title,
                                  style: const TextStyle(
                                    color: _strongText,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  _iconForCard(card.type),
                                  color: _iconColorFor(card.type),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            card.subtitle,
                            style: const TextStyle(
                              color: _strongText,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            card.caption,
                            style: const TextStyle(
                              color: _mutedText,
                              height: 1.35,
                            ),
                          ),
                          if (card.date != null) ...[
                            const SizedBox(height: 10),
                            _tagPill(_formatDate(card.date!)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Future<void> _handleQuickAccessTap(
    DashboardQuickCard card, {
    required DashboardSnapshot dashboard,
    required DashboardSemesterSubjects selectedSemesterSubjects,
  }) async {
    if (card.type.toLowerCase() == 'tutor') {
      await _showTutorPlan(
        dashboard: dashboard,
        selectedSemesterSubjects: selectedSemesterSubjects,
      );
      return;
    }
    if (card.routeName != null) {
      await Navigator.of(context).pushNamed(card.routeName!);
    }
  }

  Future<void> _showTutorPlan({
    required DashboardSnapshot dashboard,
    required DashboardSemesterSubjects selectedSemesterSubjects,
  }) {
    final activeClass =
        widget.currentSelection['selectedClass']?.toString() ?? 'Current class';
    final weakSubjects = selectedSemesterSubjects.subjects
        .where((subject) => subject.isWeak)
        .map((subject) => subject.name)
        .take(3)
        .toList();
    final focusSubjects = weakSubjects.isNotEmpty
        ? weakSubjects
        : dashboard.subjectBreakdown
              .where((subject) => subject.isWeak)
              .map((subject) => subject.name)
              .take(3)
              .toList();
    final planSteps = <String>[
      'Step 1: Review ${dashboard.currentSemesterLabel} topics for $activeClass and identify the toughest units ${focusSubjects.isEmpty ? 'from your latest results' : 'in ${focusSubjects.join(', ')}'}.',
      'Step 2: Schedule three focused study blocks this week for weak subjects and one short KT recovery revision slot after each session.',
      'Step 3: Take a targeted assessment after revision to measure recovery and compare your next score with the recommended dashboard target.',
      'Step 4: Solve one previous-question-paper set for the current semester and track where errors repeat.',
      'Step 5: If KT risk stays medium or high, escalate to mentor/tutor support and repeat weak-topic drills before the next milestone.',
    ];

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: AppUiColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tutor Improvement Plan',
                        style: TextStyle(
                          color: AppUiColors.title,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Text(
                  '${dashboard.currentSemesterLabel} | $activeClass | KT Risk ${dashboard.ktRiskLabel}',
                  style: const TextStyle(color: AppUiColors.body),
                ),
                const SizedBox(height: 14),
                ...planSteps.map(
                  (step) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(top: 6),
                          decoration: const BoxDecoration(
                            color: AppUiColors.primaryBlue,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            step,
                            style: const TextStyle(
                              color: AppUiColors.title,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(
                          this.context,
                        ).pushNamed('/study-resources');
                      },
                      child: const Text('Open Study Resources'),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(this.context).pushNamed('/history');
                      },
                      child: const Text('Open History'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sectionHeader({required String title, Widget? action}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: _strongText,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        ?action,
      ],
    );
  }

  Widget _pillButton({required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F8FE),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _strongText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: _strongText,
            size: 18,
          ),
        ],
      ),
    );
  }

  Widget _metricStat(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: _strongText,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: _mutedText)),
        ],
      ),
    );
  }

  Widget _responsiveMetricWrap(
    BuildContext context, {
    required List<Widget> children,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final columns = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 520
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

  Widget _tagPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8FF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFD9E6FF)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: _strongText,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _ratingStars(double score) {
    final rating = ((score / 20).clamp(0.0, 5.0)).round();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        return Icon(
          index < rating ? Icons.star_rounded : Icons.star_border_rounded,
          color: index < rating
              ? const Color(0xFFF9C74F)
              : const Color(0xFFC8D2E0),
          size: 20,
        );
      }),
    );
  }

  Widget _glassPanel({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
    Gradient? gradient,
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient:
            gradient ??
            const LinearGradient(
              colors: [_panelColor, Colors.white],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
        border: Border.all(color: _panelBorder),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF202A44).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Color _riskColor(String label) {
    switch (label.toLowerCase()) {
      case 'high':
        return _coral;
      case 'medium':
        return _amber;
      case 'low':
        return _mint;
      default:
        return _strongText;
    }
  }

  List<Color> _cardToneFor(String type) {
    switch (type.toLowerCase()) {
      case 'updates':
        return const [Color(0xFFF7FAFF), Color(0xFFF0F5FF)];
      case 'results':
        return const [Color(0xFFF4F8FF), Color(0xFFEAF2FF)];
      case 'tutor':
        return const [Color(0xFFF2FBF6), Color(0xFFEAF8F1)];
      case 'placement':
      case 'career':
        return const [Color(0xFFFFF7EF), Color(0xFFFFF0DD)];
      default:
        return const [Color(0xFFF7FAFF), Color(0xFFF0F5FF)];
    }
  }

  IconData _iconForCard(String type) {
    switch (type.toLowerCase()) {
      case 'updates':
        return Icons.notifications_active_outlined;
      case 'results':
        return Icons.description_outlined;
      case 'tutor':
        return Icons.person_search_rounded;
      case 'placement':
      case 'career':
        return Icons.work_outline_rounded;
      default:
        return Icons.calendar_month_rounded;
    }
  }

  Color _iconColorFor(String type) {
    switch (type.toLowerCase()) {
      case 'updates':
        return _blue;
      case 'results':
        return _blue;
      case 'tutor':
        return _mint;
      case 'placement':
      case 'career':
        return _amber;
      default:
        return _coral;
    }
  }

  String _formatDate(DateTime date) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

class _LegendDot extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendDot({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            color: AppUiColors.title,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _PredictionComparisonChartPainter extends CustomPainter {
  final List<DashboardPerformancePoint> points;
  final int? selectedIndex;
  final double animationValue;

  const _PredictionComparisonChartPainter({
    required this.points,
    required this.selectedIndex,
    required this.animationValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPadding = 48.0;
    const topPadding = 26.0;
    const rightPadding = 18.0;
    const bottomPadding = 54.0;
    final chartWidth = size.width - leftPadding - rightPadding;
    final chartHeight = size.height - topPadding - bottomPadding;
    final baselineY = topPadding + chartHeight;
    final count = points.length;
    const classTestColor = Color(0xFF2F9D62);
    const finalMarksColor = Color(0xFFF2A93B);
    const pendingColor = Color(0xFFD7E1EE);
    final labelStep = count <= 4 || chartWidth / count >= 52 ? 1 : 2;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    final gridPaint = Paint()
      ..color = AppUiColors.border
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = const Color(0xFFD4DEED)
      ..strokeWidth = 1.2;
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
    for (var i = 0; i <= 4; i++) {
      final value = 100 - (i * 25);
      final y = topPadding + (chartHeight / 4) * i;
      canvas.drawLine(
        Offset(leftPadding, y),
        Offset(size.width - rightPadding, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: '$value',
        style: const TextStyle(color: AppUiColors.body, fontSize: 11),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(2, y - 8));
    }
    canvas.drawLine(
      Offset(leftPadding, topPadding),
      Offset(leftPadding, baselineY),
      axisPaint,
    );
    canvas.drawLine(
      Offset(leftPadding, baselineY),
      Offset(size.width - rightPadding, baselineY),
      axisPaint,
    );

    if (count == 0) {
      return;
    }

    final xStep = chartWidth / count;

    for (var i = 0; i < count; i++) {
      final point = points[i];
      final centerX = leftPadding + (xStep * i) + (xStep / 2);
      final groupWidth = math.min(60.0, xStep * 0.72);
      final gap = math.min(10.0, groupWidth * 0.18);
      final barWidth = math.max(10.0, (groupWidth - gap) / 2);
      final startX = centerX - (groupWidth / 2);
      final isSelected = selectedIndex == i;
      final bars = <({double value, bool hasData, Color color, double offset})>[
        (
          value: point.classTestPredictionScore,
          hasData: point.hasClassTestPrediction,
          color: classTestColor,
          offset: 0,
        ),
        (
          value: point.finalMarksPredictionScore,
          hasData: point.hasFinalMarksPrediction,
          color: finalMarksColor,
          offset: barWidth + gap,
        ),
      ];

      if (isSelected) {
        final selectionPaint = Paint()
          ..color = AppUiColors.primaryBlue.withValues(alpha: 0.08)
          ..style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - (xStep * 0.42),
              topPadding / 2,
              xStep * 0.84,
              chartHeight + 16,
            ),
            const Radius.circular(16),
          ),
          selectionPaint,
        );
      }

      for (final bar in bars) {
        final value = bar.value.clamp(0.0, 100.0);
        final barHeight = chartHeight * (value / 100) * animationValue;
        final barX = startX + bar.offset;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            barX,
            baselineY - barHeight,
            barWidth,
            bar.hasData ? barHeight : 10,
          ),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..color = bar.hasData ? bar.color : pendingColor
            ..style = PaintingStyle.fill,
        );
        if (isSelected) {
          textPainter.text = TextSpan(
            text: bar.hasData ? '${value.toStringAsFixed(0)}%' : 'Pending',
            style: TextStyle(
              color: bar.hasData ? bar.color : AppUiColors.body,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          );
          textPainter.layout(maxWidth: 56);
          textPainter.paint(
            canvas,
            Offset(
              barX + (barWidth / 2) - (textPainter.width / 2),
              baselineY - (bar.hasData ? barHeight : 10) - 20,
            ),
          );
        }
      }

      canvas.drawLine(
        Offset(centerX, baselineY),
        Offset(centerX, baselineY + 5),
        axisPaint,
      );

      if (i % labelStep == 0 || isSelected) {
        textPainter.text = TextSpan(
          text: point.label,
          style: const TextStyle(
            color: AppUiColors.body,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(centerX - (textPainter.width / 2), baselineY + 10),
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
  bool shouldRepaint(covariant _PredictionComparisonChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.animationValue != animationValue;
  }
}

class _FinalPredictionTrendPainter extends CustomPainter {
  final List<DashboardPerformancePoint> points;
  final String? selectedSemesterId;
  final double animationValue;

  const _FinalPredictionTrendPainter({
    required this.points,
    required this.selectedSemesterId,
    required this.animationValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPadding = 48.0;
    const topPadding = 24.0;
    const rightPadding = 18.0;
    const bottomPadding = 54.0;
    final chartWidth = size.width - leftPadding - rightPadding;
    final chartHeight = size.height - topPadding - bottomPadding;
    final baselineY = topPadding + chartHeight;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    final gridPaint = Paint()
      ..color = AppUiColors.border
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = const Color(0xFFD4DEED)
      ..strokeWidth = 1.2;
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

    for (var i = 0; i <= 4; i++) {
      final value = 100 - (i * 25);
      final y = topPadding + (chartHeight / 4) * i;
      canvas.drawLine(
        Offset(leftPadding, y),
        Offset(size.width - rightPadding, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: '$value',
        style: const TextStyle(color: AppUiColors.body, fontSize: 11),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(2, y - 8));
    }

    canvas.drawLine(
      Offset(leftPadding, topPadding),
      Offset(leftPadding, baselineY),
      axisPaint,
    );
    canvas.drawLine(
      Offset(leftPadding, baselineY),
      Offset(size.width - rightPadding, baselineY),
      axisPaint,
    );

    if (points.isEmpty) {
      return;
    }

    final denominator = points.length == 1 ? 1 : points.length - 1;
    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = leftPadding + (i / denominator) * chartWidth;
      final animatedHeight =
          chartHeight *
          (points[i].finalMarksPredictionScore.clamp(0.0, 100.0) / 100) *
          animationValue;
      offsets.add(Offset(x, baselineY - animatedHeight));
    }

    if (offsets.length > 1) {
      final smoothLinePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (var i = 0; i < offsets.length - 1; i++) {
        final current = offsets[i];
        final next = offsets[i + 1];
        final controlX = (current.dx + next.dx) / 2;
        smoothLinePath.quadraticBezierTo(
          controlX,
          current.dy,
          next.dx,
          next.dy,
        );
      }

      final areaPath = Path.from(smoothLinePath)
        ..lineTo(offsets.last.dx, baselineY)
        ..lineTo(offsets.first.dx, baselineY)
        ..close();
      canvas.drawPath(
        areaPath,
        Paint()..color = const Color(0xFFF2A93B).withValues(alpha: 0.14),
      );
      canvas.drawPath(
        smoothLinePath,
        Paint()
          ..color = const Color(0xFFF2A93B)
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final labelStep = points.length <= 4 || chartWidth / points.length >= 52
        ? 1
        : 2;
    for (var i = 0; i < offsets.length; i++) {
      final point = points[i];
      final isSelected = point.semesterId == selectedSemesterId;
      canvas.drawLine(
        Offset(offsets[i].dx, baselineY),
        Offset(offsets[i].dx, baselineY + 5),
        axisPaint,
      );
      if (isSelected) {
        canvas.drawCircle(
          offsets[i],
          12,
          Paint()..color = const Color(0xFFF2A93B).withValues(alpha: 0.16),
        );
      }
      canvas.drawCircle(
        offsets[i],
        isSelected ? 6 : 4.5,
        Paint()
          ..color = isSelected
              ? const Color(0xFF9A5B00)
              : const Color(0xFFF2A93B),
      );
      canvas.drawCircle(offsets[i], 2.2, Paint()..color = Colors.white);

      if (isSelected) {
        textPainter.text = TextSpan(
          text: '${point.finalMarksPredictionScore.toStringAsFixed(0)}%',
          style: const TextStyle(
            color: AppUiColors.title,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        );
        textPainter.layout(maxWidth: 56);
        textPainter.paint(
          canvas,
          Offset(offsets[i].dx - (textPainter.width / 2), offsets[i].dy - 24),
        );
      }

      if (i % labelStep == 0 || isSelected) {
        textPainter.text = TextSpan(
          text: point.label,
          style: const TextStyle(
            color: AppUiColors.body,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(offsets[i].dx - (textPainter.width / 2), baselineY + 10),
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
  bool shouldRepaint(covariant _FinalPredictionTrendPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedSemesterId != selectedSemesterId ||
        oldDelegate.animationValue != animationValue;
  }
}
