class AssessmentDefaults {
  static const int minimumQuestionCount = 5;
  static const int defaultQuestionCount = 10;
  static const int shortQuestionCount = 8;
  static const int mediumQuestionCount = 9;
  static const int extendedQuestionCount = 12;
  static const int initialQuestionCount = 15;

  static const String basicDifficulty = 'Basic';
  static const List<String> baselineDifficulties = <String>['Easy', 'Medium'];
  static const List<String> stretchDifficulties = <String>['Medium', 'Hard'];
  static const List<String> initialAssessmentDifficulties = <String>[
    basicDifficulty,
  ];

  static bool isBasicDifficulty(String? difficulty) {
    return difficulty?.trim().toLowerCase() ==
        basicDifficulty.toLowerCase();
  }
}
