import 'package:flutter/material.dart';
import 'package:frontend/services/appointments_service.dart';
import 'package:frontend/services/patients_service.dart';
import 'package:frontend/pages/appointment_form.dart';
import '../theme/app_theme.dart';

class CalendriersAdmin extends StatefulWidget {
  const CalendriersAdmin({super.key});

  @override
  State<CalendriersAdmin> createState() => _CalendriersAdminState();
}

class _CalendriersAdminState extends State<CalendriersAdmin> {
  List<Map<String, dynamic>> _appointments = [];
  List<Map<String, dynamic>> _patients = [];
  bool _isLoading = true;
  bool _isLoadingPatients = true;
  String _searchQuery = '';
  String _patientSearchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _patientSearchController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });
    _patientSearchController.addListener(() {
      setState(() {
        _patientSearchQuery = _patientSearchController.text;
      });
    });
    _loadAppointments();
    _loadPatients();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _patientSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadAppointments() async {
    try {
      final appointments = await AppointmentsService.getAllAppointments();
      if (mounted) {
        setState(() {
          _appointments = appointments;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _loadPatients() async {
    try {
      final patients = await PatientsService.getAllPatients();
      if (mounted) {
        setState(() {
          _patients = patients;
          _isLoadingPatients = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingPatients = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  List<Map<String, dynamic>> get _filteredPatients {
    if (_patientSearchQuery.isEmpty) return _patients;
    final query = _patientSearchQuery.toLowerCase();
    return _patients.where((patient) {
      final name = '${patient['firstName'] ?? ''} ${patient['lastName'] ?? ''}'
          .toLowerCase();
      final email = (patient['email'] ?? '').toString().toLowerCase();
      final phone = (patient['phone'] ?? '').toString().toLowerCase();
      return name.contains(query) ||
          email.contains(query) ||
          phone.contains(query);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredAppointments {
    // Tri : les rendez-vous les plus récents en haut, les plus anciens en bas
    final sorted = List<Map<String, dynamic>>.from(_appointments)
      ..sort((a, b) {
        final dateA = DateTime.tryParse(a['appointmentDate']?.toString() ?? '');
        final dateB = DateTime.tryParse(b['appointmentDate']?.toString() ?? '');
        if (dateA == null && dateB == null) return 0;
        if (dateA == null) return 1;
        if (dateB == null) return -1;
        final dateCompare = dateB.compareTo(dateA);
        if (dateCompare != 0) return dateCompare;
        // À date égale : comparer les heures de début
        return (b['startTime']?.toString() ?? '').compareTo(
          a['startTime']?.toString() ?? '',
        );
      });

    if (_searchQuery.isEmpty) return sorted;
    final query = _searchQuery.toLowerCase();
    return sorted.where((appointment) {
      final patientName = AppointmentsService.getPatientName(
        appointment,
      ).toLowerCase();
      final doctorName = AppointmentsService.getDoctorName(
        appointment,
      ).toLowerCase();
      final reason = (appointment['reason'] ?? '').toString().toLowerCase();
      return patientName.contains(query) ||
          doctorName.contains(query) ||
          reason.contains(query);
    }).toList();
  }

  void _showAppointmentDetails(Map<String, dynamic> appointment) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final patientName = AppointmentsService.getPatientName(appointment);
        final doctorName = AppointmentsService.getDoctorName(appointment);
        final statusColor = AppointmentsService.getStatusColor(
          appointment['status'],
        );

        return Padding(
          padding: const EdgeInsets.all(24),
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
              const Text(
                'Détails du rendez-vous',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8D3188),
                ),
              ),
              const SizedBox(height: 20),
              _buildDetailRow(Icons.person, 'Patient', patientName),
              _buildDetailRow(Icons.medical_services, 'Médecin', doctorName),
              _buildDetailRow(
                Icons.calendar_today,
                'Date',
                AppointmentsService.formatDate(appointment['appointmentDate']),
              ),
              _buildDetailRow(
                Icons.access_time,
                'Heure',
                '${appointment['startTime'] ?? '--:--'} - ${appointment['endTime'] ?? '--:--'}',
              ),
              _buildDetailRow(
                Icons.description,
                'Motif',
                appointment['reason']?.toString() ?? 'Non spécifié',
              ),
              _buildDetailRow(
                Icons.info_outline,
                'Statut',
                AppointmentsService.formatAppointmentStatus(
                  appointment['status'],
                ),
                valueColor: statusColor,
              ),

              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fermer'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmAppointment(Map<String, dynamic> appointment) async {
    try {
      await AppointmentsService.updateAppointment(
        id: appointment['id'].toString(),
        status: 'confirmed',
      );
      await _loadAppointments();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rendez-vous confirmé'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _editAppointment(Map<String, dynamic> appointment) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final mediaQuery = MediaQuery.of(context);
        return SingleChildScrollView(
          padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom + 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  mediaQuery.size.height - mediaQuery.viewInsets.bottom - 80,
            ),
            child: AppointmentForm(
              appointment: appointment,
              isBottomSheet: true,
            ),
          ),
        );
      },
    );
    if (result == true) {
      _loadAppointments();
    }
  }

  Future<void> _deleteAppointment(Map<String, dynamic> appointment) async {
    final patientName = AppointmentsService.getPatientName(appointment);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Supprimer le rendez-vous'),
        content: Text(
          'Voulez-vous vraiment supprimer le rendez-vous de $patientName ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await AppointmentsService.deleteAppointment(appointment['id'].toString());
      await _loadAppointments();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rendez-vous supprimé'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF8D3188), size: 20),
          const SizedBox(width: 12),
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: valueColor ?? Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          toolbarHeight: AppTheme.adaptiveToolbarHeight(context),
          //backgroundColor: const Color(0xFF8D3188),
          backgroundColor: const Color(0xFFF1EFF1),
          elevation: 0,
          title: const Text(
            'Rendez-vous',
            style: TextStyle(
              color: Color(0xFF8D3188),
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          bottom: const TabBar(
            labelColor: Color(0xFF8D3188),
            unselectedLabelColor: Colors.grey,
            indicatorColor: Color(0xFF8D3188),
            tabs: [
              Tab(text: 'Rendez-vous'),
              Tab(text: 'Patients'),
            ],
          ),
        ),
        body: TabBarView(
          children: [_buildAppointmentsTab(), _buildPatientsTab()],
        ),
      ),
    );
  }

  Widget _buildAppointmentsTab() {
    return RefreshIndicator(
      onRefresh: _loadAppointments,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un rendez-vous...',
                hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF8D3188)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
                filled: true,
                fillColor: Colors.grey[100],
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Rendez-vous (${_filteredAppointments.length})',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[800],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Color(0xFF8D3188)),
                  onPressed: _loadAppointments,
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: Color(0xFF8D3188)),
                ),
              )
            else if (_filteredAppointments.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 20,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Aucun rendez-vous trouvé',
                        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._filteredAppointments.map(
                (appointment) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildAppointmentCard(appointment),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPatientsTab() {
    return RefreshIndicator(
      onRefresh: _loadPatients,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _patientSearchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un patient...',
                hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF8D3188)),
                suffixIcon: _patientSearchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () => _patientSearchController.clear(),
                      )
                    : null,
                filled: true,
                fillColor: Colors.grey[100],
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Patients (${_filteredPatients.length})',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[800],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Color(0xFF8D3188)),
                  onPressed: _loadPatients,
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_isLoadingPatients)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: Color(0xFF8D3188)),
                ),
              )
            else if (_filteredPatients.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Aucun patient trouvé',
                        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._filteredPatients.map(
                (patient) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildPatientCard(patient),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPatientCard(Map<String, dynamic> patient) {
    final name = '${patient['firstName'] ?? ''} ${patient['lastName'] ?? ''}'
        .trim();
    final email = patient['email']?.toString() ?? '';
    final phone = patient['phone']?.toString() ?? '';
    final status = patient['status']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: const Color(0xFF8D3188).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(25),
            ),
            child: const Icon(Icons.person, color: Color(0xFF8D3188), size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Patient' : name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                if (email.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      email,
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (phone.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(Icons.phone, size: 10, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(
                          phone,
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (status.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: status == 'active'
                    ? Colors.green.withValues(alpha: 0.1)
                    : status == 'blocked'
                    ? Colors.red.withValues(alpha: 0.1)
                    : Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _patientStatusLabel(status),
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: status == 'active'
                      ? Colors.green
                      : status == 'blocked'
                      ? Colors.red
                      : Colors.orange,
                ),
              ),
            ),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            color: Colors.white,
            icon: const Icon(Icons.more_vert, color: Colors.grey, size: 20),
            onSelected: (value) => _onPatientCardAction(value, patient),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Modifier'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, color: Colors.red, size: 18),
                    SizedBox(width: 8),
                    Text('Supprimer', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _patientStatusLabel(String status) {
    switch (status) {
      case 'active':
        return 'Actif';
      case 'blocked':
        return 'Bloqué';
      case 'pending':
        return 'En attente';
      default:
        return status;
    }
  }



  void _onPatientCardAction(String action, Map<String, dynamic> patient) {
    switch (action) {
      case 'edit':
        _editPatient(patient);
        break;
      case 'delete':
        _deletePatient(patient);
        break;
    }
  }

  Future<void> _editPatient(Map<String, dynamic> patient) async {
    final firstNameController = TextEditingController(
      text: patient['firstName']?.toString() ?? '',
    );
    final lastNameController = TextEditingController(
      text: patient['lastName']?.toString() ?? '',
    );
    final emailController = TextEditingController(
      text: patient['email']?.toString() ?? '',
    );
    final phoneController = TextEditingController(
      text: patient['phone']?.toString() ?? '',
    );
    final dateOfBirthController = TextEditingController(
      text: patient['dateOfBirth']?.toString() ?? '',
    );
    final addressController = TextEditingController(
      text: patient['address']?.toString() ?? '',
    );
    String selectedGender = patient['gender']?.toString() ?? '';
    String selectedStatus = patient['status']?.toString() ?? 'active';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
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
                const SizedBox(height: 16),
                const Text(
                  'Modifier le patient',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF8D3188),
                  ),
                ),
                const SizedBox(height: 16),
                _buildPatientField('Prénom', firstNameController),
                _buildPatientField('Nom', lastNameController),
                _buildPatientField('Email', emailController,
                    keyboardType: TextInputType.emailAddress),
                _buildPatientField('Téléphone', phoneController,
                    keyboardType: TextInputType.phone),
                _buildPatientField('Date de naissance (AAAA-MM-JJ)',
                    dateOfBirthController),
                _buildPatientField('Adresse', addressController),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedGender.isEmpty ? null : selectedGender,
                  decoration: _patientFieldDecoration('Genre'),
                  items: const [
                    DropdownMenuItem(value: 'male', child: Text('Homme')),
                    DropdownMenuItem(value: 'female', child: Text('Femme')),
                    DropdownMenuItem(value: 'other', child: Text('Autre')),
                  ],
                  onChanged: (value) =>
                      setSheetState(() => selectedGender = value ?? ''),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedStatus,
                  decoration: _patientFieldDecoration('Statut'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Actif')),
                    DropdownMenuItem(value: 'pending', child: Text('En attente')),
                    DropdownMenuItem(value: 'blocked', child: Text('Bloqué')),
                  ],
                  onChanged: (value) =>
                      setSheetState(() => selectedStatus = value ?? 'active'),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF8D3188),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Enregistrer'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved != true || !mounted) {
      firstNameController.dispose();
      lastNameController.dispose();
      emailController.dispose();
      phoneController.dispose();
      dateOfBirthController.dispose();
      addressController.dispose();
      return;
    }

    final data = <String, dynamic>{
      'firstName': firstNameController.text.trim(),
      'lastName': lastNameController.text.trim(),
      'email': emailController.text.trim(),
      'phone': phoneController.text.trim(),
      'dateOfBirth': dateOfBirthController.text.trim().isEmpty
          ? null
          : dateOfBirthController.text.trim(),
      'address': addressController.text.trim().isEmpty
          ? null
          : addressController.text.trim(),
      if (selectedGender.isNotEmpty) 'gender': selectedGender,
      'status': selectedStatus,
    };

    firstNameController.dispose();
    lastNameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    dateOfBirthController.dispose();
    addressController.dispose();

    try {
      await PatientsService.updatePatient(patient['id'].toString(), data);
      await _loadPatients();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Patient modifié'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  InputDecoration _patientFieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13),
      filled: true,
      fillColor: Colors.grey[100],
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }

  Widget _buildPatientField(
    String hint,
    TextEditingController controller, {
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: _patientFieldDecoration(hint),
      ),
    );
  }

  Future<void> _deletePatient(Map<String, dynamic> patient) async {
    final name = '${patient['firstName'] ?? ''} ${patient['lastName'] ?? ''}'
        .trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Supprimer le patient'),
        content: Text(
          'Voulez-vous vraiment supprimer ${name.isEmpty ? 'ce patient' : name} ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await PatientsService.deletePatient(patient['id'].toString());
      await _loadPatients();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Patient supprimé'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _onCardAction(String action, Map<String, dynamic> appointment) {
    switch (action) {
      case 'view':
        _showAppointmentDetails(appointment);
        break;
      case 'edit':
        _editAppointment(appointment);
        break;
      case 'confirm':
        _confirmAppointment(appointment);
        break;
      case 'delete':
        _deleteAppointment(appointment);
        break;
    }
  }

  Widget _buildAppointmentCard(Map<String, dynamic> appointment) {
    final patientName = AppointmentsService.getPatientName(appointment);
    final doctorName = AppointmentsService.getDoctorName(appointment);
    final reason = appointment['reason']?.toString() ?? 'Consultation';
    final startTime = appointment['startTime'] ?? '--:--';
    final endTime = appointment['endTime'] ?? '--:--';
    final date = AppointmentsService.formatDate(appointment['appointmentDate']);
    final statusColor = AppointmentsService.getStatusColor(
      appointment['status'],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: const Color(0xFF8D3188).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.calendar_today,
              color: Color(0xFF8D3188),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  patientName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$reason • $doctorName',
                  style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.access_time, size: 10, color: Colors.grey[500]),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '$date • $startTime - $endTime',
                        style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  AppointmentsService.formatAppointmentStatus(
                    appointment['status'],
                  ),
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
              if (appointment['paymentStatus'] == 'unpaid' ||
                  appointment['paymentStatus'] == 'paid') ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (appointment['paymentStatus'] == 'paid'
                                ? Colors.green
                                : Colors.orange)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    appointment['paymentStatus'] == 'paid' ? 'Payé' : 'Impayé',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: appointment['paymentStatus'] == 'paid'
                          ? Colors.green
                          : Colors.orange,
                    ),
                  ),
                ),
              ],
            ],
          ),
          PopupMenuButton<String>(
            color: Colors.white,
            icon: const Icon(Icons.more_vert, color: Colors.grey, size: 20),
            onSelected: (value) => _onCardAction(value, appointment),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'view',
                child: Row(
                  children: [
                    Icon(Icons.visibility_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Voir'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Modifier'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'confirm',
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline, size: 18),
                    SizedBox(width: 8),
                    Text('Confirmer'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, color: Colors.red, size: 18),
                    SizedBox(width: 8),
                    Text('Supprimer', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
