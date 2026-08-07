import '../models/academic_catalog.dart';
import '../models/app_notification_model.dart';
import 'assessment_recommendation_service.dart';

class SmartNotificationService {
  static List<AppNotification> buildNotifications({
    required String uid,
    required List<Map<String, dynamic>> assessmentRecords,
    required List<Map<String, dynamic>> academicProgressRecords,
    String? currentClassLevel,
  }) {
    final normalizedClass = AcademicCatalog.normalizeClassLevel(
      currentClassLevel,
    );
    final scopedAssessments =
        assessmentRecords.where((record) {
          if (normalizedClass == null) {
            return true;
          }
          return AcademicCatalog.normalizeClassLevel(
                record['classLevel']?.toString(),
              ) ==
              normalizedClass;
        }).toList()..sort((a, b) {
          final aTs = a['timestamp']?.toString() ?? '';
          final bTs = b['timestamp']?.toString() ?? '';
          return bTs.compareTo(aTs);
        });
    final scopedProgress =
        academicProgressRecords.where((record) {
          if (normalizedClass == null) {
            return true;
          }
          return AcademicCatalog.normalizeClassLevel(
                record['selected_class']?.toString(),
              ) ==
              normalizedClass;
        }).toList()..sort((a, b) {
          final aTs = a['updatedAt']?.toString() ?? '';
          final bTs = b['updatedAt']?.toString() ?? '';
          return bTs.compareTo(aTs);
        });

    final recommendations =
        AssessmentRecommendationService.buildRecommendations(
          assessmentRecords: scopedAssessments,
          academicProgressRecords: scopedProgress,
          currentClassLevel: normalizedClass,
        );
    final notifications = <AppNotification>[];
    final now = DateTime.now();
    final latestAssessment = scopedAssessments.isEmpty
        ? null
        : scopedAssessments.first;
    final previousAssessment = scopedAssessments.length > 1
        ? scopedAssessments[1]
        : null;
    final latestProgress = scopedProgress.isEmpty ? null : scopedProgress.first;
    final previousProgress = scopedProgress.length > 1
        ? scopedProgress[1]
        : null;

    if (latestAssessment != null) {
      final assessmentId = _recordId(
        latestAssessment,
        fallbackPrefix: 'assessment',
      );
      final assessmentClass =
          AcademicCatalog.normalizeClassLevel(
            latestAssessment['classLevel']?.toString(),
          ) ??
          normalizedClass;
      final score = _toDouble(
        latestAssessment['percentageScore'] ?? latestAssessment['score'],
      );
      final previousScore = _toDouble(
        previousAssessment?['percentageScore'] ?? previousAssessment?['score'],
      );
      final scoreDelta = score - previousScore;
      final weakAreas = _toStringList(latestAssessment['weakAreas']);
      final strongAreas = _toStringList(
        latestAssessment['strongestAreas'] ?? latestAssessment['strongAreas'],
      );
      final classTestBand = _predictionBand(
        latestAssessment['classTestPrediction'],
      );
      final finalMarksBand = _predictionBand(
        latestAssessment['finalMarksPrediction'],
      );

      if (previousAssessment != null && scoreDelta <= -5) {
        notifications.add(
          AppNotification(
            id: 'performance_decline_$assessmentId',
            uid: uid,
            title: 'Performance is slipping',
            message: weakAreas.isNotEmpty
                ? 'Your latest score dropped by ${scoreDelta.abs().toStringAsFixed(1)} points. Revisit ${weakAreas.take(2).join(' and ')}.'
                : 'Your latest assessment score dropped by ${scoreDelta.abs().toStringAsFixed(1)} points. Take a focused reassessment soon.',
            type: 'performance',
            priority: 'high',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/history',
            classLevel: assessmentClass,
            relatedAssessmentId: assessmentId,
            metadata: {
              'score': score,
              'previousScore': previousScore,
              'weakAreas': weakAreas,
            },
          ),
        );
      } else if (score >= 80 || strongAreas.isNotEmpty) {
        notifications.add(
          AppNotification(
            id: 'performance_strength_$assessmentId',
            uid: uid,
            title: 'Strong performance trend',
            message: strongAreas.isNotEmpty
                ? 'You are doing well in ${strongAreas.take(2).join(' and ')}. Keep that momentum going.'
                : 'Your recent assessment score is strong at ${score.toStringAsFixed(1)}%. Keep practicing consistently.',
            type: 'performance',
            priority: 'normal',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/history',
            classLevel: assessmentClass,
            relatedAssessmentId: assessmentId,
            metadata: {'score': score, 'strongAreas': strongAreas},
          ),
        );
      }

      if (_isPredictionRisk(classTestBand) ||
          _isPredictionRisk(finalMarksBand)) {
        notifications.add(
          AppNotification(
            id: 'prediction_risk_$assessmentId',
            uid: uid,
            title: 'Prediction needs attention',
            message:
                'Class Test: ${classTestBand ?? 'Pending'} | Final Marks: ${finalMarksBand ?? 'Pending'}. Focus on weak areas to improve the next prediction.',
            type: 'prediction',
            priority: 'high',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/history',
            classLevel: assessmentClass,
            relatedAssessmentId: assessmentId,
            metadata: {
              'classTestBand': classTestBand,
              'finalMarksBand': finalMarksBand,
            },
          ),
        );
      } else if (classTestBand != null || finalMarksBand != null) {
        notifications.add(
          AppNotification(
            id: 'prediction_positive_$assessmentId',
            uid: uid,
            title: 'Prediction outlook looks good',
            message:
                'Class Test: ${classTestBand ?? 'Pending'} | Final Marks: ${finalMarksBand ?? 'Pending'}. Stay consistent and keep practicing.',
            type: 'prediction',
            priority: 'normal',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/history',
            classLevel: assessmentClass,
            relatedAssessmentId: assessmentId,
            metadata: {
              'classTestBand': classTestBand,
              'finalMarksBand': finalMarksBand,
            },
          ),
        );
      }

      if (weakAreas.isNotEmpty) {
        notifications.add(
          AppNotification(
            id: 'weak_areas_$assessmentId',
            uid: uid,
            title: 'Weak areas need practice',
            message:
                'Spend extra time on ${weakAreas.take(2).join(' and ')} to lift your next assessment and final marks prediction.',
            type: 'suggestion',
            priority: 'high',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/study-resources',
            classLevel: assessmentClass,
            relatedAssessmentId: assessmentId,
            metadata: {'weakAreas': weakAreas},
          ),
        );
      }
    }

    if (latestProgress != null) {
      final semesterId =
          latestProgress['semester_id']?.toString() ??
          latestProgress['semesterId']?.toString() ??
          _recordId(latestProgress, fallbackPrefix: 'semester');
      final progressClass =
          AcademicCatalog.normalizeClassLevel(
            latestProgress['selected_class']?.toString(),
          ) ??
          normalizedClass;
      final progressResult = _predictionResult(latestProgress);
      final riskSubjects = _highRiskSubjects(latestProgress);
      final trendDelta =
          _progressAverage(latestProgress) - _progressAverage(previousProgress);

      if (_isPredictionRisk(progressResult) || riskSubjects.isNotEmpty) {
        notifications.add(
          AppNotification(
            id: 'semester_risk_$semesterId',
            uid: uid,
            title: 'Semester prediction risk detected',
            message: riskSubjects.isNotEmpty
                ? 'Watch ${riskSubjects.take(2).join(' and ')} closely. Your current semester prediction suggests extra practice is needed.'
                : 'Your latest semester prediction is ${progressResult ?? 'at risk'}. Review suggestions and take another targeted assessment.',
            type: 'prediction',
            priority: 'high',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/prediction-history',
            classLevel: progressClass,
            semesterId: semesterId,
            relatedPredictionId: semesterId,
            metadata: {
              'predictionResult': progressResult,
              'riskSubjects': riskSubjects,
            },
          ),
        );
      } else if (trendDelta <= -5) {
        notifications.add(
          AppNotification(
            id: 'semester_trend_$semesterId',
            uid: uid,
            title: 'Semester trend is decreasing',
            message:
                'Your semester performance average has dropped by ${trendDelta.abs().toStringAsFixed(1)} points. Take a recovery assessment to stabilize the trend.',
            type: 'performance',
            priority: 'high',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/study-resources',
            classLevel: progressClass,
            semesterId: semesterId,
            relatedPredictionId: semesterId,
            metadata: {'trendDelta': trendDelta},
          ),
        );
      } else if (progressResult == 'Strong' || trendDelta >= 5) {
        notifications.add(
          AppNotification(
            id: 'semester_positive_$semesterId',
            uid: uid,
            title: 'Semester progress looks strong',
            message:
                'Your latest semester trend is improving. Keep practicing steadily to protect your prediction outcomes.',
            type: 'performance',
            priority: 'normal',
            isRead: false,
            createdAt: now,
            updatedAt: now,
            actionRoute: '/prediction-history',
            classLevel: progressClass,
            semesterId: semesterId,
            relatedPredictionId: semesterId,
            metadata: {
              'predictionResult': progressResult,
              'trendDelta': trendDelta,
            },
          ),
        );
      }
    }

    if (recommendations.isNotEmpty) {
      final topRecommendation = recommendations.first;
      notifications.add(
        AppNotification(
          id: 'recommendation_${topRecommendation.id}_${normalizedClass ?? 'global'}',
          uid: uid,
          title: 'Take a recommended assessment',
          message: topRecommendation.summary,
          type: 'suggestion',
          priority: topRecommendation.priority.toLowerCase().contains('high')
              ? 'high'
              : 'normal',
          isRead: false,
          createdAt: now,
          updatedAt: now,
          actionRoute: '/study-resources',
          classLevel: normalizedClass,
          metadata: {
            'recommendationId': topRecommendation.id,
            'focusAreas': topRecommendation.focusAreas,
            'reason': topRecommendation.reason,
          },
        ),
      );
    }

    final deduped = <String>{};
    return notifications.where((item) => deduped.add(item.id)).take(5).toList();
  }

