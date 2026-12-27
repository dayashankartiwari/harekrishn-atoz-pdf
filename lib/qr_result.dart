import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/glass_surface.dart' show showGlassSheet;
import 'l10n.dart';
import 'qr_parse.dart';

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

const _kindTitle = {
  QrKind.url: 'qrKindUrl',
  QrKind.upi: 'qrKindUpi',
  QrKind.wifi: 'qrKindWifi',
  QrKind.email: 'qrKindEmail',
  QrKind.phone: 'qrKindPhone',
  QrKind.sms: 'qrKindSms',
  QrKind.location: 'qrKindLocation',
  QrKind.contact: 'qrKindContact',
  QrKind.text: 'qrKindText',
};

/// Shows what a QR code or barcode says: the kind, the fields, and the one action that fits
/// (open the link, pay with a UPI app, call, write the email, open the map). Copy and Share are always there.
Future<void> showCodeResult(BuildContext context, String value) async {
  final info = parseQr(value);
  final wifiPass = info.kind == QrKind.wifi ? info.fields.where((f) => f.labelKey == 'qPassword').firstOrNull?.value : null;
  final actionLabel = switch (info.kind) {
    QrKind.url => t('openLink'),
    QrKind.upi => t('qActUpi'),
    QrKind.phone || QrKind.contact => t('qActCall'),
    QrKind.email => t('qActEmail'),
    QrKind.sms => t('qActSms'),
    QrKind.location => t('qActMap'),
    _ => null,
  };
  await showGlassSheet<void>(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('qrResult'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(t(_kindTitle[info.kind]!), style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).colorScheme.primary, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final f in info.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (info.kind != QrKind.text) Text(t(f.labelKey), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.grey)),
                    SelectableText(f.value, style: const TextStyle(fontSize: 15)),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(t('copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(t('qCopied')), persist: false, duration: const Duration(seconds: 2)));
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.share),
            label: Text(t('shareBtn')),
            onPressed: () => SharePlus.instance.share(ShareParams(text: value)),
          ),
          if (wifiPass != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.key),
              label: Text(t('qActCopyPass')),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: wifiPass));
                if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(t('qCopied')), persist: false, duration: const Duration(seconds: 2)));
              },
            ),
          if (info.action != null && actionLabel != null)
            FilledButton.icon(
              icon: Icon(switch (info.kind) {
                QrKind.upi => Icons.payments_outlined,
                QrKind.phone || QrKind.contact => Icons.call,
                QrKind.email => Icons.email_outlined,
                QrKind.sms => Icons.sms_outlined,
                QrKind.location => Icons.place_outlined,
                _ => Icons.open_in_browser,
              }),
              label: Text(actionLabel),
              onPressed: () async {
                var ok = false;
                try {
                  ok = await launchUrl(info.action!, mode: LaunchMode.externalApplication);
                } catch (_) {}
                if (!ok && ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(t('qNoApp')), persist: false, duration: const Duration(seconds: 3)));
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
