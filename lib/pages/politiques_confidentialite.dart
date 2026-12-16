import 'dart:convert';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/auth_service.dart';

class PolitiquesConfidentialite extends StatefulWidget {
  const PolitiquesConfidentialite({super.key});

  @override
  State<PolitiquesConfidentialite> createState() =>
      _PolitiquesConfidentialite();
}

class _PolitiquesConfidentialite extends State<PolitiquesConfidentialite> {
  Map<String, dynamic>? _userData;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final userData = await AuthService.getDonneesUser('user');
    if (mounted) {
      setState(() {
        _userData = userData;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: AppTheme.adaptiveToolbarHeight(context),
        backgroundColor: const Color(0xFF8D3188),
        elevation: 0,
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Politique de confidentialité',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            GestureDetector(
              onTap: () {
                Navigator.pushNamed(context, '/parametres');
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  image:
                      _userData != null &&
                          _userData!['avatar'] != null &&
                          _userData!['avatar'].toString().isNotEmpty
                      ? DecorationImage(
                          image:
                              _userData!['avatar'].toString().startsWith(
                                'data:',
                              )
                              ? MemoryImage(
                                  base64Decode(
                                    _userData!['avatar'].toString().split(
                                      ',',
                                    )[1],
                                  ),
                                )
                              : NetworkImage(_userData!['avatar'].toString()),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child:
                    (_userData == null ||
                        _userData!['avatar'] == null ||
                        _userData!['avatar'].toString().isEmpty)
                    ? const Icon(Icons.person, color: Color(0xFF8D3188))
                    : null,
              ),
            ),
          ],
        ),
      ),
      body: const SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: SelectableText(
          '''Politique de confidentialité

Congo Medika s'engage à protéger la vie privée de ses utilisateurs. La présente politique de confidentialité explique comment nous collectons, utilisons et protégeons vos données personnelles, conformément à la législation applicable en République Démocratique du Congo.

1. Données que nous collectons
Nous collectons les données suivantes lorsque vous utilisez notre plateforme :

• Données d'identification : nom, prénom, date de naissance, genre, adresse
• Coordonnées : adresse email, numéro de téléphone
• Données de santé : informations médicales partagées lors des consultations, historique de rendez-vous
• Données de connexion : adresse IP, type d'appareil, logs de connexion
• Données de paiement : informations relatives aux transactions (les données bancaires complètes ne sont pas stockées par nos soins)

2. Utilisation de vos données
Vos données personnelles sont utilisées pour :

• Créer et gérer votre compte patient
• Faciliter la prise de rendez-vous et les consultations médicales
• Assurer le suivi de votre santé et vous contacter si nécessaire
• Traiter vos paiements et émettre vos reçus
• Améliorer nos services et la sécurité de la plateforme
• Vous informer des mises à jour et nouveautés (avec votre consentement)

3. Secret médical et confidentialité des données de santé
Conformément au secret médical, vos données de santé sont strictement confidentielles. Seuls les professionnels de santé directement impliqués dans vos soins (médecins, infirmiers) ont accès à vos informations médicales. Vos données ne sont jamais vendues ni partagées à des tiers à des fins commerciales.

4. Partage de vos données
Nous ne partageons vos données qu'avec :

• Les professionnels de santé qui assurent vos consultations
• Nos prestataires techniques (hébergement, paiement, messagerie) tenus par des accords de confidentialité
• Les autorités compétentes si la loi nous y oblige (ex : obligation légale, enquête judiciaire)

5. Sécurité des données
Nous mettons en œuvre des mesures techniques et organisationnelles pour protéger vos données :

• Chiffrement des communications (HTTPS)
• Authentification sécurisée avec tokens JWT
• Contrôle d'accès strict aux données médicales
• Sauvegardes régulières des bases de données

6. Vos droits
Vous disposez des droits suivants sur vos données personnelles :

• Droit d'accès : consulter les données vous concernant
• Droit de rectification : corriger des informations inexactes
• Droit de suppression : demander la suppression de votre compte et de vos données
• Droit d'opposition : vous opposer à certains traitements
• Droit à la portabilité : recevoir vos données dans un format exploitable

Pour exercer ces droits, contactez-nous à l'adresse indiquée ci-dessous.

7. Conservation des données
Vos données sont conservées tant que votre compte est actif. Après suppression de votre compte, vos données personnelles sont anonymisées ou supprimées dans un délai de 90 jours, sauf obligation légale de conservation.

8. Cookies et technologies similaires
Notre application utilise des technologies de stockage local (SharedPreferences) pour mémoriser votre session et vos préférences. Aucune donnée n'est transmise à des services de publicité ou de pistage tiers.

9. Données des mineurs
Notre service est destiné aux personnes de 18 ans et plus. Nous ne collectons pas sciemment de données concernant des mineurs sans autorisation parentale.

10. Modifications de cette politique
Nous pouvons mettre à jour cette politique de confidentialité. Toute modification sera publiée sur cette page avec la date de mise à jour. Nous vous encourageons à la consulter régulièrement.

11. Contact
Pour toute question relative à cette politique de confidentialité ou pour exercer vos droits, vous pouvez nous contacter :

contact@congomedika.org
+243 815 529 678
23, Avenue Vivi, Quartier Wenze, Kinshasa, RDC''',
          style: TextStyle(fontSize: 14, height: 1.5, color: Colors.black87),
        ),
      ),
    );
  }
}
