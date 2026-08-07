import 'package:cloud_firestore/cloud_firestore.dart';

class AssessmentResult {
  final String uid;
  final String userId;
  final String? semesterId;
  final DateTime timestamp;
  final int totalQuestions;
  final int correctAnswers;
  final double percentageScore;
  final Map<String, int> categoryScores;
  final Map<String, int> categoryTotals;
  final List<String> weakAreas;
  final String performanceLevel;
  final List<String> suggestions;
  final int timeSpentSeconds;
  final String assessmentType;
  final double marksObtained;
  final String grade;
  final DateTime? evaluationTimestamp;

  AssessmentResult({
    required this.uid,
    String? userId,
    this.semesterId,
    required this.timestamp,
    required this.totalQuestions,
    required this.correctAnswers,
    required this.percentageScore,
    required this.categoryScores,
    required this.categoryTotals,
    required this.weakAreas,
    required this.performanceLevel,
    required this.suggestions,
    required this.timeSpentSeconds,
    this.assessmentType = 'quiz',
    double? marksObtained,
    String? grade,
    this.evaluationTimestamp,
  }) : userId = userId ?? uid,
       marksObtained = marksObtained ?? percentageScore,
       grade = grade ?? performanceLevel;

  String get studentId => userId;

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'userId': userId,
      'studentId': userId,
      'semesterId': semesterId,
      'timestamp': timestamp.toIso8601String(),
      'totalQuestions': totalQuestions,
      'correctAnswers': correctAnswers,
      'percentageScore': percentageScore,
      'categoryScores': categoryScores,
      'categoryTotals': categoryTotals,
      'weakAreas': weakAreas,
      'performanceLevel': performanceLevel,
      'suggestions': suggestions,
      'timeSpentSeconds': timeSpentSeconds,
      'assessmentType': assessmentType,
      'marksObtained': marksObtained,
      'grade': grade,
      'evaluationTimestamp': (evaluationTimestamp ?? timestamp).toIso8601String(),
    };
  }

  static AssessmentResult fromMap(Map<String, dynamic> map) {
    return AssessmentResult(
      uid: map['uid']?.toString() ?? '',
      userId:
          map['userId']?.toString() ??
          map['studentId']?.toString() ??
          map['uid']?.toString() ??
          '',
      semesterId: map['semesterId']?.toString(),
      timestamp: _toDateTime(map['timestamp']),
      totalQuestions: _toInt(map['totalQuestions']),
      correctAnswers: _toInt(map['correctAnswers']),
      percentageScore: _toDouble(map['percentageScore']),
      categoryScores: _toIntMap(map['categoryScores']),
      categoryTotals: _toIntMap(map['categoryTotals']),
      weakAreas: _toStringList(map['weakAreas']),
      performanceLevel: map['performanceLevel']?.toString() ?? 'Unrated',
      suggestions: _toStringList(map['suggestions']),
      timeSpentSeconds: _toInt(map['timeSpentSeconds']),
      assessmentType: map['assessmentType']?.toString() ?? 'quiz',
      marksObtained: map['marksObtained'] == null
          ? null
          : _toDouble(map['marksObtained']),
      grade: map['grade']?.toString(),
      evaluationTimestamp: map['evaluationTimestamp'] != null
          ? _toDateTime(map['evaluationTimestamp'])
          : null,
    );
  }

  static int _toInt(dynamic value) {
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static double _toDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static Map<String, int> _toIntMap(dynamic raw) {
    if (raw is! Map) return const <String, int>{};
    return raw.map<String, int>(
      (key, value) => MapEntry(key.toString(), _toInt(value)),
    );
  }

  static List<String> _toStringList(dynamic raw) {
    if (raw is! Iterable) return const <String>[];
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static DateTime _toDateTime(dynamic raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.now();
    }
    return DateTime.now();
  }
}