  static String _recordId(
    Map<String, dynamic>? map, {
    required String fallbackPrefix,
  }) {
    final raw =
        map?['id']?.toString() ??
        map?['assessmentId']?.toString() ??
        map?['resultId']?.toString() ??
        map?['semesterId']?.toString() ??
        map?['semester_id']?.toString();
    if (raw != null && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return '${fallbackPrefix}_${DateTime.now().millisecondsSinceEpoch}';
  }

  static List<String> _toStringList(dynamic raw) {
    if (raw is! Iterable) {
      return const <String>[];
    }
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static double _toDouble(dynamic raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  static String? _predictionBand(dynamic raw) {
    if (raw is! Map) {
      return null;
    }
    return raw['predictionBand']?.toString();
  }

  static bool _isPredictionRisk(String? band) {
    if (band == null) {
      return false;
    }
    final normalized = band.toLowerCase();
    return normalized.contains('risk') ||
        normalized.contains('need') ||
        normalized.contains('low');
  }

  static String? _predictionResult(Map<String, dynamic> progressRecord) {
    final step2 = progressRecord['step2_data'];
    final step1 = progressRecord['step1_data'];
    if (step2 is Map && step2['prediction_result'] != null) {
      return step2['prediction_result']?.toString();
    }
    if (step1 is Map && step1['prediction_result'] != null) {
      return step1['prediction_result']?.toString();
    }
    return progressRecord['status']?.toString();
  }

  static List<String> _highRiskSubjects(Map<String, dynamic> progressRecord) {
    final step2 = progressRecord['step2_data'];
    final step1 = progressRecord['step1_data'];
    final source = step2 is Map
        ? step2
        : step1 is Map
        ? step1
        : null;
    final riskMap = source is Map ? source['subject_risk'] : null;
    if (riskMap is! Map) {
      return const <String>[];
    }
    return riskMap.entries
        .where((entry) => entry.value.toString().toLowerCase().contains('high'))
        .map((entry) => entry.key.toString())
        .toList();
  }

  static double _progressAverage(Map<String, dynamic>? progressRecord) {
    if (progressRecord == null) {
      return 0.0;
    }
    final step2 = progressRecord['step2_data'];
    final step1 = progressRecord['step1_data'];
    final source = step2 is Map
        ? step2
        : step1 is Map
        ? step1
        : null;
    final performance = source is Map ? source['performance'] : null;
    if (performance is Map && performance['average_percentage'] is num) {
      return (performance['average_percentage'] as num).toDouble();
    }
    return 0.0;
  }
}
