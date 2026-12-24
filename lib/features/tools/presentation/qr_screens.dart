/// QR scan (camera) and Create QR.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import 'tool_actions.dart';

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController();
  var _handling = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    final text = capture.barcodes.firstOrNull?.rawValue;
    if (text == null || _handling) return;
    _handling = true;
    await _controller.stop();
    if (!mounted) return;
    final uri = Uri.tryParse(text);
    final isWeb =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: text)),
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                  if (isWeb)
                    FilledButton.icon(
                      onPressed: () =>
                          launchUrl(uri, mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => Share.share(text),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: const Text('Scan again'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    _handling = false;
    await _controller.start();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR scan')),
      body: MobileScanner(controller: _controller, onDetect: _onDetect),
    );
  }
}

class CreateQrScreen extends ConsumerStatefulWidget {
  const CreateQrScreen({super.key});

  @override
  ConsumerState<CreateQrScreen> createState() => _CreateQrScreenState();
}

class _CreateQrScreenState extends ConsumerState<CreateQrScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final data = _text.text;
    final png = await QrPainter(
      data: data,
      version: QrVersions.auto,
      gapless: true,
      emptyColor: Colors.white,
    ).toImageData(1024);
    if (png == null || !mounted) return;
    final label = data.length > 20 ? data.substring(0, 20) : data;
    await saveOutput(
      context,
      ref,
      png.buffer.asUint8List(),
      'QR ${FileUtils.safeFileName(label)}.png',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Create QR')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _text,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Text or link',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          if (_text.text.isNotEmpty)
            Center(
              child: QrImageView(
                data: _text.text,
                size: 240,
                backgroundColor: Colors.white,
              ),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _text.text.isEmpty ? null : _save,
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
