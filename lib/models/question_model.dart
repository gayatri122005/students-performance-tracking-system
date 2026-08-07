class Question {
  final String id;
  final String text;
  final List<String> options;
  final int correctAnswer; // index of correct option
  final String category; // DSA, OOP, Database, Networking, etc.
  final String difficulty; // Easy, Medium, Hard
  final String? course;
  final String? classLevel;
  final String? subject;
  final String? topic;
  final List<String> tags;
  final String? performanceLevel;
  final bool isWeakAreaFocused;
  final bool isActive;

  Question({
    required this.id,
    required this.text,
    required this.options,
    required this.correctAnswer,
    required this.category,
    required this.difficulty,
    this.course,
    this.classLevel,
    this.subject,
    this.topic,
    this.tags = const <String>[],
    this.performanceLevel,
    this.isWeakAreaFocused = false,
    this.isActive = true,
  });

  bool get isUsable =>
      id.trim().isNotEmpty &&
      text.trim().isNotEmpty &&
      options.length >= 2 &&
      correctAnswer >= 0 &&
      correctAnswer < options.length;

  // Convert to map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'questionId': id,
      'text': text,
      'question': text,
      'options': options,
      'correctAnswer': correctAnswer,
      'correctAnswerIndex': correctAnswer,
      'category': category,
      'difficulty': difficulty,
      'course': course,
      'classLevel': classLevel,
      'subject': subject,
      'topic': topic,
      'tags': tags,
      'performanceLevel': performanceLevel,
      'isWeakAreaFocused': isWeakAreaFocused,
      'isActive': isActive,
    };
  }

  // Create from map (Firestore)
  static Question fromMap(Map<String, dynamic> map) {
    final rawOptions = map['options'];
    final options = rawOptions is Iterable
        ? rawOptions
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toList()
        : const <String>[];
    final correctAnswer =
        (map['correctAnswer'] as num?)?.toInt() ??
        (map['correctAnswerIndex'] as num?)?.toInt() ??
        0;

    return Question(
      id: map['id']?.toString() ?? map['questionId']?.toString() ?? '',
      text: map['text']?.toString() ?? map['question']?.toString() ?? '',
      options: options,
      correctAnswer: correctAnswer,
      category: map['category']?.toString() ?? map['topic']?.toString() ?? '',
      difficulty: map['difficulty']?.toString() ?? 'Medium',
      course: map['course']?.toString(),
      classLevel: map['classLevel']?.toString(),
      subject: map['subject']?.toString(),
      topic: map['topic']?.toString(),
      tags: (map['tags'] as Iterable<dynamic>? ?? const <dynamic>[])
          .map((value) => value.toString().trim())
          .where((value) => value.isNotEmpty)
          .toList(),
      performanceLevel: map['performanceLevel']?.toString(),
      isWeakAreaFocused: map['isWeakAreaFocused'] == true,
      isActive: map['isActive'] != false,
    );
  }

  Question copyWith({
    String? id,
    String? text,
    List<String>? options,
    int? correctAnswer,
    String? category,
    String? difficulty,
    String? course,
    String? classLevel,
    String? subject,
    String? topic,
    List<String>? tags,
    String? performanceLevel,
    bool? isWeakAreaFocused,
    bool? isActive,
  }) {
    return Question(
      id: id ?? this.id,
      text: text ?? this.text,
      options: options ?? this.options,
      correctAnswer: correctAnswer ?? this.correctAnswer,
      category: category ?? this.category,
      difficulty: difficulty ?? this.difficulty,
      course: course ?? this.course,
      classLevel: classLevel ?? this.classLevel,
      subject: subject ?? this.subject,
      topic: topic ?? this.topic,
      tags: tags ?? this.tags,
      performanceLevel: performanceLevel ?? this.performanceLevel,
      isWeakAreaFocused: isWeakAreaFocused ?? this.isWeakAreaFocused,
      isActive: isActive ?? this.isActive,
    );
  }
}
