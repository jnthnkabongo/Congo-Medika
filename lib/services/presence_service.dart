import 'dart:convert';
import '../config/app_config.dart';
import 'package:http/http.dart' as http;
import 'package:frontend/services/auth_service.dart';

/// Interroge le backend pour savoir quels utilisateurs sont connectés
/// au namespace WebRTC (badge "en ligne").
class PresenceService {
  static String get _baseUrl => '${AppConfig.apiBaseUrl}/api/presence';

  /// Retourne l'ensemble des userIds actuellement en ligne.
  /// En cas d'erreur, retourne un ensemble vide (le badge ne s'affiche pas).
  static Future<Set<String>> getOnlineIds(List<String> userIds) async {
    if (userIds.isEmpty) return {};
    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http.get(
        Uri.parse('$_baseUrl?userIds=${userIds.join(',')}'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final online = (data['online'] as List? ?? [])
            .map((e) => e.toString())
            .toSet();
        return online;
      }
    } catch (e) {
      // Silencieux : la présence est indicative, pas critique
    }
    return {};
  }
}
