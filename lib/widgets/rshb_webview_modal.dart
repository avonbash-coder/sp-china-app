import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../app_config.dart';

class RshbWebviewModal extends StatefulWidget {
  final String url;
  final double currentCny;
  final double currentUsd;
  final double currentKzt;
  final Function(double cny, double usd, double kzt) onApplyRates;

  const RshbWebviewModal({
    super.key,
    required this.url,
    required this.currentCny,
    required this.currentUsd,
    required this.currentKzt,
    required this.onApplyRates,
  });

  @override
  State<RshbWebviewModal> createState() => _RshbWebviewModalState();
}

class _RshbWebviewModalState extends State<RshbWebviewModal> {
  late final WebViewController _controller;
  late final TextEditingController _cnyCtrl;
  late final TextEditingController _usdCtrl;
  late final TextEditingController _kztCtrl;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _cnyCtrl = TextEditingController(text: widget.currentCny.toString());
    _usdCtrl = TextEditingController(text: widget.currentUsd.toString());
    _kztCtrl = TextEditingController(text: widget.currentKzt.toString());

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
          onSslAuthError: (SslAuthError error) {
            error.proceed();
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  void dispose() {
    _cnyCtrl.dispose();
    _usdCtrl.dispose();
    _kztCtrl.dispose();
    super.dispose();
  }

  void _applyAndClose() {
    final cny = double.tryParse(_cnyCtrl.text.replaceAll(',', '.')) ?? widget.currentCny;
    final usd = double.tryParse(_usdCtrl.text.replaceAll(',', '.')) ?? widget.currentUsd;
    final kzt = double.tryParse(_kztCtrl.text.replaceAll(',', '.')) ?? widget.currentKzt;
    widget.onApplyRates(cny, usd, kzt);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConfig.bgDark,
      appBar: AppBar(
        backgroundColor: AppConfig.cardDark,
        title: const Text('Курсы РСХБ (встроенное окно)', style: TextStyle(fontSize: 16, color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: AppConfig.cardDark,
              border: Border(bottom: BorderSide(color: AppConfig.borderDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _rateField('CNY ₽', _cnyCtrl),
                    const SizedBox(width: 8),
                    _rateField('USD ₽', _usdCtrl),
                    const SizedBox(width: 8),
                    _rateField('KZT ₽', _kztCtrl),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: _applyAndClose,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: AppConfig.brandGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Применить курсы и сохранить в архив',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading)
            const LinearProgressIndicator(
              color: AppConfig.gradStart,
              backgroundColor: AppConfig.bgDark,
            ),
          Expanded(
            child: WebViewWidget(controller: _controller),
          ),
        ],
      ),
    );
  }

  Widget _rateField(String label, TextEditingController ctrl) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppConfig.textSecondary, fontSize: 11)),
          const SizedBox(height: 4),
          TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              filled: true,
              fillColor: AppConfig.fieldDark,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppConfig.borderDark),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppConfig.borderDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
