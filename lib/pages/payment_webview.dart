import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/payments_service.dart';

/// Page de paiement SasPay intégrée à l'app (WebView).
/// Poll le statut du paiement en arrière-plan :
/// - SUCCESS → écran de confirmation puis retour `true`
/// - FAILED/CANCELLED → message d'erreur, l'utilisateur peut fermer
/// - Fermeture manuelle → retour `false` (le webhook régularisera
///   le paiement s'il aboutit plus tard)
class PaymentWebViewPage extends StatefulWidget {
  final String checkoutUrl;
  final String paymentUuid;

  const PaymentWebViewPage({
    super.key,
    required this.checkoutUrl,
    required this.paymentUuid,
  });

  @override
  State<PaymentWebViewPage> createState() => _PaymentWebViewPageState();
}

class _PaymentWebViewPageState extends State<PaymentWebViewPage>
    with WidgetsBindingObserver {
  late final WebViewController _controller;
  Timer? _pollTimer;
  bool _isPaid = false;
  bool _isFailed = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) => debugPrint('[PaymentWebView] start: $url'),
          onPageFinished: (url) {
            debugPrint('[PaymentWebView] finished: $url');
            if (mounted) setState(() => _isLoading = false);
          },
          onUrlChange: (change) =>
              debugPrint('[PaymentWebView] url: ${change.url}'),
          onWebResourceError: (error) => debugPrint(
            '[PaymentWebView] ERREUR ${error.errorCode}: ${error.description} '
            '(${error.url})',
          ),
          onNavigationRequest: (request) {
            debugPrint('[PaymentWebView] nav: ${request.url}');
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.checkoutUrl));

    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  Future<void> _poll() async {
    if (_isPaid || _isFailed) return;
    try {
      final status = await PaymentsService.getPaymentStatus(
        widget.paymentUuid,
      );
      final paymentStatus = status['status']?.toString() ?? '';
      if (!mounted) return;

      if (paymentStatus == 'successful') {
        setState(() => _isPaid = true);
        // Laisse le temps d'afficher la confirmation puis retourne
        await Future.delayed(const Duration(seconds: 2));
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        }
      } else if (paymentStatus == 'failed' ||
          paymentStatus == 'cancelled') {
        setState(() => _isFailed = true);
      }
    } catch (_) {
      // Erreur réseau transitoire : on continue le polling
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android détruit la surface du WebView quand l'app passe en
    // arrière-plan (ex. validation USSD mobile money) → écran noir
    // au retour. On recharge la page pour forcer le re-rendu.
    if (state == AppLifecycleState.resumed && !_isPaid && !_isFailed) {
      debugPrint('[PaymentWebView] reprise → reload');
      _controller.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF8D3188),
        title: const Text(
          'Paiement',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop(false);
            }
          },
        ),
      ),
      body: Stack(
        children: [
          // Le WebView est retiré de l'arbre dès que le résultat est
          // connu : détruite pendant que la page de confirmation est
          // visible, la platform-view ne laisse pas d'écran noir au pop.
          if (!_isPaid && !_isFailed) ...[
            WebViewWidget(controller: _controller),
            if (_isLoading)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF8D3188)),
              ),
          ],
          if (_isPaid)
            Container(
              color: Colors.white,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 72, color: Colors.green),
                    SizedBox(height: 16),
                    Text(
                      'Paiement confirmé !',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_isFailed)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 72,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Le paiement a échoué ou été annulé.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Votre rendez-vous reste impayé — vous pourrez réessayer.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop(false);
                            }
                          },
                          child: const Text('Fermer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
