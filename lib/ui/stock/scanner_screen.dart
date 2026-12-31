import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../services/open_food_facts.dart';
import '../common.dart';

/// Returns the scanned barcode to the caller.
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
  );
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (code != null && OpenFoodFacts.isValidBarcode(code)) {
        _done = true;
        context.pop(code);
        return;
      }
    }
  }

  Future<void> _manual() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _CodeDialog(),
    );
    if (code != null && mounted && !_done) {
      _done = true;
      context.pop(code);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.scanBarcode),
        actions: [
          IconButton(
            tooltip: l.torch,
            onPressed: _controller.toggleTorch,
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
        ],
      ),
      body: MobileScanner(
        controller: _controller,
        onDetect: _onDetect,
        errorBuilder: (context, _) =>
            Center(child: InfoBox(l.cameraError, icon: Icons.no_photography)),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: OutlinedButton.icon(
          onPressed: _manual,
          icon: const Icon(Icons.keyboard),
          label: Text(l.enterBarcode),
        ),
      ),
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  String _code = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l.enterBarcode),
    content: TextField(
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'EAN'),
      onChanged: (v) => setState(() => _code = v.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l.cancel),
      ),
      FilledButton(
        onPressed: OpenFoodFacts.isValidBarcode(_code)
            ? () => Navigator.pop(context, _code)
            : null,
        child: Text(context.l.next),
      ),
    ],
  );
}
