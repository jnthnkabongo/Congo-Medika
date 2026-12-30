import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import '../services/websocket_service.dart';
import '../services/auth_service.dart';
import '../services/call_sound_service.dart';
import '../services/call_notification_service.dart';
import '../services/push_notification_service.dart';
import '../services/teleconsultations_service.dart';
import '../pages/appel_en_cours.dart';
import '../pages/chats.dart';
import '../main.dart'; // Import pour navigatorKey

class CallNotificationManager extends StatefulWidget {
  final Widget child;
  const CallNotificationManager({super.key, required this.child});

  /// Callback invoqué juste après une authentification réussie pour
  /// connecter les sockets immédiatement, sans attendre le poll.
  static Future<void> Function()? onSessionReady;

  @override
  State<CallNotificationManager> createState() =>
      _CallNotificationManagerState();
}

class _CallNotificationManagerState extends State<CallNotificationManager>
    with WidgetsBindingObserver {
  final WebSocketService _webSocketService = WebSocketService();
  Map<String, dynamic>? _incomingCallData;
  bool _dialogVisible = false;
  bool _callActionInProgress = false;
  bool _listenersAttached = false;
  Timer? _connectTimer;
  StreamSubscription? _messageSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CallNotificationManager.onSessionReady = _connectIfNeeded;
    PushNotificationService.onCallPushReceived = _connectIfNeeded;
    PushNotificationService.onNotificationOpened =
        _handlePushNotificationOpened;
    _initLocalNotifications();
    // Initialise Firebase Messaging (no-op propre si Firebase
    // n'est pas configuré sur l'appareil).
    PushNotificationService().init();
    _checkAuthAndInitialize();
  }

  Future<void> _initLocalNotifications() async {
    // Assigner le callback AVANT initialize() : quand l'app est relancée
    // par une action de notification (app tuée), la réponse peut être
    // délivrée pendant initialize() — sans callback elle serait perdue.
    CallNotificationService().onResponse = _handleNotificationResponse;
    await CallNotificationService().initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // À la reprise (ex. retour de l'app email après récupération du
    // code de connexion), les sockets ont pu tomber en arrière-plan :
    // tenter une reconnexion immédiate.
    if (state == AppLifecycleState.resumed) {
      _connectIfNeeded();
      // Si un appel attend toujours, afficher la boîte de dialogue
      if (_incomingCallData != null && !_callActionInProgress) {
        _showCallNotification();
      }
    }
  }

  void _handleNotificationResponse(NotificationResponse response) {
    Map<String, dynamic>? payloadData;
    if (response.payload != null) {
      try {
        payloadData = Map<String, dynamic>.from(jsonDecode(response.payload!));
      } catch (e) {
        debugPrint(
          '[CallNotificationManager] Payload notification invalide: $e',
        );
      }
    }

    // Notification de message : ouvrir directement la conversation
    if (payloadData?['type'] == 'message') {
      _openMessageChat(payloadData!);
      return;
    }

    _incomingCallData = payloadData;

    switch (response.actionId) {
      case 'accept':
        _acceptCall();
        break;
      case 'decline':
        _rejectCall();
        break;
      default:
        // Tap sur la notification : ouvrir l'app et afficher le dialogue
        _showCallNotification();
    }
  }

  Future<void> _checkAuthAndInitialize() async {
    // Poll permanent : bon marché quand tout est connecté (deux
    // lectures de bool), et resynchronise les sockets dès qu'ils
    // tombent — y compris après une longue session où le token a
    // expiré et où Socket.IO ne peut plus se reconnecter seul.
    _connectTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _connectIfNeeded();
    });
  }

  /// Vérifie l'état des sockets et tente (re)connexion si besoin.
  /// Ne fait aucune I/O quand WebRTC + messages sont connectés.
  Future<void> _connectIfNeeded() async {
    if (!mounted) return;

    if (_webSocketService.isWebRTCConnected &&
        _webSocketService.isConnected) {
      return;
    }

    final accessToken = await AuthService.getToken();
    if (accessToken == null || !mounted) return;

    if (_isTokenExpired(accessToken)) {
      debugPrint(
        '[CallNotificationManager] Token expiré, tentative de reconnexion...',
      );
      await _webSocketService.disconnectWebRTC();
      await Future.delayed(const Duration(seconds: 1));
      return;
    }

    await _initializeCallListener();
  }

  bool _isTokenExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return true;

      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );

      final exp = payload['exp'];
      if (exp == null) return true;

      final expDate = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
      final now = DateTime.now();

      return expDate.isBefore(now);
    } catch (e) {
      debugPrint('[CallNotificationManager] Erreur vérification token: $e');
      return true;
    }
  }

  Future<void> _initializeCallListener() async {
    try {
      debugPrint('[CallNotificationManager] Début initialisation');

      final accessToken = await AuthService.getToken();
      if (accessToken == null) {
        debugPrint('[CallNotificationManager] ERREUR: Token JWT null');
        return;
      }

      // Socket WebRTC (appels) : un échec ne doit pas empêcher la
      // connexion du socket messages (chat/notifications).
      if (!_webSocketService.isWebRTCConnected) {
        try {
          await _webSocketService.connectWebRTC(accessToken);
          debugPrint('[CallNotificationManager] WebSocket WebRTC connecté');
        } catch (e) {
          debugPrint(
            '[CallNotificationManager] ERREUR connexion WebRTC: $e',
          );
        }
      }

      // Socket messages : maintenu connecté en permanence pour que les
      // notifications de messagerie fonctionnent hors de la page Chats.
      // connect() est idempotent : ne recrée pas le socket s'il est déjà up.
      if (!_webSocketService.isConnected) {
        try {
          await _webSocketService.connect(accessToken);
        } catch (e) {
          debugPrint(
            '[CallNotificationManager] ERREUR connexion messages: $e',
          );
        }
      }

      // Enregistrer le token FCM auprès du backend (idempotent) :
      // permet au serveur d'envoyer un push quand l'app est fermée.
      PushNotificationService().registerCurrentToken();

      // Les listeners sur les streams ne sont attachés qu'une fois :
      // les souscriptions multiples empileraient les dialogues.
      if (_listenersAttached) return;
      _listenersAttached = true;

      _webSocketService.onIncomingCall.listen((data) {
        // L'utilisateur a déjà accepté/refusé via la notification
        // pendant que le socket se reconnectait : le backend rejoue
        // incomingCall à la connexion, il ne faut pas réafficher le
        // dialogue par-dessus l'écran d'appel.
        if (_callActionInProgress || _dialogVisible) return;
        debugPrint('[CallNotificationManager] Appel entrant reçu: $data');
        CallSoundService().startRinging();

        final callData = Map<String, dynamic>.from(data);
        final isForeground =
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

        if (isForeground) {
          if (mounted) {
            setState(() {
              _incomingCallData = callData;
            });
            _showCallNotification();
          }
        } else {
          // App en arrière-plan : notification système avec actions
          _incomingCallData = callData;
          CallNotificationService().showIncomingCall(
            callerName: _getCallerName(),
            callType: callData['callType'] as String? ?? 'audio',
            callData: callData,
          );
        }
      });

      _webSocketService.onError.listen((error) {
        debugPrint('[CallNotificationManager] ERREUR WebSocket: $error');
      });

      // Rappel automatique : la cible d'un appel manqué vient de se connecter
      _webSocketService.onTargetOnline.listen((data) {
        debugPrint(
          '[CallNotificationManager] Cible de nouveau en ligne: $data',
        );
        _showTargetOnlineDialog(data);
      });

      // Si l'appelant raccroche pendant que la boîte de dialogue/notification sonne
      _webSocketService.onCallEnded.listen((data) {
        if (_incomingCallData != null) {
          debugPrint('[CallNotificationManager] Appel terminé par l\'appelant');
          CallSoundService().stopRinging();
          CallNotificationService().cancelIncomingCall();
          if (_dialogVisible) {
            navigatorKey.currentState?.pop();
          }
          setState(() {
            _incomingCallData = null;
          });
        }
      });

      _messageSubscription = _webSocketService.onMessage.listen((message) {
        _handleIncomingMessage(message);
      });

      debugPrint('[CallNotificationManager] Initialisation terminée');
    } catch (e, stackTrace) {
      debugPrint('[CallNotificationManager] ERREUR: $e');
      debugPrint('[CallNotificationManager] Stack trace: $stackTrace');
    }
  }

  void _showCallNotification() {
    if (_incomingCallData == null || _dialogVisible) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = navigatorKey.currentContext;
      if (context == null) {
        debugPrint(
          '[CallNotificationManager] ERREUR: navigatorKey.currentContext est null',
        );
        return;
      }

      _dialogVisible = true;
      CallNotificationService().cancelIncomingCall();

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return _IncomingCallDialog(
            callerName: _getCallerName(),
            callType: _incomingCallData!['callType'] as String? ?? 'audio',
            onAccept: () {
              Navigator.of(dialogContext).pop();
              _acceptCall();
            },
            onReject: () {
              Navigator.of(dialogContext).pop();
              _rejectCall();
            },
          );
        },
      ).then((_) {
        _dialogVisible = false;
      });
    });
  }

  /// Affiche une notification locale quand un message arrive alors que
  /// l'application est en arrière-plan. En avant-plan, l'utilisateur voit
  /// directement l'interface (évite le spam si le chat est ouvert).
  Future<void> _handleIncomingMessage(Map<String, dynamic> message) async {
    try {
      debugPrint(
        '[CallNotificationManager] Message reçu: senderId=${message['senderId']}, '
        'type=${message['type']}, lifecycle=${WidgetsBinding.instance.lifecycleState}',
      );

      // Ignorer les messages envoyés par soi-même
      final userData = await AuthService.getDonneesUser(AuthService.userKey);
      final myId = userData?['id']?.toString();
      if (myId != null && message['senderId']?.toString() == myId) {
        debugPrint('[CallNotificationManager] Message ignoré (envoyé par soi)');
        return;
      }

      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle == AppLifecycleState.resumed) {
        debugPrint(
          '[CallNotificationManager] Message ignoré (app au premier plan)',
        );
        return;
      }

      final isAudio = message['type'] == 'audio';
      CallNotificationService().showMessage(
        title: isAudio ? 'Message audio' : 'Nouveau message',
        body: isAudio
            ? 'Message vocal'
            : (message['content']?.toString() ?? ''),
        payload: {
          'roomId': message['roomId'],
          'teleconsultationId': message['teleconsultationId'],
          'senderType': message['senderType'],
          'senderId': message['senderId'],
        },
      );
    } catch (e) {
      debugPrint('[CallNotificationManager] Erreur notification message: $e');
    }
  }

  /// Ouvre la conversation correspondant à la notification tapée.
  /// Récupère la téléconsultation pour obtenir les noms/ids du médecin.
  Future<void> _openMessageChat(Map<String, dynamic> payload) async {
    final roomId = payload['roomId']?.toString();
    final teleconsultationId = payload['teleconsultationId']?.toString();
    if (roomId == null || teleconsultationId == null) return;

    var doctorName = 'Médecin';
    int? doctorId;
    int? patientId;
    try {
      final tc = await TeleconsultationsService.getTeleconsultationById(
        teleconsultationId,
      );
      // Garde d'accès : ne pas ouvrir une conversation qui n'appartient
      // pas à l'utilisateur (sinon les envois seront refusés côté WS).
      final user = await AuthService.getDonneesUser(AuthService.userKey);
      final myId = int.tryParse((user?['id'] ?? user?['sub'] ?? '').toString());
      final myRole = user?['role']?.toString();
      final tcPatientId = int.tryParse(tc['patientId']?.toString() ?? '');
      final tcDoctorId = int.tryParse(tc['doctorId']?.toString() ?? '');
      final isMember =
          (myRole == 'patient' && tcPatientId == myId) ||
          (myRole == 'doctor' && tcDoctorId == myId);
      if (!isMember) {
        debugPrint(
          '[CallNotificationManager] Notification message ignorée : '
          'roomId=$roomId n\'appartient pas à user=$myId ($myRole)',
        );
        return;
      }

      final firstName = tc['doctor']?['firstName']?.toString() ?? '';
      final lastName = tc['doctor']?['lastName']?.toString() ?? '';
      final fullName = '$firstName $lastName'.trim();
      if (fullName.isNotEmpty) doctorName = 'Dr. $fullName';
      doctorId = tcDoctorId;
      patientId = tcPatientId;
    } catch (e) {
      debugPrint(
        '[CallNotificationManager] Téléconsultation introuvable pour notification: $e',
      );
      return;
    }

    navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (context) => Chats(
          roomId: roomId,
          teleconsultationId: teleconsultationId,
          doctorName: doctorName,
          doctorId: doctorId,
          patientId: patientId,
        ),
      ),
    );
  }

  /// La cible d'un appel manqué (médecin/patient hors ligne) vient de se
  /// connecter : proposer de relancer l'appel immédiatement.
  void _showTargetOnlineDialog(Map<String, dynamic> data) {
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final targetName = (data['targetName']?.toString().isNotEmpty ?? false)
        ? data['targetName'].toString()
        : 'Votre correspondant';
    final isDoctor = data['targetUserRole'] == 'doctor';
    final displayName = isDoctor ? 'Dr. $targetName' : targetName;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Correspondant en ligne'),
          content: Text('$displayName est maintenant en ligne.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Plus tard'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                navigatorKey.currentState?.push(
                  MaterialPageRoute(
                    builder: (context) => AppelEnCours(
                      teleconsultationId: data['teleconsultationId']
                          ?.toString(),
                      targetUserId: data['targetUserId']?.toString(),
                      targetUserRole: data['targetUserRole']?.toString(),
                      isCaller: true,
                      callType: data['callType']?.toString() ?? 'audio',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.call, size: 18),
              label: const Text('Appeler'),
            ),
          ],
        );
      },
    );
  }

  /// L'utilisateur a ouvert l'app en tapant une notification push FCM
  /// (chemin iOS, ou filet de sécurité Android). On mémorise les
  /// données de l'appel et on force la reconnexion des sockets : le
  /// backend rejoue alors incomingCall si l'appel est encore valide.
  void _handlePushNotificationOpened(Map<String, dynamic> data) {
    if (data['type'] != 'incoming_call' || !mounted) return;

    _incomingCallData = Map<String, dynamic>.from(data);
    CallSoundService().startRinging();
    CallNotificationService().cancelIncomingCall();
    _connectIfNeeded();

    // La sonnerie démarre dès la connexion socket (incomingCall rejoué)
    // ou immédiatement si l'appel est déjà connu.
    _showCallNotification();
  }

  String _getCallerName() {
    if (_incomingCallData == null) return 'Inconnu';

    final callerRole = _incomingCallData!['callerRole'];
    // Le push FCM envoie callerName ; le WebSocket n'envoie que l'email.
    final callerName = _incomingCallData!['callerName']?.toString();
    if (callerName != null && callerName.isNotEmpty) {
      return callerRole == 'doctor' ? 'Dr. $callerName' : callerName;
    }

    final callerEmail = _incomingCallData!['callerEmail'];
    if (callerEmail == null) return 'Inconnu';

    if (callerRole == 'doctor') {
      return 'Dr. $callerEmail';
    } else {
      return callerEmail;
    }
  }

  void _acceptCall() async {
    if (_incomingCallData == null) return;

    _callActionInProgress = true;
    CallSoundService().stopRinging();
    CallNotificationService().cancelIncomingCall();

    final callerId = _incomingCallData!['callerId'];
    final teleconsultationId = _incomingCallData!['teleconsultationId'];
    final callType = _incomingCallData!['callType'];
    final callerRole = _incomingCallData!['callerRole'];

    if (!_webSocketService.isWebRTCConnected) {
      debugPrint(
        '[CallNotificationManager] WebSocket non connecté, attente...',
      );
      int attempts = 0;
      while (!_webSocketService.isWebRTCConnected && attempts < 50) {
        await Future.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
      if (!_webSocketService.isWebRTCConnected) {
        debugPrint(
          '[CallNotificationManager] ERREUR: WebSocket toujours non connecté',
        );
        if (mounted) {
          setState(() {
            _incomingCallData = null;
          });
        }
        _callActionInProgress = false;
        return;
      }
    }

    _webSocketService.acceptCall(
      callerId: callerId,
      teleconsultationId: teleconsultationId,
    );

    await Future.delayed(const Duration(milliseconds: 500));

    navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (context) => AppelEnCours(
          teleconsultationId: teleconsultationId,
          targetUserId: callerId,
          targetUserRole: callerRole,
          isCaller: false,
          callType: callType?.toString() ?? 'audio',
        ),
      ),
    );

    setState(() {
      _incomingCallData = null;
    });
    _callActionInProgress = false;
  }

  void _rejectCall() async {
    if (_incomingCallData == null) return;

    _callActionInProgress = true;
    CallSoundService().stopRinging();
    CallNotificationService().cancelIncomingCall();

    final callerId = _incomingCallData!['callerId'];
    final teleconsultationId = _incomingCallData!['teleconsultationId'];

    // Comme _acceptCall : le WebSocket est souvent déconnecté quand
    // l'app était en arrière-plan. Attendre sa reconnexion avant
    // d'envoyer le refus, sinon rejectCall échoue silencieusement.
    if (!_webSocketService.isWebRTCConnected) {
      debugPrint(
        '[CallNotificationManager] WebSocket non connecté, attente avant refus...',
      );
      int attempts = 0;
      while (!_webSocketService.isWebRTCConnected && attempts < 50) {
        await Future.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
      if (!_webSocketService.isWebRTCConnected) {
        debugPrint(
          '[CallNotificationManager] ERREUR: WebSocket toujours non connecté, refus impossible',
        );
        if (mounted) {
          setState(() {
            _incomingCallData = null;
          });
        }
        _callActionInProgress = false;
        return;
      }
    }

    try {
      _webSocketService.rejectCall(
        callerId: callerId,
        teleconsultationId: teleconsultationId,
      );
      debugPrint('[CallNotificationManager] Appel refusé');
    } catch (e) {
      debugPrint('[CallNotificationManager] ERREUR refus appel: $e');
    }

    setState(() {
      _incomingCallData = null;
    });
    _callActionInProgress = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectTimer?.cancel();
    if (CallNotificationManager.onSessionReady == _connectIfNeeded) {
      CallNotificationManager.onSessionReady = null;
    }
    if (PushNotificationService.onCallPushReceived == _connectIfNeeded) {
      PushNotificationService.onCallPushReceived = null;
    }
    if (PushNotificationService.onNotificationOpened ==
        _handlePushNotificationOpened) {
      PushNotificationService.onNotificationOpened = null;
    }
    _messageSubscription?.cancel();
    CallSoundService().stopRinging();
    CallNotificationService().cancelIncomingCall();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class _IncomingCallDialog extends StatelessWidget {
  final String callerName;
  final String callType;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _IncomingCallDialog({
    required this.callerName,
    required this.callType,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final isVideo = callType == 'video';

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.ring_volume, size: 56, color: Color(0xFF8D3188)),
            const SizedBox(height: 16),
            const Text(
              'Appel entrant',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              callerName,
              style: const TextStyle(fontSize: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              isVideo ? 'Appel vidéo' : 'Appel audio',
              style: TextStyle(color: Colors.grey[600]),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _CallButton(
                  icon: Icons.call_end,
                  label: 'Refuser',
                  color: Colors.red,
                  onPressed: onReject,
                ),
                _CallButton(
                  icon: isVideo ? Icons.videocam : Icons.call,
                  label: 'Accepter',
                  color: const Color(0xFF8D3188),
                  onPressed: onAccept,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CallButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _CallButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IconButton.filled(
          onPressed: onPressed,
          iconSize: 32,
          style: IconButton.styleFrom(backgroundColor: color),
          icon: Icon(icon, color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
