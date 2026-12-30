import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:frontend/auth/login.dart';
import 'package:frontend/auth/onboarding.dart';
import 'package:frontend/firebase_options.dart';
import 'package:frontend/services/push_notification_service.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/call_notification_manager.dart';
import 'package:frontend/widgets/biometric_gate.dart';
import 'package:frontend/services/http_interceptor.dart';

// GlobalKey pour le Navigator global
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Configurer le callback pour la redirection en cas d'expiration du token
  onAuthExpired = () {
    final context = navigatorKey.currentContext;
    if (context != null) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const Onboarding()),
        (route) => false,
      );
    }
  };

  // Firebase + handler FCM en arrière-plan : à enregistrer AVANT runApp.
  // Quand l'app est tuée, le système lance un isolate headless qui exécute
  // main() — un enregistrement tardif (dans initState) peut faire perdre
  // le push « appel entrant ».
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    FirebaseMessaging.onBackgroundMessage(
      firebaseMessagingBackgroundHandler,
    );
  } catch (e) {
    debugPrint('[main] Firebase indisponible, push désactivés: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool? _onboardingCompleted;

  @override
  void initState() {
    super.initState();
    _checkOnboarding();
  }

  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _onboardingCompleted = prefs.getBool('onboarding_completed') ?? false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CongoMedika',
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      home: _onboardingCompleted == null
          ? const Scaffold(
              backgroundColor: Colors.white,
              body: Center(
                child: CircularProgressIndicator(
                  color: Color(0xFF8D3188),
                ),
              ),
            )
          : _onboardingCompleted!
              ? const Login()
              : const Onboarding(),
      builder: (context, child) => CallNotificationManager(
        child: BiometricGate(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
