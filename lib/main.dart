import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'intro_screen.dart';
import 'screens/assessment_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/career_insights_screen.dart';
import 'screens/history_screen.dart';
import 'screens/login_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/performance_screen.dart';
import 'screens/prediction_history_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/registration_screen.dart';
import 'screens/report_screen.dart';
import 'screens/semester_selection_screen.dart';
import 'screens/study_resources_screen.dart';
import 'services/app_cache_service.dart';
import 'services/auth_service.dart';
import 'services/notification_center_service.dart';
import 'state/app_connectivity_controller.dart';
import 'state/auth_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/loading.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppCacheService.instance.initialize();

  final options = DefaultFirebaseOptions.currentPlatform;
  if (options.apiKey == 'YOUR_API_KEY') {
    throw Exception(
      'Firebase API key not configured. Run `flutterfire configure` and replace firebase_options.dart with actual values.',
    );
  }

  await Firebase.initializeApp(options: options);
  await AuthService().ensurePersistenceConfigured();
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthController()..init()),
        ChangeNotifierProvider(
          create: (_) => AppConnectivityController()..initialize(),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _notificationInitStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_notificationInitStarted) {
      return;
    }
    _notificationInitStarted = true;
    unawaited(_initializeBackgroundServices());
  }

  Future<void> _initializeBackgroundServices() async {
    await AppCacheService.instance.setLastBootstrapAt(
      DateTime.now().toIso8601String(),
    );
    try {
      await NotificationCenterService.instance.initialize(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootScaffoldMessengerKey,
      );
    } catch (e) {
      debugPrint('Failed to initialize notifications: $e');
      // Notification setup is best-effort and should not block app usage.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SPTS Pro - User Performance Tracker',
      theme: AppTheme.darkTheme(),
      navigatorKey: rootNavigatorKey,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return AppGradientShell(child: child);
      },
      initialRoute: '/gate',
      routes: {
        '/intro': (context) => const IntroScreen(),
        '/signin': (context) => const LoginScreen(),
        '/login': (context) => const LoginScreen(),
        '/login_screen': (context) => const LoginScreen(),
        '/signup': (context) => const RegistrationScreen(),
        '/register': (context) => const RegistrationScreen(),
        '/gate': (context) => const SignInGate(),
        '/dashboard': (context) => const DashboardScreen(),
        '/career-insights': (context) => const CareerInsightsScreen(),
        '/assessment': (context) => const AssessmentScreen(),
        '/profile': (context) => const ProfileScreenSimple(),
        '/history': (context) => const HistoryScreen(),
        '/study-resources': (context) => const StudyResourcesScreen(),
        '/notifications': (context) => const NotificationsScreen(),
        '/prediction-history': (context) => const PredictionHistoryScreen(),
        '/performance': (context) => const PerformanceScreen(),
        '/report': (context) => const ReportScreen(),
        '/semester-selection': (context) => const SemesterSelectionScreen(),
      },
      onUnknownRoute: (_) =>
          MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }
}

class SignInGate extends StatelessWidget {
  const SignInGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: AppLoadingState(
              title: 'Preparing Your App',
              message:
                  'Loading your account, notifications, and saved workspace.',
            ),
          );
        }

        if (snapshot.hasData) {
          return _AuthenticatedLanding(user: snapshot.data!);
        }

        return const IntroScreen();
      },
    );
  }
}

class _AuthenticatedLanding extends StatefulWidget {
  final User user;

  const _AuthenticatedLanding({required this.user});

  @override
  State<_AuthenticatedLanding> createState() => _AuthenticatedLandingState();
}

class _AuthenticatedLandingState extends State<_AuthenticatedLanding> {
  Future<bool>? _completionFuture;

  @override
  void initState() {
    super.initState();
    _completionFuture = context
        .read<AuthController>()
        .hasCompletedQuestionSeries();
  }

  @override
  void didUpdateWidget(covariant _AuthenticatedLanding oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _completionFuture = context
          .read<AuthController>()
          .hasCompletedQuestionSeries();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _completionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: AppLoadingState(
              title: 'Loading Your Workspace',
              message:
                  'Checking your assessment status and preparing the right landing screen.',
            ),
          );
        }

        final hasCompletedInitialAssessment = snapshot.data ?? false;
        if (hasCompletedInitialAssessment) {
          return const DashboardScreen();
        }
        return const AssessmentScreen.initial();
      },
    );
  }
}
