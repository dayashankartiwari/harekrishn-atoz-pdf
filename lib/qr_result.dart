import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/glass_surface.dart' show showGlassSheet;
import 'l10n.dart';

/// Reads the first QR code or barcode value found in a picture file. Same on Android and iPhone.
Future<String?> readCodeFromPicture(String path) async {
  final scanner = BarcodeScanner();
  try {
    final found = await scanner.processImage(InputImage.fromFilePath(path));
    return found.map((b) => b.rawValue).whereType<String>().firstOrNull;
  } finally {
    await scanner.close();
  }
}

/// Shows what a QR code or barcode says, with copy, share and open link.
Future<void> showCodeResult(BuildContext context, String value) async {
  final uri = Uri.tryParse(value);
  final isLink = uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  await showGlassSheet<void>(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Flexible(child: SingleChildScrollView(child: SelectableText(value))),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(t('copy')),
            onPressed: () => Clipboard.setData(ClipboardData(text: value)),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.share),
            label: Text(t('shareBtn')),
            onPressed: () => SharePlus.instance.share(ShareParams(text: value)),
          ),
          if (isLink)
            FilledButton.icon(
              icon: const Icon(Icons.open_in_browser),
              label: Text(t('openLink')),
              onPressed: () async {
                if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && ctx.mounted) {
                  ScaffoldMessenger.of(ctx)
                      .showSnackBar(const SnackBar(content: Text('Could not open the link')));
                }
              },
            ),
        ]),
      ]),
    ),
  );
}

/// Reads the code in a picture file and shows it, or says none was found.
Future<void> readCodeFromChosenPicture(BuildContext context, String path) async {
  final v = await readCodeFromPicture(path);
  if (!context.mounted) return;
  if (v == null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('No QR code or barcode found in that picture')));
  } else {
    await showCodeResult(context, v);
  }
}
