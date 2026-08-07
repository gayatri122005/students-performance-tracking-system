class CourseOption {
  final String code;
  final String label;

  const CourseOption({required this.code, required this.label});
}

class ClassLevelOption {
  final String code;
  final String label;
  final List<int> semesters;

  const ClassLevelOption({
    required this.code,
    required this.label,
    required this.semesters,
  });
}

class SubjectChoice {
  final String name;
  final bool isElective;

  const SubjectChoice({required this.name, this.isElective = false});
}

class AcademicCatalog {
  static const String defaultCourseCode = 'IT';

  static const List<CourseOption> courses = [
    CourseOption(code: 'IT', label: 'Information Technology'),
    CourseOption(code: 'CS', label: 'Computer Science'),
  ];

  static const List<ClassLevelOption> classLevels = [
    ClassLevelOption(code: 'FY', label: 'First Year', semesters: [1, 2]),
    ClassLevelOption(code: 'SY', label: 'Second Year', semesters: [3, 4]),
    ClassLevelOption(code: 'TY', label: 'Third Year', semesters: [5, 6]),
  ];

  static const Map<int, List<SubjectChoice>> _sharedSemesterCatalog = {
    1: [
      SubjectChoice(name: 'Programming Basics'),
      SubjectChoice(name: 'Digital Logic'),
      SubjectChoice(name: 'Mathematics-I'),
      SubjectChoice(name: 'Physics-I'),
      SubjectChoice(name: 'English'),
      SubjectChoice(name: 'Environmental Studies'),
      SubjectChoice(name: 'Communication Skills', isElective: true),
      SubjectChoice(name: 'Design Thinking', isElective: true),
    ],
    2: [
      SubjectChoice(name: 'Data Structures'),
      SubjectChoice(name: 'Mathematics-II'),
      SubjectChoice(name: 'Physics-II'),
      SubjectChoice(name: 'Chemistry'),
      SubjectChoice(name: 'Technical Writing'),
      SubjectChoice(name: 'Programming Lab-II'),
      SubjectChoice(name: 'Indian Constitution', isElective: true),
      SubjectChoice(name: 'Entrepreneurship', isElective: true),
    ],
    3: [
      SubjectChoice(name: 'DBMS'),
      SubjectChoice(name: 'Operating Systems'),
      SubjectChoice(name: 'Data Communication'),
      SubjectChoice(name: 'Web Technology'),
      SubjectChoice(name: 'Software Engineering'),
      SubjectChoice(name: 'Open Source Tools', isElective: true),
      SubjectChoice(name: 'UI/UX Fundamentals', isElective: true),
    ],
    4: [
      SubjectChoice(name: 'Object-Oriented Programming'),
      SubjectChoice(name: 'Networks'),
      SubjectChoice(name: 'Microprocessors'),
      SubjectChoice(name: 'Algorithms'),
      SubjectChoice(name: 'Advanced Databases'),
      SubjectChoice(name: 'Mobile App Development', isElective: true),
      SubjectChoice(name: 'DevOps Basics', isElective: true),
    ],
    5: [
      SubjectChoice(name: 'Compiler Design'),
      SubjectChoice(name: 'Artificial Intelligence'),
      SubjectChoice(name: 'Cloud Computing'),
      SubjectChoice(name: 'Cybersecurity'),
      SubjectChoice(name: 'Advanced Algorithms'),
      SubjectChoice(name: 'Machine Learning', isElective: true),
      SubjectChoice(name: 'Data Science', isElective: true),
    ],
    6: [
      SubjectChoice(name: 'Project/Capstone'),
      SubjectChoice(name: 'Professional Practice'),
      SubjectChoice(name: 'Internship/Industry Training'),
      SubjectChoice(name: 'Advanced Mobile Computing', isElective: true),
      SubjectChoice(name: 'Blockchain Applications', isElective: true),
      SubjectChoice(name: 'IoT Systems', isElective: true),
    ],
  };

