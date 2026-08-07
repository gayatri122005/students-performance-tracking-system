# SPTS System Specification

This project uses Firebase Authentication and Firestore for a user-scoped self-performance analysis system.

## Firestore structure

### Root collection: `users`
Document ID: authenticated `userId`

Each user document stores profile and lightweight app state such as:
- `firstName`, `middleName`, `lastName`
- `email`, `mobile`
- `course`
- `classLevel`
- `academicRecords.ssc.percentage`
- `academicRecords.hsc.percentage`
- `academicContext`
- `currentSelection`

`currentSelection` is the live academic scope used across the app:
- `course`
- `selectedClass`
- `selectedSemester`
- `subjects`
- `semesterId`

Registration no longer captures class level. The active class level is selected from the dashboard sidebar and synced back into the user profile document.

### Subcollection: `users/{userId}/academic_progress`
One document per semester:
- `FY_Sem1`
- `FY_Sem2`
- `SY_Sem3`
- `SY_Sem4`
- `TY_Sem5`
- `TY_Sem6`

Each semester document stores:
- `selected_class`
- `selected_semester`
- `classLevel`
- `semester`
- `subjects`
- `step1_completed`
- `step2_completed`
- `classTestCompleted`
- `finalMarksCompleted`
- `allow_direct_step2`
- `status`
- `step1_data`
- `step2_data`

`step1_data` and `step2_data` contain:
- `subject_marks`
- `percentages`
- `subject_risk`
- `performance`
- `prediction_result`
- `kt_risk_status`
- `suggestions`
- `timestamp`

### Subcollection: `users/{userId}/prediction_history`
Lightweight sidebar/history records:
- `semesterId`
- `classLevel`
- `semester`
- `predictionType`
- `result`
- `timestamp`

### Subcollection: `users/{userId}/notifications`
Simple generated notification records:
- `semesterId`
- `classLevel`
- `semester`
- `step`
- `title`
- `message`
- `type`
- `createdAt`

### Subcollection: `users/{userId}/results`
Assessment result snapshots used by dashboard/history:
- `assessmentId`
- `classLevel`
- `semesterId`
- `performanceLevel`
- `timestamp`

### Subcollection: `users/{userId}/user_assessments`
Assessment-attempt support records used for recommendation generation:
- `assessmentId`
- `course`
- `classLevel`
- `semesterId`
- `assessmentType`
- `questionsAttempted`
- `percentageScore`
- `performanceLevel`
- `timestamp`

### Subcollection: `users/{userId}/user_attempts`
Attempt history used to avoid repeating recommended-assessment questions:
- `assessmentId`
- `assessmentType`
- `recommendationType`
- `course`
- `classLevel`
- `semesterId`
- `questionsAttempted`
- `questionCount`
- `timestamp`

### Subcollection: `users/{userId}/recommended_assessments`
Generated recommended-assessment sets stored for uniqueness and auditability:
- `recommendedAssessmentId`
- `type`
- `course`
- `classLevel`
- `questions`
- `questionCount`
- `focusAreas`
- `preferredSubjects`
- `preferredDifficulties`
- `createdAt`

### Subcollection: `users/{userId}/user_performance`
Subject-wise rolling performance summaries derived from completed assessments:
- `subjectId`
- `subject`
- `course`
- `classLevel`
- `score`
- `latestScore`
- `performanceLevel`
- `assessmentCount`
- `correctAnswers`
- `totalQuestionsAnswered`
- `recentTopics`
- `lastAssessmentId`
- `updatedAt`

### Subcollection: `users/{userId}/predictions`
User-scoped prediction records:
- `predictionId`
- `userId`
- `classLevel`
- `semester`
- `semesterId`
- `predictionType`
- `classTestCompleted`
- `finalMarksCompleted`
- `predictedPercentage`
- `predictionBand`

### Subcollection: `users/{userId}/career_insights`
Performance-driven career guidance snapshots:
- `selectedCareerFieldId`
- `selectedCareerField`
- `classLevel`
- `semester`
- `recommendations`
- `strongAreas`
- `weakAreas`
- `interestSignals`
- `skillInsights`
- `growthPoints`

### Root collection: `career_insights`
Mirrors user-scoped career insight records for owner-scoped queries and shared analytics workflows.

### Root collection: `user_assessments`
Owner-scoped mirror of `users/{userId}/user_assessments` to support recommendation workflows and attempted-question filtering.

### Root collection: `user_performance`
Owner-scoped mirror of `users/{userId}/user_performance` used for performance-based question generation and lightweight analytics queries.

### Root collection: `user_attempts`
Owner-scoped mirror of `users/{userId}/user_attempts` used to exclude already-attempted question IDs from future recommended assessments.

### Root collection: `recommended_assessments`
Owner-scoped mirror of generated recommended-assessment sets. Each document stores:
- `userId`
- `questions`
- `type`
- `createdAt`

### Root collection: `assessment_questions`
Structured assessment bank used by the adaptive recommendation flow.

Each question document should include:
- `questionId`
- `course`
- `classLevel`
- `subject`
- `topic`
- `difficulty`
- `question`
- `options`
- `correctAnswer`
- `tags`
- `performanceLevel`
- `isWeakAreaFocused`

## Validation rules

- SY can be selected only after FY semester predictions are completed.
- TY can be selected only after FY and SY semester predictions are completed.
- Semester 2 requires Semester 1 completion.
- Semester 4 requires Semester 3 completion.
- Semester 6 requires Semester 5 completion.
- Step 1 cannot be submitted twice for the same semester.
- Step 2 requires Step 1 unless direct Step 2 is explicitly allowed.
- Finalized semester predictions are locked to prevent duplicate submissions and accidental overwrites.
- Dashboard-selected `currentSelection.selectedClass` is the app-wide class-level filter.
- Career insights are saved per user and class scope so the selected career path matches the active performance context.

## Prediction flow

### Step 1
- User enters obtained and total marks subject-wise.
- App calculates percentages, subject risk, GPA estimate, and suggestions.
- Data is saved into the semester document under `step1_data`.

### Step 2
- User enters final semester marks manually.
- App calculates final performance and prediction outcome.
- Data is saved into the same semester document under `step2_data`.

## Notes

- Marksheet upload and marksheet verification are removed from the semester prediction flow.
- Firestore writes are done with merge/update-style operations to avoid overwriting existing semester progress.
- Assessment result and prediction reads now prefer user-scoped documents under `users/{userId}` to avoid permission mismatches and redundant global writes.
- Recommended assessments use recent attempts, generated recommendation sets, subject-level performance summaries, and academic progress to generate a 60% weak-area, 20% average-area, and 20% strong-area mix while avoiding repeated question IDs whenever possible.
- Recommended assessments intentionally exclude the one-time basic assessment question pool and prefer medium/hard Firestore-backed questions tagged for weak-area recovery or revision.
- Reference catalog collections such as `courses`, `class_levels`, and `subjects` are treated as authenticated read-only data.
