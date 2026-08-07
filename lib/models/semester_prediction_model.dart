import 'package:cloud_firestore/cloud_firestore.dart';

import 'academic_catalog.dart';

class SemesterPrediction {
  final String uid;
  final String semesterId;
  final int semester;
  final String? course;
  final String classLevel;
  final List<String> selectedSubjects;
  final Map<String, double> subjectMarks;
  final Map<String, String> subjectRisk;
  final String overallRiskLevel;
  final double gpaEstimate;
  final List<String> suggestions;
  final Map<String, double>? finalMarks;
  final DateTime createdAt;
  final DateTime? completedAt;
  final String status;

  SemesterPrediction({
    required this.uid,
    String? semesterId,
    required this.semester,
    this.course,
    required this.classLevel,
    required this.selectedSubjects,
    required this.subjectMarks,
    required this.subjectRisk,
    required this.overallRiskLevel,
    required this.gpaEstimate,
    required this.suggestions,
    this.finalMarks,
    required this.createdAt,
    this.completedAt,
    required this.status,
  }) : semesterId = semesterId ?? '${classLevel}_Sem$semester';

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'semesterId': semesterId,
      'semester': semester,
      'course': course,
      'classLevel': classLevel,
      'selectedSubjects': selectedSubjects,
      'subjectMarks': subjectMarks,
      'subjectRisk': subjectRisk,
      'overallRiskLevel': overallRiskLevel,
      'gpaEstimate': gpaEstimate,
      'suggestions': suggestions,
      'finalMarks': finalMarks,
      'createdAt': createdAt.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'status': status,
    };
  }

  static SemesterPrediction fromMap(Map<String, dynamic> map) {
    final subjectMarks = _toDoubleMap(map['subjectMarks']);
    final finalMarks = map['finalMarks'] == null
        ? null
        : _toDoubleMap(map['finalMarks']);
    final selectedSubjects = _toStringList(map['selectedSubjects']).isNotEmpty
        ? _toStringList(map['selectedSubjects'])
        : subjectMarks.keys.toList();
    final semester = _toInt(map['semester']);
    final classLevel = AcademicCatalog.normalizeClassLevel(
      map['classLevel']?.toString(),
    );
    return SemesterPrediction(
      uid: map['uid']?.toString() ?? '',
      semesterId:
          (map['semesterId'] as String?) ??
          '${classLevel ?? ''}_Sem$semester',
      semester: semester,
      course: AcademicCatalog.normalizeCourse(map['course']?.toString()) ??
          map['course']?.toString(),
      classLevel: classLevel ?? '',
      selectedSubjects: selectedSubjects,
      subjectMarks: subjectMarks,
      subjectRisk: Map<String, String>.from(
        (map['subjectRisk'] as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ) ??
            const <String, String>{},
      ),
      overallRiskLevel: map['overallRiskLevel']?.toString() ?? 'Pending',
      gpaEstimate: _toDouble(map['gpaEstimate']),
      suggestions: _toStringList(map['suggestions']),
      finalMarks: finalMarks,
      createdAt: _toDateTime(map['createdAt']),
      completedAt: _toNullableDateTime(map['completedAt']),
      status: map['status']?.toString() ?? 'pending',
    );
  }

  static SemesterPrediction fromAcademicProgress(
    Map<String, dynamic> map, {
    required String semesterDocId,
  }) {
    if (map['step2_data'] is Map) {
      return fromAcademicProgressStep2(map, semesterDocId: semesterDocId);
    }
    return fromAcademicProgressStep1(map, semesterDocId: semesterDocId);
  }

  static SemesterPrediction fromAcademicProgressStep1(
    Map<String, dynamic> map, {
    required String semesterDocId,
  }) {
    return _fromAcademicProgressStep(
      map,
      semesterDocId: semesterDocId,
      stepKey: 'step1_data',
    );
  }

  static SemesterPrediction fromAcademicProgressStep2(
    Map<String, dynamic> map, {
    required String semesterDocId,
  }) {
    return _fromAcademicProgressStep(
      map,
      semesterDocId: semesterDocId,
      stepKey: 'step2_data',
    );
  }

  static SemesterPrediction _fromAcademicProgressStep(
    Map<String, dynamic> map, {
    required String semesterDocId,
    required String stepKey,
  }) {
    final selectedSemesterRaw = _toNullableInt(map['selected_semester']);
    final selectedSemester =
        selectedSemesterRaw ?? _semesterFromDocId(semesterDocId);
    final selectedCourse =
        AcademicCatalog.normalizeCourse(map['selected_course']?.toString()) ??
        map['selected_course']?.toString() ??
        AcademicCatalog.normalizeCourse(map['course']?.toString()) ??
        map['course']?.toString();
    final selectedClass =
        AcademicCatalog.normalizeClassLevel(map['selected_class']?.toString()) ??
        _classLevelFromDocId(semesterDocId) ??
        '';
    final step1 = _asMap(map['step1_data']);
    final step2 = _asMap(map['step2_data']);
    final source = stepKey == 'step2_data'
        ? step2 ?? const <String, dynamic>{}
        : step1 ?? const <String, dynamic>{};
    final performance = source['performance'] is Map
        ? Map<String, dynamic>.from(source['performance'] as Map)
        : null;
    final selectedSubjects = _toStringList(map['subjects']).isNotEmpty
        ? _toStringList(map['subjects'])
        : _subjectsFromStoredData(step2 ?? step1 ?? const <String, dynamic>{});

    return SemesterPrediction(
      uid: map['userId']?.toString() ?? '',
      semesterId: semesterDocId,
      semester: selectedSemester,
      course: selectedCourse,
      classLevel: selectedClass,
      selectedSubjects: selectedSubjects,
      subjectMarks: _toDoubleMap(source['percentages']),
      subjectRisk: Map<String, String>.from(
        (source['subject_risk'] as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ) ??
            const <String, String>{},
      ),
      overallRiskLevel:
          source['prediction_result']?.toString() ??
          map['status']?.toString() ??
          'Pending',
      gpaEstimate: (performance?['gpa'] as num?)?.toDouble() ?? 0.0,
      suggestions: _toStringList(source['suggestions']),
      finalMarks: stepKey == 'step2_data'
          ? _extractObtainedMap(source['subject_marks'])
          : null,
      createdAt: _toDateTime(
        step1?['timestamp'] ?? map['createdAt'],
        fallback: DateTime.now(),
      ),
      completedAt: stepKey == 'step2_data'
          ? _toNullableDateTime(source['timestamp'])
          : null,
      status: stepKey == 'step2_data'
          ? 'completed'
          : (map['status']?.toString() ?? 'step2_pending'),
    );
  }

  static Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  static Map<String, double> _toDoubleMap(dynamic raw) {
    if (raw is! Map) return const <String, double>{};
    return raw.map<String, double>((k, v) {
      final value = v is num ? v.toDouble() : double.tryParse('$v') ?? 0.0;
      return MapEntry(k.toString(), value);
    });
  }

  static List<String> _toStringList(dynamic raw) {
    if (raw is! Iterable) return const <String>[];
    return raw
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static Map<String, double> _extractObtainedMap(dynamic raw) {
    if (raw is! Map) return const <String, double>{};
    final out = <String, double>{};
    raw.forEach((key, value) {
      if (value is Map && value['obtained'] is num) {
        out[key.toString()] = (value['obtained'] as num).toDouble();
      } else if (value is num) {
        out[key.toString()] = value.toDouble();
      }
    });
    return out;
  }

  static List<String> _subjectsFromStoredData(Map<String, dynamic> source) {
    final fromMarks = source['subject_marks'];
    if (fromMarks is Map && fromMarks.isNotEmpty) {
      return fromMarks.keys.map((key) => key.toString()).toList();
    }
    final fromPercentages = source['percentages'];
    if (fromPercentages is Map && fromPercentages.isNotEmpty) {
      return fromPercentages.keys.map((key) => key.toString()).toList();
    }
    return const <String>[];
  }

  static DateTime _toDateTime(dynamic raw, {DateTime? fallback}) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw) ?? fallback ?? DateTime.now();
    }
    return fallback ?? DateTime.now();
  }

  static DateTime? _toNullableDateTime(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw);
    }
    return null;
  }

  static int _toInt(dynamic raw) {
    if (raw is num) {
      return raw.toInt();
    }
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  static double _toDouble(dynamic raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  static int? _toNullableInt(dynamic raw) {
    if (raw is num) {
      return raw.toInt();
    }
    return int.tryParse(raw?.toString() ?? '');
  }

  static int _semesterFromDocId(String semesterDocId) {
    final match = RegExp(r'Sem(\d+)$', caseSensitive: false).firstMatch(
      semesterDocId,
    );
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static String? _classLevelFromDocId(String semesterDocId) {
    final match = RegExp(r'^(FY|SY|TY)_', caseSensitive: false).firstMatch(
      semesterDocId,
    );
    return AcademicCatalog.normalizeClassLevel(match?.group(1));
  }
}
