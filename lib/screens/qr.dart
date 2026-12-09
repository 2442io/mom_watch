import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../services/i18n.dart';
import 'palette.dart';
import 'ui.dart';

/// Einladung als QR-Code: das andere Handy scannt ihn mit der Kamera (oder in Mom Watch unter „Einladung annehmen“).
Future<void> showInviteQr(BuildContext context, {required String link, required String network, required String shareText}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Einladung in „{n}“', {'n': network}),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(tr('Mit der Kamera des anderen Handys scannen. Ohne App öffnet sich die Einladung im Browser, mit App unter Netzwerke › Einladung annehmen › QR-Code scannen.'),
              textAlign: TextAlign.center, style: TextStyle(color: Pal.of(s).muted)),
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
              // immer schwarz auf weiß, damit jede Kamera ihn liest (auch im dunklen Modus)
              child: QrImageView(
                data: link,
                size: 240,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF0B3D2E)),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF0B3D2E)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(tr('Gültig 7 Tage. Wer den Code hat, kann beitreten – nur Leuten zeigen, die du einladen willst.'),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Pal.of(s).muted)),
          const SizedBox(height: 16),
          BrandButton(
            label: tr('Link teilen'),
            icon: Icons.share_rounded,
            height: 52,
            onPressed: () => SharePlus.instance.share(ShareParams(subject: tr('Einladung: {n}', {'n': network}), text: shareText)),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            icon: const Icon(Icons.copy_rounded),
            label: Text(tr('Link kopieren')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (s.mounted) ScaffoldMessenger.of(s).showSnackBar(SnackBar(content: Text(tr('Link kopiert.'))));
            },
          ),
        ]),
      ),
    ),
  );
}

/// Kamera öffnen und eine Einladung (…/einladung/…) scannen. Gibt den Link zurück oder null.
Future<String?> scanInviteQr(BuildContext context) =>
    Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _ScanScreen()));

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();

  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  final _ctrl = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  String? _wrong;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _found(BarcodeCapture c) {
    if (_done) return;
    for (final b in c.barcodes) {
      final v = b.rawValue ?? '';
      if (v.contains('/einladung/')) {
        _done = true;
        Navigator.pop(context, v.trim());
        return;
      }
      if (v.isNotEmpty && _wrong != v) setState(() => _wrong = v);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(tr('QR-Code scannen')),
          actions: [
            IconButton(tooltip: tr('Licht'), icon: const Icon(Icons.flashlight_on_rounded), onPressed: () => _ctrl.toggleTorch()),
          ],
        ),
        body: Stack(children: [
          MobileScanner(
            controller: _ctrl,
            onDetect: _found,
            errorBuilder: (c, e) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(tr('Die Kamera ist nicht verfügbar. Bitte in den Handy-Einstellungen erlauben.'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
              ),
            ),
          ),
          // Rahmen in der Mitte
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(28)),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 40,
            child: Text(
              _wrong != null ? tr('Das ist keine Mom-Watch-Einladung.') : tr('Halte die Kamera auf den QR-Code der Einladung.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
      );
}
