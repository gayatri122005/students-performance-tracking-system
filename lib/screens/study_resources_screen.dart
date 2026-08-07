import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../services/assessment_recommendation_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../theme/app_ui.dart';
import 'assessment_screen.dart';

class StudyResourcesScreen extends StatefulWidget {
  const StudyResourcesScreen({super.key, this.initialSectionId});

  final String? initialSectionId;

  @override
  State<StudyResourcesScreen> createState() => _StudyResourcesScreenState();
}

class _StudyResourcesScreenState extends State<StudyResourcesScreen> {
  String? _expandedSectionId;

  @override
  void initState() {
    super.initState();
    _expandedSectionId =
        widget.initialSectionId ??
        AssessmentRecommendationService.previousPerformanceSectionId;
  }

  @override
  Widget build(BuildContext context) {
    final uid = AuthService().currentUser?.uid;
    if (uid == null) {
      return const AppScreenShell(
        title: 'Recommended Assessments',
        child: Center(child: Text('Not logged in')),
      );
    }

    final firestore = FirestoreService();

    return AppScreenShell(
      title: 'Recommended Assessments',
      subtitle:
          'Dynamic assessments personalized from previous performance and weak areas',
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: firestore.userDoc(uid).snapshots(),
        builder: (context, userSnapshot) {
          final currentSelection = firestore
              .resolveCurrentSelectionFromUserData(userSnapshot.data?.data());
          final currentClass = currentSelection['selectedClass']?.toString();
          final currentCourse = currentSelection['course']?.toString();
          final currentSubjects =
              (currentSelection['subjects'] as List?)?.cast<String>() ??
              const <String>[];

          if (currentClass == null) {
            return const SingleChildScrollView(
              child: AppSurfaceCard(
                child: Text(
                  'Select your class from the dashboard sidebar to view recommendations for the active class.',
                ),
              ),
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: firestore.userAssessmentsQuery(uid).snapshots(),
            builder: (context, assessmentSnapshot) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: firestore.academicProgressStream(uid),
                builder: (context, progressSnapshot) {
                  if (assessmentSnapshot.connectionState ==
                          ConnectionState.waiting &&
                      !assessmentSnapshot.hasData &&
                      progressSnapshot.connectionState ==
                          ConnectionState.waiting &&
                      !progressSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final assessmentRecords =
                      (assessmentSnapshot.data?.docs ??
                              <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          .map((doc) => doc.data())
                          .toList();
                  final progressRecords =
                      (progressSnapshot.data?.docs ??
                              <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          .map((doc) => doc.data())
                          .toList();
                  final sections =
                      AssessmentRecommendationService.buildRecommendationSections(
                        assessmentRecords: assessmentRecords,
                        academicProgressRecords: progressRecords,
                        currentClassLevel: currentClass,
                      );

                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Current class scope: $currentClass (${AcademicCatalog.classLevelLabel(currentClass)})',
                              ),
                              const SizedBox(height: 8),
                              Text(
                                currentSubjects.isEmpty
                                    ? 'Recommendations are generated from your previous scores, performance trends, weak-area signals, and semester records for this class.'
                                    : 'Recommendations are generated from your previous scores, performance trends, weak-area signals, semester records, and your selected subjects.',
                                style: const TextStyle(
                                  color: AppUiColors.body,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: const [
                                  _InfoPill(label: 'Dynamic question sets'),
                                  _InfoPill(label: 'Avoids recent repeats'),
                                  _InfoPill(
                                    label: 'Filtered by class and course',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...sections.map((section) {
                          final isExpanded = _expandedSectionId == section.id;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AppSurfaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    setState(() {
                                      _expandedSectionId = isExpanded
                                          ? null
                                          : section.id;
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                section.title,
                                                style: const TextStyle(
                                                  color: AppUiColors.title,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                section.description,
                                                style: const TextStyle(
                                                  color: AppUiColors.body,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          isExpanded
                                              ? Icons.expand_less_rounded
                                              : Icons.expand_more_rounded,
                                          color: AppUiColors.primaryBlue,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (isExpanded) ...[
                                  const SizedBox(height: 12),
                                  ...section.recommendations.map(
                                    (recommendation) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF6F8FF),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFFDCE7FF),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    recommendation.title,
                                                    style: const TextStyle(
                                                      color: AppUiColors.title,
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFFEAF1FF,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          16,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    recommendation.priority,
                                                    style: const TextStyle(
                                                      color: AppUiColors
                                                          .primaryBlue,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(recommendation.summary),
                                            const SizedBox(height: 8),
                                            Text(
                                              recommendation.reason,
                                              style: const TextStyle(
                                                color: AppUiColors.body,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          16,
                                                        ),
                                                    border: Border.all(
                                                      color: const Color(
                                                        0xFFD8E4FF,
                                                      ),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'AI confidence ${(recommendation.confidenceScore * 100).toStringAsFixed(0)}%',
                                                  ),
                                                ),
                                                ...recommendation.analysisTags
                                                    .take(3)
                                                    .map(
                                                      (tag) => Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 6,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: const Color(
                                                            0xFFEFF5FF,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                16,
                                                              ),
                                                        ),
                                                        child: Text(tag),
                                                      ),
                                                    ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          16,
                                                        ),
                                                    border: Border.all(
                                                      color: const Color(
                                                        0xFFD8E4FF,
                                                      ),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '${recommendation.questionCount} questions',
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (recommendation
                                                .focusAreas
                                                .isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: recommendation
                                                    .focusAreas
                                                    .map(
                                                      (focus) => Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 6,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: Colors.white,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                16,
                                                              ),
                                                          border: Border.all(
                                                            color: const Color(
                                                              0xFFD8E4FF,
                                                            ),
                                                          ),
                                                        ),
                                                        child: Text(focus),
                                                      ),
                                                    )
                                                    .toList(),
                                              ),
                                            ],
                                            const SizedBox(height: 12),
                                            ElevatedButton.icon(
                                              onPressed: () async {
                                                final canStart =
                                                    await NetworkGuardService.requireInternet(
                                                      context,
                                                      message:
                                                          'Internet connection is required to start an assessment.',
                                                      dedupeKey:
                                                          'recommendation_assessment_start',
                                                    );
                                                if (!context.mounted ||
                                                    !canStart) {
                                                  return;
                                                }
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) => AssessmentScreen(
                                                      launchConfig: recommendation
                                                          .toLaunchConfig(
                                                            course:
                                                                currentCourse,
                                                            classLevel:
                                                                currentClass,
                                                            preferredSubjects:
                                                                currentSubjects,
                                                          ),
                                                    ),
                                                  ),
                                                );
                                              },
                                              icon: const Icon(
                                                Icons.play_arrow_rounded,
                                              ),
                                              label: const Text(
                                                'Start Recommended Assessment',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final String label;

  const _InfoPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD8E4FF)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppUiColors.primaryBlue,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
