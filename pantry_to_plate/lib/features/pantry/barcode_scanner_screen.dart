import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/providers/app_providers.dart';
import '../../core/services/open_food_facts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/soft_3d_card.dart';

class BarcodeScannerScreen extends ConsumerStatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  ConsumerState<BarcodeScannerScreen> createState() =>
      _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends ConsumerState<BarcodeScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController();
  final TextEditingController _manualBarcodeCtrl = TextEditingController();

  bool _lookingUp = false;
  String? _statusMessage;

  @override
  void dispose() {
    _scannerController.dispose();
    _manualBarcodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup(String code) async {
    if (_lookingUp || code.trim().isEmpty) return;
    setState(() {
      _lookingUp = true;
      _statusMessage = 'Looking up $code...';
    });

    try {
      final product =
          await ref.read(openFoodFactsServiceProvider).lookupBarcode(code);
      if (!mounted) return;
      if (product == null) {
        setState(() {
          _lookingUp = false;
          _statusMessage =
              'No Open Food Facts match for $code. Try manual entry.';
        });
        return;
      }
      Navigator.of(context).pop<ScannedProduct>(product);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookingUp = false;
        _statusMessage = 'Could not look up barcode: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Scan barcode')),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _scannerController,
                      onDetect: (capture) {
                        final code = capture.barcodes.firstOrNull?.rawValue;
                        if (code != null && !_lookingUp) {
                          _lookup(code);
                        }
                      },
                      errorBuilder: (context, error) => Container(
                        color: AppTheme.charcoal,
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'Camera unavailable (${error.errorCode.name}). Enter a barcode below.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                    if (_lookingUp)
                      Container(
                        color: Colors.black54,
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: AppTheme.coral,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Soft3DSurface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_statusMessage != null) ...[
                    Text(
                      _statusMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.coral,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manualBarcodeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'Or enter barcode number',
                            fillColor: AppTheme.canvas,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: _lookingUp
                            ? null
                            : () => _lookup(_manualBarcodeCtrl.text),
                        child: const Text('Lookup'),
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
