import 'dart:convert';
import '../config/app_config.dart';
import 'package:http/http.dart' as http;
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/http_interceptor.dart';

/// Paiement des rendez-vous via SasPay (checkout hébergé).
class PaymentsService {
  static String get baseUrl {
    return '${AppConfig.apiBaseUrl}/api/payments';
  }

  /// Crée le rendez-vous (non payé) + une session de paiement SasPay.
  /// Retourne { paymentUuid, appointmentId, checkoutUrl, amount, currency }.
  static Future<Map<String, dynamic>> initiateAppointmentPayment({
    required int doctorId,
    required String appointmentDate,
    required String startTime,
    required String endTime,
    String? reason,
  }) async {
    try {
      final response = await HttpInterceptor.post(
        Uri.parse('$baseUrl/initiate-appointment-payment'),
        body: jsonEncode({
          'doctorId': doctorId,
          'appointmentDate': appointmentDate,
          'startTime': startTime,
          'endTime': endTime,
          'reason': reason,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201 || response.statusCode == 200) {
        return Map<String, dynamic>.from(data);
      } else {
        throw Exception(
          data['message'] ?? 'Erreur lors de l\'initiation du paiement',
        );
      }
    } catch (e) {
      throw Exception('Erreur de connexion: $e');
    }
  }

  /// Reprend le paiement d'un rendez-vous impayé existant.
  /// Retourne la même structure que initiateAppointmentPayment.
  static Future<Map<String, dynamic>> retryAppointmentPayment(
    String appointmentId,
  ) async {
    try {
      final response = await HttpInterceptor.post(
        Uri.parse('$baseUrl/appointments/$appointmentId/retry-payment'),
        body: jsonEncode({}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201 || response.statusCode == 200) {
        return Map<String, dynamic>.from(data);
      } else {
        throw Exception(
          data['message'] ?? 'Erreur lors de la reprise du paiement',
        );
      }
    } catch (e) {
      throw Exception('Erreur de connexion: $e');
    }
  }

  /// Statut d'un paiement. Interroge aussi SasPay côté backend
  /// (filet de sécurité si le webhook n'arrive pas).
  static Future<Map<String, dynamic>> getPaymentStatus(String uuid) async {
    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/$uuid/status'),
        headers: headers,
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(data);
      } else {
        throw Exception(
          data['message'] ?? 'Erreur lors de la vérification du paiement',
        );
      }
    } catch (e) {
      throw Exception('Erreur de connexion: $e');
    }
  }
}
