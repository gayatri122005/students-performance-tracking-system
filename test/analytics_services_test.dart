import 'package:flutter_test/flutter_test.dart';
import 'package:spt/models/question_model.dart';
import 'package:spt/services/assessment_recommendation_service.dart';
import 'package:spt/services/assessment_scoring_service.dart';
import 'package:spt/services/career_insights_service.dart';
import 'package:spt/services/dashboard_analytics_service.dart';
import 'package:spt/services/performance_analytics_service.dart';
import 'package:spt/services/semester_prediction_service.dart';
import 'package:spt/utils/question_bank.dart';

void main() {
  group('DashboardAnalyticsService', () {
    test(
      'keeps class test and final predictions mapped to step1 and step2',
      () {
        final dashboard = DashboardAnalyticsService.build(
          assessmentRecords: const [],
          academicProgressRecords: [
            _progressRecord(
              semester: 1,
              classLevel: 'FY',
              step1Average: 62,
              step2Average: 81,
            ),
          ],
          eventRecords: const [],
          currentSelection: const {
            'selectedClass': 'FY',
            'selectedSemester': 1,
            'semesterId': 'FY_Sem1',
          },
        );

        final point = dashboard.performancePoints.single;
        expect(point.classTestPredictionScore, 62);
        expect(point.hasClassTestPrediction, isTrue);
        expect(point.finalMarksPredictionScore, 81);
        expect(point.hasFinalMarksPrediction, isTrue);
      },
    );
  });

  group('PerformanceAnalyticsService', () {
    test('uses explicit step data for prediction gauges and summary rows', () {
      final dashboard = PerformanceAnalyticsService.buildDashboardData(
        assessmentRecords: const [],
        academicProgressRecords: [
          _progressRecord(
            semester: 1,
            classLevel: 'FY',
            step1Average: 62,
            step2Average: 81,
          ),
        ],
        currentClassLevel: 'FY',
        benchmarkRecords: const [],
      );

      final semesterRow = dashboard.semesterSummaryRows.firstWhere(
        (row) => row.classLevel == 'FY' && row.semester == 1,
      );

      expect(dashboard.classTestPrediction.hasData, isTrue);
      expect(dashboard.classTestPrediction.value, 62);
      expect(dashboard.finalMarksPrediction.hasData, isTrue);
      expect(dashboard.finalMarksPrediction.value, 81);
      expect(semesterRow.classTestPredictionScore, 62);
    });

    test(
      'marks class test prediction as pending when only final data exists',
      () {
        final dashboard = PerformanceAnalyticsService.buildDashboardData(
          assessmentRecords: const [],
          academicProgressRecords: [
            _progressRecord(semester: 1, classLevel: 'FY', step2Average: 74),
          ],
          currentClassLevel: 'FY',
          benchmarkRecords: const [],
        );

        expect(dashboard.classTestPrediction.hasData, isFalse);
        expect(dashboard.classTestPrediction.band, 'Pending');
        expect(dashboard.classTestPrediction.value, 0);
        expect(dashboard.finalMarksPrediction.hasData, isTrue);
        expect(dashboard.finalMarksPrediction.value, 74);
      },
    );

    test('builds class-wise pie slices from completed final marks predictions', () {
      final dashboard = PerformanceAnalyticsService.buildDashboardData(
        assessmentRecords: const [],
        academicProgressRecords: const [],
        currentClassLevel: 'FY',
        benchmarkRecords: const [],
        predictionRecords: const [
          {
            'classLevel': 'FY',
            'predictionType': 'final_marks',
            'finalMarksCompleted': true,
            'finalMarksPrediction': 75.0,
          },
          {
            'classLevel': 'TY',
            'predictionType': 'final_marks',
            'finalMarksCompleted': true,
            'finalMarksPrediction': 82.0,
          },
          {
            'classLevel': 'SY',
            'predictionType': 'final_marks',
            'finalMarksCompleted': false,
            'finalMarksPrediction': 68.0,
          },
        ],
      );

      final fySlice = dashboard.classComparison.slices.firstWhere(
        (slice) => slice.classLevel == 'FY',
      );
      final sySlice = dashboard.classComparison.slices.firstWhere(
        (slice) => slice.classLevel == 'SY',
      );
      final tySlice = dashboard.classComparison.slices.firstWhere(
        (slice) => slice.classLevel == 'TY',
      );

      expect(fySlice.hasCompletedPrediction, isTrue);
      expect(fySlice.average, 75.0);
      expect(sySlice.hasCompletedPrediction, isFalse);
      expect(sySlice.statusLabel, 'Pending');
      expect(tySlice.hasCompletedPrediction, isTrue);
      expect(tySlice.average, 82.0);
      expect(dashboard.classComparison.completedClassCount, 2);
      expect(dashboard.classComparison.pendingClassCount, 1);
    });

    test(
      'serializes and deserializes dashboard data for history snapshots',
      () {
        final dashboard = PerformanceAnalyticsService.buildDashboardData(
          assessmentRecords: const [],
          academicProgressRecords: [
            _progressRecord(
              semester: 1,
              classLevel: 'FY',
              step1Average: 62,
              step2Average: 81,
            ),
          ],
          currentClassLevel: 'FY',
          benchmarkRecords: const [],
        );

        final serialized = PerformanceAnalyticsService.serializeDashboardData(
          dashboard,
        );
        final restored = PerformanceAnalyticsService.deserializeDashboardData(
          serialized,
        );

        expect(restored.activeClassLevel, 'FY');
        expect(restored.classTestPrediction.value, 62);
        expect(restored.finalMarksPrediction.value, 81);
        expect(restored.semesterTrend.first.semester, 1);
      },
    );
  });

  group('AssessmentRecommendationService', () {
    test('builds previous-performance and weak-area sections only', () {
      final sections =
          AssessmentRecommendationService.buildRecommendationSections(
            assessmentRecords: [
              {
                'classLevel': 'FY',
                'timestamp': '2026-04-02T12:00:00.000Z',
                'percentageScore': 52,
                'weakAreas': ['Networking', 'Database'],
                'strongestAreas': ['Programming'],
                'subjects': ['Networking', 'Database'],
                'questionReview': [
                  {'subject': 'Networking'},
                  {'subject': 'Database'},
                ],
                'finalMarksPrediction': {
                  'predictedPercentage': 58,
                  'predictionBand': 'Needs Improvement',
                },
              },
              {
                'classLevel': 'FY',
                'timestamp': '2026-03-20T12:00:00.000Z',
                'percentageScore': 66,
              },
            ],
            academicProgressRecords: [
              _progressRecord(
                semester: 1,
                classLevel: 'FY',
                step1Average: 55,
                step2Average: 59,
              ),
            ],
            currentClassLevel: 'FY',
          );

      expect(sections.map((section) => section.id), [
        AssessmentRecommendationService.previousPerformanceSectionId,
        AssessmentRecommendationService.weakAreasSectionId,
      ]);
      expect(sections.first.recommendations, isNotEmpty);
      expect(
        sections.first.recommendations.every(
          (item) =>
              item.entryPointId ==
              AssessmentRecommendationService.previousPerformanceSectionId,
        ),
        isTrue,
      );
    });
  });

  group('Question', () {
    test('supports Firestore question aliases for questionId and question', () {
      final question = Question.fromMap({
        'questionId': 'q_1',
        'question': 'What is Flutter?',
        'options': ['SDK', 'IDE', 'Browser', 'OS'],
        'correctAnswerIndex': 0,
        'category': 'Programming',
        'difficulty': 'Easy',
      });

      expect(question.id, 'q_1');
      expect(question.text, 'What is Flutter?');
      expect(question.correctAnswer, 0);
      expect(question.toMap()['questionId'], 'q_1');
      expect(question.toMap()['question'], 'What is Flutter?');
      expect(question.isUsable, isTrue);
    });

    test('preserves performance metadata used by recommended assessments', () {
      final question = Question.fromMap({
        'questionId': 'q_perf',
        'question': 'Which SQL clause filters rows?',
        'options': ['WHERE', 'ORDER BY', 'GROUP BY', 'JOIN'],
        'correctAnswerIndex': 0,
        'category': 'Database',
        'difficulty': 'Basic',
        'subject': 'Database Fundamentals',
        'topic': 'SQL Filtering',
        'performanceLevel': 'weak',
        'isWeakAreaFocused': true,
      });

      expect(question.performanceLevel, 'weak');
      expect(question.isWeakAreaFocused, isTrue);
      expect(question.toMap()['performanceLevel'], 'weak');
      expect(question.toMap()['isWeakAreaFocused'], isTrue);
    });

    test(
      'treats malformed question payloads as unusable instead of crashing',
      () {
        final question = Question.fromMap({
          'questionId': 'broken_question',
          'question': 'Broken',
          'correctAnswerIndex': 4,
        });

        expect(question.options, isEmpty);
        expect(question.isUsable, isFalse);
      },
    );

    test('recommended question bank includes non-basic questions per course', () {
      final itRecommended = questionBankForCourse(
        'IT',
      ).where((question) => question.difficulty != 'Basic').toList();
      final csRecommended = questionBankForCourse(
        'CS',
      ).where((question) => question.difficulty != 'Basic').toList();

      expect(itRecommended.length, greaterThanOrEqualTo(10));
      expect(csRecommended.length, greaterThanOrEqualTo(10));
      expect(
        itRecommended.any((question) => question.isWeakAreaFocused),
        isTrue,
      );
      expect(
        csRecommended.any((question) => question.isWeakAreaFocused),
        isTrue,
      );
    });
  });

  group('SemesterPredictionService', () {
    test('blocks Semester 2 until Semester 1 is completed', () {
      final message = SemesterPredictionService.validateSemesterSelection(
        classLevel: 'FY',
        semester: 2,
        completedSemesterIds: const <String>{},
      );

      expect(
        message,
        'Please complete Semester 1 prediction before selecting Semester 2.',
      );
    });

    test('locks class test once step 1 is already completed', () {
      final accessState = SemesterPredictionService.resolveAccessState(
        classTestCompleted: true,
        finalMarksCompleted: false,
      );

      expect(accessState.canSubmitClassTest, isFalse);
      expect(accessState.canSubmitFinalMarks, isTrue);
      expect(accessState.hasPendingFinalMarks, isTrue);
    });

    test('locks both prediction types once final marks are completed', () {
      final accessState = SemesterPredictionService.resolveAccessState(
        classTestCompleted: true,
        finalMarksCompleted: true,
      );

      expect(accessState.canSubmitClassTest, isFalse);
      expect(accessState.canSubmitFinalMarks, isFalse);
      expect(accessState.isSemesterLocked, isTrue);
      expect(
        accessState.warningMessage,
        'You have already completed predictions for this semester',
      );
    });
  });

  group('CareerInsightsService', () {
    test('recommends software development for programming strengths', () {
      final snapshot = CareerInsightsService.buildSnapshot(
        assessmentRecords: [
          {
            'classLevel': 'FY',
            'strongAreas': ['Programming Basics', 'Data Structures'],
            'interestInsights': ['App Development', 'Programming'],
            'performanceMetrics': {
              'strengths': ['Programming Basics', 'Data Structures'],
              'interestInsights': ['App Development'],
            },
            'subjects': ['Programming Basics', 'Data Structures'],
          },
        ],
        academicProgressRecords: [
          _progressRecord(
            semester: 1,
            classLevel: 'FY',
            step1Average: 78,
            step2Average: 84,
          ),
        ],
        currentClassLevel: 'FY',
      );

      expect(snapshot.recommendations, isNotEmpty);
      expect(snapshot.recommendations.first.name, 'Software Development');
    });

    test('builds growth points from semester performance history', () {
      final snapshot = CareerInsightsService.buildSnapshot(
        assessmentRecords: const [],
        academicProgressRecords: [
          _progressRecord(semester: 1, classLevel: 'FY', step1Average: 62),
          _progressRecord(
            semester: 2,
            classLevel: 'FY',
            step1Average: 74,
            step2Average: 79,
          ),
        ],
        currentClassLevel: 'FY',
      );

      expect(snapshot.growthPoints, isNotEmpty);
      expect(snapshot.growthPoints.first.label, 'Sem 1');
      expect(snapshot.growthPoints.last.label, 'Sem 2');
    });
  });

  group('AssessmentScoringService', () {
    test('returns a safe empty result when no questions are available', () {
      final result = AssessmentScoringService.calculateScore(
        uid: 'user_1',
        questions: const <Question>[],
        userAnswers: const <int?>[],
        timeSpentSeconds: 0,
      );

      expect(result.totalQuestions, 0);
      expect(result.correctAnswers, 0);
      expect(result.percentageScore, 0);
      expect(result.suggestions, isNotEmpty);
    });
  });
}

Map<String, dynamic> _progressRecord({
  required int semester,
  required String classLevel,
  double? step1Average,
  double? step2Average,
}) {
  return {
    'semester_id': '${classLevel}_Sem$semester',
    'selected_class': classLevel,
    'selected_semester': semester,
    'updatedAt': '2026-04-02T12:00:00.000Z',
    if (step1Average != null)
      'step1_data': {
        'performance': {
          'average_percentage': step1Average,
          'gpa': step1Average / 10,
          'grade': 'B',
        },
        'percentages': {'Maths': step1Average},
        'subject_risk': {'Maths': 'Average'},
        'prediction_result': 'Average',
        'timestamp': '2026-04-01T12:00:00.000Z',
      },
    if (step2Average != null)
      'step2_data': {
        'performance': {
          'average_percentage': step2Average,
          'gpa': step2Average / 10,
          'grade': 'A',
        },
        'percentages': {'Maths': step2Average},
        'subject_risk': {'Maths': 'Strong'},
        'prediction_result': 'Strong',
        'timestamp': '2026-04-02T12:00:00.000Z',
      },
  };
}
