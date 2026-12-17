import 'package:flutter/material.dart';
import '../services/appointments_service.dart';
import '../services/doctors_service.dart';
import '../services/payments_service.dart';
import '../services/auth_service.dart';
import 'payment_webview.dart';
import 'calendrier.dart';
import '../theme/app_theme.dart';

class AppointmentForm extends StatefulWidget {
  final Map<String, dynamic>? appointment;
  final bool? isBottomSheet;

  const AppointmentForm({super.key, this.appointment, this.isBottomSheet});

  @override
  State<AppointmentForm> createState() => _AppointmentFormState();
}

class _AppointmentFormState extends State<AppointmentForm> {
  final _formKey = GlobalKey<FormState>();
  final _appointmentDateController = TextEditingController();
  final _startTimeController = TextEditingController();
  final _endTimeController = TextEditingController();
  final _reasonController = TextEditingController();
  final _statusController = TextEditingController();

  bool _isLoading = false;
  bool _isLoadingDoctors = false;
  String? _error;
  String? _doctorsError;
  String? _selectedDoctorId;
  List<Map<String, dynamic>> _doctors = [];
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _isEditing = widget.appointment != null;
    if (_isEditing) {
      _populateForm();
    } else {
      _loadDoctors();
      // Date par défaut : aujourd'hui
      final now = DateTime.now();
      _appointmentDateController.text =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      _startTimeController.text = '09:00';
      _endTimeController.text = '09:15';
    }
  }

  /// Calcule l'heure de fin = heure de début + 15 minutes (format HH:mm).
  String _computeEndTime(String startTime) {
    try {
      final parts = startTime.split(':');
      final start = DateTime(
        2000,
        1,
        1,
        int.parse(parts[0]),
        int.parse(parts[1]),
      );
      final end = start.add(const Duration(minutes: 15));
      return '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return startTime;
    }
  }

  void _populateForm() {
    final appointment = widget.appointment!;

    // Formater la date
    final appointmentDate = appointment['appointmentDate'];
    if (appointmentDate is String) {
      _appointmentDateController.text = appointmentDate.split('T')[0];
    } else if (appointmentDate is DateTime) {
      _appointmentDateController.text =
          '${appointmentDate.year}-${appointmentDate.month.toString().padLeft(2, '0')}-${appointmentDate.day.toString().padLeft(2, '0')}';
    }

    // Formater les heures
    final startTime = appointment['startTime'];
    if (startTime is String) {
      _startTimeController.text = startTime.contains('T')
          ? startTime.split('T')[1].substring(0, 5)
          : startTime.length >= 5
          ? startTime.substring(0, 5)
          : startTime;
    } else if (startTime is DateTime) {
      _startTimeController.text =
          '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
    }

    final endTime = appointment['endTime'];
    if (endTime is String) {
      _endTimeController.text = endTime.contains('T')
          ? endTime.split('T')[1].substring(0, 5)
          : endTime.length >= 5
          ? endTime.substring(0, 5)
          : endTime;
    } else if (endTime is DateTime) {
      _endTimeController.text =
          '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}';
    }

    // Pas d'heure de fin en base → début + 15 min
    if (_endTimeController.text.isEmpty &&
        _startTimeController.text.isNotEmpty) {
      _endTimeController.text = _computeEndTime(_startTimeController.text);
    }

    _reasonController.text = appointment['reason'] ?? '';
    _statusController.text = appointment['status'] ?? 'pending';
  }

  Future<void> _loadDoctors() async {
    setState(() {
      _isLoadingDoctors = true;
      _doctorsError = null;
    });

    try {
      final doctors = await DoctorsService.getDoctors();
      if (!mounted) return;
      setState(() {
        _doctors = doctors;
        _isLoadingDoctors = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _doctorsError = e.toString();
        _isLoadingDoctors = false;
      });
    }
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _appointmentDateController.text.isNotEmpty
          ? DateTime.parse(_appointmentDateController.text)
          : DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              surface: Colors.white,
              primary: Color(0xFF8D3188),
              onPrimary: Colors.white,
              onSurface: Colors.black87,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _appointmentDateController.text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _selectTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              surface: Colors.white,
              primary: Color(0xFF8D3188),
              onPrimary: Colors.white,
              onSurface: Colors.black87,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
          ),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
      },
    );

    if (picked != null) {
      setState(() {
        final timeStr =
            '${picked.hour.toString().padLeft(2, '0')}:'
            '${picked.minute.toString().padLeft(2, '0')}';

        _startTimeController.text = timeStr;
        _endTimeController.text = _computeEndTime(timeStr);
      });
    }
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_isEditing) {
        // Mise à jour
        await AppointmentsService.updateAppointment(
          id: widget.appointment!['id'],
          appointmentDate: _appointmentDateController.text,
          startTime: _startTimeController.text,
          endTime: _endTimeController.text,
          reason: _reasonController.text.isEmpty
              ? null
              : _reasonController.text,
          status: _statusController.text,
        );
      } else {
        // Création : les patients paient AVANT l'enregistrement effectif
        // (le rendez-vous n'est "payé" qu'après confirm SUCCESS côté SasPay).
        // Les autres rôles (admin) gardent la création directe.
        final userData = await AuthService.getDonneesUser(AuthService.userKey);
        final role = userData?['role']?.toString() ?? '';

        if (role == 'patient') {
          // Gère sa propre navigation (retour à la liste des RDV) :
          // ne pas enchaîner sur le pop(true) générique.
          await _createWithPayment();
          return;
        } else {
          await AppointmentsService.createAppointment(
            doctorId: int.parse(_selectedDoctorId!),
            appointmentDate: _appointmentDateController.text,
            startTime: _startTimeController.text,
            endTime: _endTimeController.text,
            reason: _reasonController.text.isEmpty
                ? null
                : _reasonController.text,
          );
        }
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBottomSheet = widget.isBottomSheet ?? false;

    if (isBottomSheet) {
      return Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _isEditing ? 'Modifier le rendez-vous' : 'Nouveau rendez-vous',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 20),
            Flexible(child: SingleChildScrollView(child: _buildFormContent())),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: AppTheme.adaptiveToolbarHeight(context),
        backgroundColor: const Color(0xFF8D3188),
        elevation: 0,
        title: Text(
          _isEditing ? 'Modifiers le rendez-vous' : 'Nouveau rendez-vous',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _buildFormContent(),
      ),
    );
  }

  Widget _buildFormContent() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),

          // Médecin (seulement pour la création)
          if (!_isEditing) ...[_buildDoctorField(), const SizedBox(height: 16)],

          // Date du rendez-vous
          TextFormField(
            controller: _appointmentDateController,
            decoration: InputDecoration(
              labelText: 'Date du rendez-vous',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.calendar_today),
              suffixIcon: IconButton(
                icon: const Icon(Icons.edit_calendar),
                onPressed: _selectDate,
              ),
            ),
            readOnly: true,
            onTap: _selectDate,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Veuillez sélectionner une date';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Heure de début (l'heure de fin est calculée : début + 15 min)
          TextFormField(
            controller: _startTimeController,
            decoration: InputDecoration(
              labelText: 'Heure de début',
              helperText: 'Durée : 15 minutes',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.access_time),
              suffixIcon: IconButton(
                icon: const Icon(Icons.schedule),
                onPressed: _selectTime,
              ),
            ),
            readOnly: true,
            onTap: _selectTime,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Veuillez sélectionner une heure';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Raison
          TextFormField(
            controller: _reasonController,
            decoration: const InputDecoration(
              labelText: 'Raison du rendez-vous',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.description),
            ),
            maxLines: 3,
          ),
          const SizedBox(height: 16),

          // Statut (seulement pour l'édition)
          if (_isEditing) ...[
            DropdownButtonFormField<String>(
              initialValue: _statusController.text,
              decoration: const InputDecoration(
                labelText: 'Statut',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.info),
              ),
              items: [
                DropdownMenuItem(value: 'pending', child: Text('En attente')),
                DropdownMenuItem(value: 'confirmed', child: Text('Confirmé')),
                DropdownMenuItem(value: 'cancelled', child: Text('Annulé')),
                DropdownMenuItem(value: 'completed', child: Text('Terminé')),
                DropdownMenuItem(value: 'no_show', child: Text('Absent')),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _statusController.text = value;
                  });
                }
              },
            ),
            const SizedBox(height: 24),
          ],

          // Bouton de soumission
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _submitForm,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8D3188),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      _isEditing ? 'Modifier' : 'Créer',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),

          SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildDoctorField() {
    if (_isLoadingDoctors) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_doctorsError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Erreur lors du chargement des médecins: $_doctorsError',
            style: const TextStyle(color: Colors.red),
          ),
          TextButton(onPressed: _loadDoctors, child: const Text('Réessayer')),
        ],
      );
    }

    final doctorsWithIds = _doctors
        .where((doctor) => doctor['id'] != null)
        .toList();
    if (doctorsWithIds.isEmpty) {
      return const Text(
        'Aucun médecin disponible',
        style: TextStyle(color: Colors.red),
      );
    }

    return DropdownButtonFormField<String>(
      initialValue: _selectedDoctorId,
      dropdownColor: Colors.white,
      decoration: const InputDecoration(
        labelText: 'Médecin',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.person),
      ),
      hint: const Text('Sélectionner un médecin'),
      items: doctorsWithIds.map((doctor) {
        final firstName = doctor['firstName']?.toString() ?? '';
        final lastName = doctor['lastName']?.toString() ?? '';
        return DropdownMenuItem<String>(
          value: doctor['id'].toString(),
          child: Text('Dr. $firstName $lastName'.trim()),
        );
      }).toList(),
      onChanged: (doctorId) {
        setState(() {
          _selectedDoctorId = doctorId;
        });
      },
      validator: (doctorId) {
        if (doctorId == null || doctorId.isEmpty) {
          return 'Veuillez sélectionner un médecin';
        }
        if (int.tryParse(doctorId) == null) {
          return 'Identifiant du médecin invalide';
        }
        return null;
      },
    );
  }

  /// Crée le rendez-vous + session SasPay, ouvre la page de paiement,
  /// puis poll le statut jusqu'à confirmation (ou timeout).
  Future<void> _createWithPayment() async {
    final result = await PaymentsService.initiateAppointmentPayment(
      doctorId: int.parse(_selectedDoctorId!),
      appointmentDate: _appointmentDateController.text,
      startTime: _startTimeController.text,
      endTime: _endTimeController.text,
      reason: _reasonController.text.isEmpty ? null : _reasonController.text,
    );

    final checkoutUrl = result['checkoutUrl']?.toString() ?? '';
    final paymentUuid = result['paymentUuid']?.toString() ?? '';
    if (checkoutUrl.isEmpty || paymentUuid.isEmpty) {
      throw Exception('URL de paiement invalide');
    }

    if (!mounted) return;

    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentWebViewPage(
          checkoutUrl: checkoutUrl,
          paymentUuid: paymentUuid,
        ),
      ),
    );
    if (!mounted) return;

    // Retour sur la page Rendez-vous : en bottom sheet on ferme la
    // sheet avec `true` pour que la page d'origine recharge sa liste
    // (succès, échec ou annulation du paiement — le RDV existe déjà
    // en base, payé ou non). Sinon on repousse une page Calendriers.
    final messenger = ScaffoldMessenger.of(context);
    if (widget.isBottomSheet ?? false) {
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const Calendriers()),
        (route) => route.isFirst,
      );
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          paid == true
              ? 'Paiement confirmé — rendez-vous enregistré !'
              : 'Paiement non confirmé. Vous pourrez réessayer depuis vos rendez-vous.',
        ),
        backgroundColor: paid == true ? Colors.green : Colors.orange,
      ),
    );
  }

  @override
  void dispose() {
    _appointmentDateController.dispose();
    _startTimeController.dispose();
    _endTimeController.dispose();
    _reasonController.dispose();
    _statusController.dispose();
    super.dispose();
  }
}
