import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/constants/isbn.dart';
import '../../core/l10n/app_strings.dart';
import '../providers/app_providers.dart';

/// Full-screen scanner for the ISBN barcode on a book's back cover (`F13`).
/// Pops with the 13-digit ISBN; other barcodes are ignored.
class IsbnScannerScreen extends ConsumerStatefulWidget {
  const IsbnScannerScreen({super.key});

  @override
  ConsumerState<IsbnScannerScreen> createState() => _IsbnScannerScreenState();
}

class _IsbnScannerScreenState extends ConsumerState<IsbnScannerScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.ean13],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    final isbn = capture.barcodes
        .map((b) => Isbn.normalize(b.rawValue ?? ''))
        .nonNulls
        .firstOrNull;
    if (isbn == null) return;
    _done = true;
    Navigator.of(context).pop(isbn);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.scanIsbn),
        actions: [
          IconButton(
            onPressed: _controller.toggleTorch,
            tooltip: strings.toggleTorch,
            icon: const Icon(Icons.flash_on_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(controller: _controller, onDetect: _onDetect),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(strings.scanIsbnPrompt, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}