  static const Map<String, Map<int, List<SubjectChoice>>> _courseCatalog = {
    'IT': _sharedSemesterCatalog,
    'CS': _sharedSemesterCatalog,
  };

  static String? normalizeCourse(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final upper = trimmed.toUpperCase();

    for (final option in courses) {
      if (option.code == upper || option.label.toUpperCase() == upper) {
        return option.code;
      }
    }
    return null;
  }

  static String normalizeCourseOrDefault(String? raw) {
    return normalizeCourse(raw) ?? defaultCourseCode;
  }

  static String? normalizeClassLevel(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final upper = trimmed.toUpperCase();

    for (final option in classLevels) {
      final labelUpper = option.label.toUpperCase();
      if (option.code == upper ||
          labelUpper == upper ||
          '$upper YEAR' == labelUpper) {
        return option.code;
      }
    }
    return null;
  }

  static String courseLabel(String? course) {
    final normalized = normalizeCourse(course);
    for (final option in courses) {
      if (option.code == normalized) {
        return option.label;
      }
    }
    return course?.trim().isNotEmpty == true ? course!.trim() : 'Not set';
  }

  static String classLevelLabel(String? classLevel) {
    final normalized = normalizeClassLevel(classLevel);
    for (final option in classLevels) {
      if (option.code == normalized) {
        return option.label;
      }
    }
    return classLevel?.trim().isNotEmpty == true
        ? classLevel!.trim()
        : 'Not set';
  }

  static bool isSemesterValidForClass(String? classLevel, int semester) {
    final normalized = normalizeClassLevel(classLevel);
    return getAvailableSemesters(normalized).contains(semester);
  }

  static List<int> getAvailableSemesters(String? classLevel) {
    final normalized = normalizeClassLevel(classLevel);
    for (final option in classLevels) {
      if (option.code == normalized) {
        return List<int>.from(option.semesters);
      }
    }
    return const [];
  }

  static String classLevelForSemester(int semester) {
    if (semester == 1 || semester == 2) return 'FY';
    if (semester == 3 || semester == 4) return 'SY';
    return 'TY';
  }

  static List<SubjectChoice> getSubjectOptions({
    String? course,
    required int semester,
  }) {
    final normalizedCourse = normalizeCourseOrDefault(course);
    final subjectMap = _courseCatalog[normalizedCourse] ?? _sharedSemesterCatalog;
    return List<SubjectChoice>.from(subjectMap[semester] ?? const []);
  }

  static List<String> getDefaultSelectedSubjects({
    String? course,
    required int semester,
  }) {
    return getSubjectOptions(
      course: course,
      semester: semester,
    ).where((subject) => !subject.isElective).map((subject) => subject.name).toList();
  }

  static List<String> getElectiveSubjects({
    String? course,
    required int semester,
  }) {
    return getSubjectOptions(
      course: course,
      semester: semester,
    ).where((subject) => subject.isElective).map((subject) => subject.name).toList();
  }

  static List<Map<String, dynamic>> buildSubjectSeedDocuments() {
    final documents = <Map<String, dynamic>>[];
    for (final course in courses) {
      for (final entry in _sharedSemesterCatalog.entries) {
        final semester = entry.key;
        final classLevel = classLevelForSemester(semester);
        for (var index = 0; index < entry.value.length; index++) {
          final subject = entry.value[index];
          documents.add({
            'id': _subjectDocumentId(
              course: course.code,
              classLevel: classLevel,
              semester: semester,
              subjectName: subject.name,
            ),
            'course': course.code,
            'courseLabel': course.label,
            'classLevel': classLevel,
            'semester': semester,
            'name': subject.name,
            'isElective': subject.isElective,
            'sortOrder': index + 1,
            'isActive': true,
          });
        }
      }
    }
    return documents;
  }

  static String _subjectDocumentId({
    required String course,
    required String classLevel,
    required int semester,
    required String subjectName,
  }) {
    final slug = subjectName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${course}_${classLevel}_sem${semester}_$slug';
  }
}
