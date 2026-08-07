# spt

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

---

## Firebase Setup

This app relies on Firebase Authentication and Firestore. Before running:

1. Install the Firebase CLI (`npm install -g firebase-tools`).
2. Run `flutterfire configure` in the project root and follow the prompts.
   This will generate a valid `lib/firebase_options.dart`; the placeholder
   file currently included will throw an exception on startup.
3. Ensure you have a Firebase project and add the platforms you intend to use.

## Firestore Security Rules

The current schema stores academic prediction data under each authenticated
user document:

- `users/{userId}`
- `users/{userId}/academic_progress/{semesterId}`

- `users/{userId}/prediction_history/{historyId}`
- `users/{userId}/notifications/{notificationId}`

Assessment data remains user-owned through `uid` checks in:

- `assessment_results`
- `assessments`

Deploy the rules with:

```bash
firebase deploy --only firestore:rules
```

Updating the rules ensures data isolation between users and aligns with the
app's security model.

