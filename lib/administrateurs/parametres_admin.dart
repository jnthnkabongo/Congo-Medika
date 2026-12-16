import 'package:flutter/material.dart';
import 'package:frontend/pages/condition_utilisation.dart';
import 'package:frontend/pages/contactez_nous.dart';
import 'package:frontend/pages/politiques_confidentialite.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/biometric_service.dart';
import 'package:frontend/administrateurs/docteurs_admin.dart';
import 'package:frontend/auth/login.dart';
import 'dart:convert';
import '../theme/app_theme.dart';

class ParametresAdmin extends StatefulWidget {
  const ParametresAdmin({super.key});

  @override
  State<ParametresAdmin> createState() => _ParametresAdminState();
}

class _ParametresAdminState extends State<ParametresAdmin> {
  Map<String, dynamic>? _userData;
  bool _isLoading = true;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadBiometricState();
  }

  Future<void> _loadBiometricState() async {
    final enabled = await BiometricService.isEnabled();
    final available = await BiometricService.isAvailable();
    if (mounted) {
      setState(() {
        _biometricEnabled = enabled;
        _biometricAvailable = available;
      });
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    if (value) {
      final available = await BiometricService.isAvailable();
      if (!available) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Aucun capteur biométrique ou verrouillage écran disponible sur cet appareil',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      final confirmed = await BiometricService.authenticate(
        reason: 'Confirmez votre identité pour activer le verrouillage',
      );
      if (!confirmed || !mounted) return;
    }
    await BiometricService.setEnabled(value);
    if (mounted) {
      setState(() => _biometricEnabled = value);
    }
  }

  Future<void> _loadUserData() async {
    try {
      final userData = await AuthService.getDonneesUser(AuthService.userKey);
      setState(() {
        _userData = userData;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () async {
              final navigator = Navigator.of(context);
              navigator.pop();
              await AuthService.logout();
              if (!mounted) return;
              navigator.pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const Login()),
                (route) => false,
              );
            },
            child: const Text(
              'Déconnexion',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: AppTheme.adaptiveToolbarHeight(context),
        //backgroundColor: const Color(0xFF8D3188),
        backgroundColor: const Color(0xFFF1EFF1),
        elevation: 0,
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Flexible(
              child: Text(
                'Paramètres',
                style: TextStyle(
                  color: Color(0xFF8D3188),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            GestureDetector(onTap: null, child: _buildAvatar(40, 20)),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF8D3188), Color(0xFFB0209D)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8D3188).withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _buildAvatar(70, 35, iconSize: 40, iconColor: Colors.white),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_userData?['firstName'] ?? ''} ${_userData?['lastName'] ?? 'Administrateur'}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _userData?['email'] ?? 'email@example.com',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  'Administrateur',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  GestureDetector(
                    onTap: null,
                    child: const Icon(
                      Icons.edit,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            _buildSettingsSection('Compte', [
              _buildSettingsItem(
                'Modifier le profil',
                Icons.person_outline,
                () {},
              ),
              // _buildSettingsItem('Moyens de paiement', Icons.payment, () {}),
              // _buildSettingsItem(
              //   'Verrouillage biométrique',
              //   Icons.fingerprint,
              //   () {},
              //   hasSwitch: true,
              //   switchValue: _biometricEnabled,
              //   switchEnabled: _biometricAvailable,
              //   onSwitchChanged: _toggleBiometric,
              // ),
            ]),
            const SizedBox(height: 16),

            _buildSettingsSection('Administration', [
              _buildSettingsItem(
                'Docteurs',
                Icons.medical_services_outlined,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const DocteursAdmin(),
                    ),
                  );
                },
              ),
             
            ]),
            const SizedBox(height: 16),

            _buildSettingsSection('Préférences', [
              _buildSettingsItem(
                'Notifications',
                Icons.notifications_outlined,
                () {},
                hasSwitch: true,
                switchValue: true,
              ),
              _buildSettingsItem(
                'Langue',
                Icons.language,
                () {},
                trailing: 'Français',
              ),
            ]),
            const SizedBox(height: 16),

            _buildSettingsSection('Support', [
              _buildSettingsItem('Centre d\'aide', Icons.help_outline, () {}),
              _buildSettingsItem('Contactez-nous', Icons.contact_support, () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ContactezNous(),
                  ),
                );
              }),
              _buildSettingsItem(
                'Conditions d\'utilisation',
                Icons.description_outlined,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ConditionUtilisation(),
                    ),
                  );
                },
              ),
              _buildSettingsItem(
                'Politique de confidentialité',
                Icons.privacy_tip_outlined,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => PolitiquesConfidentialite(),
                    ),
                  );
                },
              ),
            ]),
            const SizedBox(height: 16),

            _buildSettingsSection('Autre', [
              _buildSettingsItem('À propos', Icons.info_outline, () {}),
              // _buildSettingsItem(
              //   'Noter l\'application',
              //   Icons.star_outline,
              //   () {},
              // ),
            ]),
            const SizedBox(height: 24),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
              ),
              child: TextButton.icon(
                onPressed: _confirmLogout,
                icon: const Icon(Icons.logout, color: Colors.red),
                label: const Text(
                  'Déconnexion',
                  style: TextStyle(
                    color: Colors.red,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            Text(
              'Version 1.0.0',
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(
    double size,
    double radius, {
    double iconSize = 20,
    Color? iconColor,
  }) {
    final avatar = _userData?['avatar']?.toString();
    final hasAvatar = avatar != null && avatar.isNotEmpty;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        image: hasAvatar
            ? DecorationImage(
                image: avatar.startsWith('data:')
                    ? MemoryImage(base64Decode(avatar.split(',')[1]))
                    : NetworkImage(avatar),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: !hasAvatar
          ? Icon(
              Icons.person,
              color: iconColor ?? const Color(0xFF8D3188),
              size: iconSize,
            )
          : null,
    );
  }

  Widget _buildSettingsSection(String title, List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 12),
        Container(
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
          child: Column(children: items),
        ),
      ],
    );
  }

  Widget _buildSettingsItem(
    String title,
    IconData icon,
    VoidCallback onTap, {
    String? trailing,
    bool hasSwitch = false,
    bool switchValue = false,
    bool switchEnabled = true,
    ValueChanged<bool>? onSwitchChanged,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF8D3188).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: const Color(0xFF8D3188), size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: 12, color: Colors.black87),
              ),
            ),
            if (trailing != null)
              Text(
                trailing,
                style: TextStyle(fontSize: 12, color: Colors.grey[500]),
              ),
            if (hasSwitch)
              Switch(
                value: switchValue,
                onChanged: switchEnabled ? (onSwitchChanged ?? (_) {}) : null,
                activeThumbColor: const Color(0xFF8D3188),
              ),
            if (!hasSwitch && trailing == null)
              Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }
}
