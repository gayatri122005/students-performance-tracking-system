import 'academic_catalog.dart';

class AppUser {
  final String uid;
  final String firstName;
  final String? middleName;
  final String lastName;
  final String email;
  final String mobile;
  final String? course;
  final String? classLevel;
  final double? sscPercentage;
  final double? hscPercentage;

  AppUser({
    required this.uid,
    required this.firstName,
    this.middleName,
    required this.lastName,
    required this.email,
    required this.mobile,
    this.course,
    this.classLevel,
    this.sscPercentage,
    this.hscPercentage,
  });

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'firstName': firstName,
    'middleName': middleName,
    'lastName': lastName,
    'email': email,
    'mobile': mobile,
    'course': AcademicCatalog.normalizeCourse(course),
    'classLevel': AcademicCatalog.normalizeClassLevel(classLevel),
    'academicContext': {
      'course': AcademicCatalog.normalizeCourse(course),
      'classLevel': AcademicCatalog.normalizeClassLevel(classLevel),
    },
    'academicRecords': {
      'ssc': {'percentage': sscPercentage},
      'hsc': {'percentage': hscPercentage},
    },
  };

  static AppUser fromMap(Map<String, dynamic> map) {
    final currentSelection = Map<String, dynamic>.from(
      map['currentSelection'] as Map? ?? const <String, dynamic>{},
    );
    final academicContext = Map<String, dynamic>.from(
      map['academicContext'] as Map? ?? const <String, dynamic>{},
    );
    final academicRecords = Map<String, dynamic>.from(
      map['academicRecords'] as Map? ?? const <String, dynamic>{},
    );
    final ssc = Map<String, dynamic>.from(
      academicRecords['ssc'] as Map? ?? const <String, dynamic>{},
    );
    final hsc = Map<String, dynamic>.from(
      academicRecords['hsc'] as Map? ?? const <String, dynamic>{},
    );

    return AppUser(
      uid: map['uid']?.toString() ?? '',
      firstName: map['firstName']?.toString() ?? '',
      middleName: map['middleName']?.toString(),
      lastName: map['lastName']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      mobile: map['mobile']?.toString() ?? '',
      course: AcademicCatalog.normalizeCourse(
        currentSelection['course']?.toString() ??
            map['course']?.toString() ??
            academicContext['course']?.toString(),
      ),
      classLevel: AcademicCatalog.normalizeClassLevel(
        currentSelection['selectedClass']?.toString() ??
            map['classLevel']?.toString() ??
            academicContext['classLevel']?.toString(),
      ),
      sscPercentage:
          (ssc['percentage'] as num?)?.toDouble() ??
          (map['sscPercentage'] as num?)?.toDouble(),
      hscPercentage:
          (hsc['percentage'] as num?)?.toDouble() ??
          (map['hscPercentage'] as num?)?.toDouble(),
    );
  }
}
