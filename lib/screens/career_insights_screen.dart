import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/career_insights_service.dart';
import '../services/firestore_service.dart';
import '../theme/app_ui.dart';

class CareerInsightsScreen extends StatefulWidget {
  const CareerInsightsScreen({super.key});

  @override
  State<CareerInsightsScreen> createState() => _CareerInsightsScreenState();
}

class _CareerInsightsScreenState extends State<CareerInsightsScreen> {
  final _auth = AuthService();
  final _firestore = FirestoreService();
  String? _selectedCareerId;

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const AppScreenShell(
        title: 'Activities from Performance',
        child: Center(child: Text('Please sign in to view career insights.')),
      );
    }

    return AppScreenShell(
      title: 'Activities from Performance',
      subtitle: 'Career direction built from your real academic performance',
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.userDoc(uid).snapshots(),
        builder: (context, userSnapshot) {
          if (userSnapshot.connectionState == ConnectionState.waiting &&
              !userSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final currentSelection = _firestore.resolveCurrentSelectionFromUserData(
            userSnapshot.data?.data(),
          );
          final selectedClass = currentSelection['selectedClass']?.toString();
          final selectedSemester = currentSelection['selectedSemester'] as int?;

          if (selectedClass == null) {
            return ListView(
              children: const [
                AppSurfaceCard(
                  child: Text(
                    'Select your active class from the dashboard first to unlock performance-based career insights.',
                  ),
                ),
              ],
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore
                .userAssessmentsQuery(uid)
                .orderBy('timestamp', descending: true)
                .limit(24)
                .snapshots(),
            builder: (context, assessmentSnapshot) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _firestore.academicProgressStream(uid),
                builder: (context, progressSnapshot) {
                  if ((assessmentSnapshot.connectionState ==
                              ConnectionState.waiting &&
                          !assessmentSnapshot.hasData) ||
                      (progressSnapshot.connectionState ==
                              ConnectionState.waiting &&
                          !progressSnapshot.hasData)) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final assessmentRecords =
                      (assessmentSnapshot.data?.docs ??
                              const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          .map((doc) => {...doc.data(), 'id': doc.id})
                          .toList();
                  final progressRecords =
                      (progressSnapshot.data?.docs ??
                              const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          .map((doc) => {...doc.data(), 'id': doc.id})
                          .toList();
                  final insightSnapshot = CareerInsightsService.buildSnapshot(
                    assessmentRecords: assessmentRecords,
                    academicProgressRecords: progressRecords,
                    currentClassLevel: selectedClass,
                  );
                  final effectiveCareerId =
                      _selectedCareerId ??
                      (insightSnapshot.recommendations.isEmpty
                          ? null
                          : insightSnapshot.recommendations.first.id);
                  final selectedCareer = CareerInsightsService.recommendationById(
                    insightSnapshot,
                    effectiveCareerId,
                  );

                  return ListView(
                    children: [
                      _buildHeroCard(
                        selectedClass: selectedClass,
                        selectedSemester: selectedSemester,
                        selectedCareer: selectedCareer,
                      ),
                      const SizedBox(height: 12),
                      _buildGrowthCard(insightSnapshot),
                      const SizedBox(height: 12),
                      _buildRecommendationsCard(
                        snapshot: insightSnapshot,
                        effectiveCareerId: effectiveCareerId,
                      ),
                      const SizedBox(height: 12),
                      if (selectedCareer != null)
                        _buildSelectedCareerCard(
                          recommendation: selectedCareer,
                        ),
                      if (selectedCareer != null) const SizedBox(height: 12),
                      _buildSkillsCard(insightSnapshot),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildHeroCard({
    required String selectedClass,
    required int? selectedSemester,
    required CareerRecommendation? selectedCareer,
  }) {
    return AppSurfaceCard(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFFF3F8FF), Color(0xFFEAF5F1)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xFFD8E6F7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Career direction for $selectedClass${selectedSemester == null ? '' : ' | Sem $selectedSemester'}',
              style: const TextStyle(
                color: AppUiColors.title,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              selectedCareer == null
                  ? 'We use your semester progress, strengths, and assessment signals to suggest suitable career paths.'
                  : 'Current top fit: ${selectedCareer.name}. Review the mapped strengths, improvement areas, and next actions below.',
              style: const TextStyle(color: AppUiColors.body, height: 1.35),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _metricPill(
                  icon: Icons.trending_up_rounded,
                  label: selectedCareer == null
                      ? 'Performance-based'
                      : '${selectedCareer.score.toStringAsFixed(0)}% match',
                ),
                _metricPill(
                  icon: Icons.analytics_outlined,
                  label: 'Real assessment signals',
                ),
                _metricPill(
                  icon: Icons.track_changes_outlined,
                  label: 'Career decision support',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrowthCard(CareerInsightsSnapshot snapshot) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Career Growth Graph',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'This graph reflects how your recorded performance is moving over time, so the recommended careers stay tied to your actual progress.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 220,
            child: snapshot.growthPoints.isEmpty
                ? const Center(
                    child: Text(
                      'Complete more assessments or semester records to unlock the growth chart.',
                    ),
                  )
                : CustomPaint(
                    painter: _CareerGrowthChartPainter(
                      points: snapshot.growthPoints,
                    ),
                    child: const SizedBox.expand(),
                  ),
          ),
          if (snapshot.growthPoints.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: snapshot.growthPoints
                  .map(
                    (point) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7FAFF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppUiColors.border),
                      ),
                      child: Text(
                        '${point.label}: ${point.score.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: AppUiColors.title,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecommendationsCard({
    required CareerInsightsSnapshot snapshot,
    required String? effectiveCareerId,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Suggested Career Fields',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Recommendations are generated from your strongest areas, subject performance, and assessment-driven interest signals.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: snapshot.recommendations.map((recommendation) {
              final selected = recommendation.id == effectiveCareerId;
              return ChoiceChip(
                label: Text(
                  '${recommendation.name} (${recommendation.score.toStringAsFixed(0)}%)',
                ),
                selected: selected,
                onSelected: (_) {
                  setState(() => _selectedCareerId = recommendation.id);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          ...snapshot.recommendations.map(
            (recommendation) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: recommendation.id == effectiveCareerId
                    ? const Color(0xFFF3F8FF)
                    : const Color(0xFFF9FBFE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: recommendation.id == effectiveCareerId
                      ? const Color(0xFFD1E3FF)
                      : AppUiColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          recommendation.name,
                          style: const TextStyle(
                            color: AppUiColors.title,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${recommendation.score.toStringAsFixed(0)}%',
                        style: const TextStyle(
                          color: AppUiColors.primaryBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    recommendation.summary,
                    style: const TextStyle(
                      color: AppUiColors.body,
                      height: 1.35,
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

  Widget _buildSelectedCareerCard({
    required CareerRecommendation recommendation,
  }) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Selected Career Mapping',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Interested career field: ${recommendation.name}',
            style: const TextStyle(
              color: AppUiColors.primaryBlue,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Strong areas related to this career',
            style: TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          recommendation.strongMatches.isEmpty
              ? const Text(
                  'We need more strong-signal evidence before mapping this career deeply.',
                  style: TextStyle(color: AppUiColors.body),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: recommendation.strongMatches
                      .map((item) => _infoChip(item, const Color(0xFFEAF7EF)))
                      .toList(),
                ),
          const SizedBox(height: 14),
          const Text(
            'Improvement areas for this career',
            style: TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          recommendation.improvementAreas.isEmpty
              ? const Text(
                  'No major blockers detected from your current performance.',
                  style: TextStyle(color: AppUiColors.body),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: recommendation.improvementAreas
                      .map((item) => _infoChip(item, const Color(0xFFFFF3E8)))
                      .toList(),
                ),
          const SizedBox(height: 14),
          const Text(
            'Suggested actions',
            style: TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ...recommendation.suggestedActions.map(
            (action) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.arrow_right_alt_rounded,
                      color: AppUiColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      action,
                      style: const TextStyle(
                        color: AppUiColors.body,
                        height: 1.35,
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

  Widget _buildSkillsCard(CareerInsightsSnapshot snapshot) {
    return AppSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Growth in Different Subjects / Skills',
            style: TextStyle(
              color: AppUiColors.title,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'These scores help explain why a career is being suggested and where extra work can improve your fit.',
            style: TextStyle(color: AppUiColors.body),
          ),
          const SizedBox(height: 14),
          if (snapshot.skillInsights.isEmpty)
            const Text(
              'No skill growth data is available yet. Complete more semester predictions to unlock this section.',
            )
          else
            ...snapshot.skillInsights.map((skill) {
              final progress = (skill.score / 100).clamp(0.0, 1.0);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            skill.subject,
                            style: const TextStyle(
                              color: AppUiColors.title,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${skill.score.toStringAsFixed(1)}%',
                          style: const TextStyle(
                            color: AppUiColors.primaryBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 10,
                        backgroundColor: const Color(0xFFE9EFF7),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          skill.isStrong
                              ? const Color(0xFF2F9D62)
                              : skill.needsWork
                              ? const Color(0xFFF2A93B)
                              : AppUiColors.primaryBlue,
                        ),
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

  Widget _metricPill({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppUiColors.primaryBlue),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: AppUiColors.title,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppUiColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppUiColors.title,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

}

class _CareerGrowthChartPainter extends CustomPainter {
  final List<CareerGrowthPoint> points;

  const _CareerGrowthChartPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    const leftPadding = 46.0;
    const topPadding = 20.0;
    const rightPadding = 16.0;
    const bottomPadding = 36.0;
    final chartWidth = size.width - leftPadding - rightPadding;
    final chartHeight = size.height - topPadding - bottomPadding;
    final baselineY = topPadding + chartHeight;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    final gridPaint = Paint()
      ..color = AppUiColors.border
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = const Color(0xFFD1DBEA)
      ..strokeWidth = 1.2;

    for (var i = 0; i <= 4; i++) {
      final score = 100 - (i * 25);
      final y = topPadding + (chartHeight / 4) * i;
      canvas.drawLine(
        Offset(leftPadding, y),
        Offset(size.width - rightPadding, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: '$score',
        style: const TextStyle(color: AppUiColors.body, fontSize: 11),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(6, y - 8));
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

    final denominator = math.max(1, points.length - 1);
    final offsets = <Offset>[];
    for (var index = 0; index < points.length; index++) {
      final x = leftPadding + (index / denominator) * chartWidth;
      final y = baselineY - ((points[index].score / 100) * chartHeight);
      offsets.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var index = 0; index < offsets.length - 1; index++) {
      final current = offsets[index];
      final next = offsets[index + 1];
      final controlX = (current.dx + next.dx) / 2;
      linePath.quadraticBezierTo(controlX, current.dy, next.dx, next.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(offsets.last.dx, baselineY)
      ..lineTo(offsets.first.dx, baselineY)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()..color = const Color(0xFF2D8CFF).withValues(alpha: 0.12),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = const Color(0xFF2D8CFF)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var index = 0; index < offsets.length; index++) {
      final point = offsets[index];
      canvas.drawCircle(
        point,
        8,
        Paint()..color = const Color(0xFF2D8CFF).withValues(alpha: 0.16),
      );
      canvas.drawCircle(point, 4.5, Paint()..color = const Color(0xFF2D8CFF));
      textPainter.text = TextSpan(
        text: points[index].label,
        style: const TextStyle(
          color: AppUiColors.body,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(point.dx - (textPainter.width / 2), baselineY + 10),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CareerGrowthChartPainter oldDelegate) {
    return oldDelegate.points != points;
  }
}
