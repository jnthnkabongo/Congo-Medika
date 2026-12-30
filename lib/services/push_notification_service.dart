import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../firebase_options.dart';
import 'auth_service.dart';

/// Handler exécuté dans un isolate séparé quand un push FCM arrive
/// alors que l'app est en arrière-plan ou tuée. Affiche une
/// notification « appel entrant » ; au tap, l'app s'ouvre et le
/// CallNotificationManager reconnecte le WebSocket — le backend
/// rejoue alors l'événement incomingCall (fenêtre de 90 s).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Firebase déjà initialisé dans cet isolate ou indisponible
  }

  final data = message.data;
  if (data['type'] != 'incoming_call') return;

  final plugin = FlutterLocalNotificationsPlugin();
  const androidSettings =
      AndroidInitializationSettings('@mipmap/launched_icon');
  await plugin.initialize(
    settings: const InitializationSettings(android: androidSettings),
  );

  // Même nom d'affichage que CallNotificationService : backend envoie
  // callerName, sinon on retombe sur l'email.
  final callerName = (data['callerName']?.toString().isNotEmpty ?? false)
      ? data['callerName'].toString()
      : (data['callerEmail']?.toString() ?? 'Inconnu');
  final isVideo = data['callType'] == 'video';

  await plugin.show(
    id: 1001,
    title: isVideo ? 'Appel vidéo entrant' : 'Appel audio entrant',
    body: callerRoleLabel(data, callerName),
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'incoming_calls',
        'Appels entrants',
        channelDescription: 'Notifications pour les appels entrants',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.call,
        fullScreenIntent: true,
        ongoing: true,
        autoCancel: false,
        playSound: false,
        enableVibration: true,
        // Accepter/Refuser ouvre l'app (showsUserInterface) : la réponse
        // est routée vers CallNotificationService.onResponse dans
        // l'isolate principal.
        actions: [
          AndroidNotificationAction(
            'decline',
            'Refuser',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            'accept',
            'Accepter',
            showsUserInterface: true,
          ),
        ],
      ),
    ),
    payload: jsonEncode(data),
  );
}

/// Préfixe « Dr. » quand l'appelant est un médecin.
String callerRoleLabel(Map<String, dynamic> data, String callerName) {
  return data['callerRole'] == 'doctor' ? 'Dr. $callerName' : callerName;
}

/// Gère l'enregistrement du token FCM et la réception des push.
/// Doit être initialisé après le login (token nécessaire pour
/// s'authentifier auprès du backend).
class PushNotificationService {
  static final PushNotificationService _instance =
      PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  static const String _registerUrl =
      '${AppConfig.apiBaseUrl}/api/push/register-token';

  /// Callback invoqué quand un push « appel entrant » arrive au premier
  /// plan : le CallNotificationManager l'utilise pour reconnecter les
  /// sockets (le backend rejoue ensuite incomingCall).
  static Future<void> Function()? onCallPushReceived;

  /// Callback invoqué quand l'utilisateur ouvre l'app en tapant une
  /// notification push (utile sur iOS où c'est le système qui affiche
  /// la notification, et comme filet de sécurité sur Android).
  /// Reçoit les `data` du RemoteMessage.
  static void Function(Map<String, dynamic> data)? onNotificationOpened;

  bool _initialized = false;
  String? _lastRegisteredToken;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;

    // Firebase est normalement déjà initialisé dans main() ; ne pas
    // réinitialiser (initializeApp lèverait duplicate-app).
    if (Firebase.apps.isEmpty) {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } catch (e) {
        // google-services.json absent ou Firebase indisponible :
        // l'app continue de fonctionner sans push.
        debugPrint('[PushNotificationService] Firebase indisponible: $e');
        return;
      }
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final messaging = FirebaseMessaging.instance;

    // iOS : demande la permission (Android 13+ utilise déjà la
    // permission POST_NOTIFICATIONS demandée par CallNotificationService).
    await messaging.requestPermission();

    // Push reçu app au premier plan : connecter les sockets pour que
    // le backend rejoue l'appel entrant.
    FirebaseMessaging.onMessage.listen((message) {
      if (message.data['type'] == 'incoming_call') {
        debugPrint('[PushNotificationService] Push appel entrant (foreground)');
        onCallPushReceived?.call();
      }
    });

    // Tap sur une notification push (app en arrière-plan ou tuée) :
    // sur iOS la notification est affichée par le système, donc ce
    // callback est le seul moyen de savoir que l'utilisateur a ouvert
    // l'app depuis un appel entrant.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('[PushNotificationService] Push ouvert: ${message.data}');
      onNotificationOpened?.call(message.data);
    });

    // Cas où l'app a été lancée par le tap sur la notification.
    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      debugPrint(
        '[PushNotificationService] App lancée via push: ${initialMessage.data}',
      );
      onNotificationOpened?.call(initialMessage.data);
    }

    final token = await messaging.getToken();
    if (token != null) await _registerToken(token);

    messaging.onTokenRefresh.listen((newToken) {
      _registerToken(newToken);
    });

    _initialized = true;
    debugPrint('[PushNotificationService] Initialisé');
  }

  /// Renvoie le token courant au backend. Appelé après chaque
  /// (re)connexion des sockets : couvre le login sans redémarrage
  /// de l'app et les refresh de token FCM.
  Future<void> registerCurrentToken() async {
    if (!_initialized) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _registerToken(token);
    } catch (e) {
      debugPrint('[PushNotificationService] getToken impossible: $e');
    }
  }

  /// Enregistre le token FCM auprès du backend. Silencieux si
  /// l'utilisateur n'est pas connecté (pas de session → pas de push).
  Future<void> _registerToken(String token) async {
    if (token == _lastRegisteredToken) return;

    try {
      final prefs = await AuthService.getDonneesUser(AuthService.userKey);
      if (prefs == null) return;

      final headers = await AuthService.getAuthHeaders();
      if (!headers.containsKey('Authorization')) return;

      final response = await http.post(
        Uri.parse(_registerUrl),
        headers: headers,
        body: jsonEncode({'token': token}),
      );

      if (response.statusCode == 200) {
        _lastRegisteredToken = token;
        debugPrint('[PushNotificationService] Token FCM enregistré');
      } else {
        debugPrint(
          '[PushNotificationService] Enregistrement token refusé: '
          '${response.statusCode} ${response.body}',
        );
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Erreur enregistrement token: $e');
    }
  }
}
