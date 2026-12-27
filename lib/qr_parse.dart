/// What a scanned QR code or barcode says, split into a kind and labelled fields.
/// Plain Dart so it can be tested without a phone.
enum QrKind { url, upi, wifi, email, phone, sms, location, contact, text }

class QrField {
  const QrField(this.labelKey, this.value);

  /// A key for `t()`.
  final String labelKey;
  final String value;
}

class QrInfo {
  const QrInfo(this.kind, this.raw, this.fields, {this.action});

  final QrKind kind;
  final String raw;
  final List<QrField> fields;

  /// The address an app can open for the main button: a link, upi:, tel:, mailto:, sms: or geo: address.
  final Uri? action;
}

String _dec(String s) {
  try {
    return Uri.decodeComponent(s.replaceAll('+', ' '));
  } catch (_) {
    return s;
  }
}

Map<String, String> _query(String q) {
  final out = <String, String>{};
  for (final part in q.split('&')) {
    if (part.isEmpty) continue;
    final i = part.indexOf('=');
    if (i < 0) continue;
    out[part.substring(0, i).toLowerCase()] = _dec(part.substring(i + 1));
  }
  return out;
}

QrInfo parseQr(String raw) {
  final v = raw.trim();
  final lower = v.toLowerCase();

  if (lower.startsWith('upi://')) {
    final q = _query(v.contains('?') ? v.substring(v.indexOf('?') + 1) : '');
    final fields = <QrField>[
      if ((q['pn'] ?? '').isNotEmpty) QrField('qPayTo', q['pn']!),
      if ((q['pa'] ?? '').isNotEmpty) QrField('qUpiId', q['pa']!),
      if ((q['am'] ?? '').isNotEmpty) QrField('qAmount', '${q['cu'] == null || q['cu'] == 'INR' ? '₹' : '${q['cu']} '}${q['am']}'),
      if ((q['tn'] ?? '').isNotEmpty) QrField('qNote', q['tn']!),
    ];
    return QrInfo(QrKind.upi, raw, fields, action: Uri.tryParse(v));
  }

  if (lower.startsWith('wifi:')) {
    final body = v.substring(5);
    String? pick(String key) {
      final m = RegExp('(?:^|;)$key:((?:\\\\.|[^;])*)').firstMatch(body);
      return m?.group(1)?.replaceAllMapped(RegExp(r'\\(.)'), (e) => e.group(1)!);
    }

    final fields = <QrField>[
      if ((pick('S') ?? '').isNotEmpty) QrField('qNetwork', pick('S')!),
      if ((pick('T') ?? '').isNotEmpty && pick('T') != 'nopass') QrField('qSecurity', pick('T')!),
      if ((pick('P') ?? '').isNotEmpty) QrField('qPassword', pick('P')!),
    ];
    return QrInfo(QrKind.wifi, raw, fields);
  }

  if (lower.startsWith('mailto:')) {
    final rest = v.substring(7);
    final i = rest.indexOf('?');
    final to = _dec(i < 0 ? rest : rest.substring(0, i));
    final q = _query(i < 0 ? '' : rest.substring(i + 1));
    return QrInfo(
      QrKind.email,
      raw,
      [
        QrField('qEmail', to),
        if ((q['subject'] ?? '').isNotEmpty) QrField('qSubject', q['subject']!),
        if ((q['body'] ?? '').isNotEmpty) QrField('qMessage', q['body']!),
      ],
      action: Uri.tryParse(v),
    );
  }
  if (lower.startsWith('matmsg:')) {
    String? pick(String key) => RegExp('$key:([^;]*);').firstMatch(v)?.group(1);
    final to = pick('TO') ?? '';
    return QrInfo(
      QrKind.email,
      raw,
      [
        QrField('qEmail', to),
        if ((pick('SUB') ?? '').isNotEmpty) QrField('qSubject', pick('SUB')!),
        if ((pick('BODY') ?? '').isNotEmpty) QrField('qMessage', pick('BODY')!),
      ],
      action: Uri(scheme: 'mailto', path: to),
    );
  }

  if (lower.startsWith('tel:')) {
    final n = v.substring(4).trim();
    return QrInfo(QrKind.phone, raw, [QrField('qPhone', n)], action: Uri(scheme: 'tel', path: n));
  }

  if (lower.startsWith('sms:') || lower.startsWith('smsto:')) {
    final rest = v.substring(v.indexOf(':') + 1);
    final i = rest.indexOf(rest.contains('?') ? '?' : ':');
    final to = i < 0 ? rest : rest.substring(0, i);
    final msg = i < 0 ? '' : _dec(rest.substring(i + 1).replaceFirst(RegExp(r'^body='), ''));
    return QrInfo(
      QrKind.sms,
      raw,
      [QrField('qPhone', to), if (msg.isNotEmpty) QrField('qMessage', msg)],
      action: Uri(scheme: 'sms', path: to, queryParameters: msg.isEmpty ? null : {'body': msg}),
    );
  }

  if (lower.startsWith('geo:')) {
    final coords = v.substring(4).split('?').first;
    return QrInfo(QrKind.location, raw, [QrField('qLocation', coords)], action: Uri.tryParse(v));
  }

  if (lower.startsWith('begin:vcard')) {
    String? pick(String key) {
      final m = RegExp('^$key[^:\\n]*:(.*)\$', multiLine: true, caseSensitive: false).firstMatch(v);
      final s = m?.group(1)?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final fields = <QrField>[
      if (pick('FN') != null) QrField('qContactName', pick('FN')!),
      if (pick('ORG') != null) QrField('qCompany', pick('ORG')!.replaceAll(';', ' ').trim()),
      if (pick('TEL') != null) QrField('qPhone', pick('TEL')!),
      if (pick('EMAIL') != null) QrField('qEmail', pick('EMAIL')!),
      if (pick('ADR') != null) QrField('qAddress', pick('ADR')!.split(';').where((e) => e.isNotEmpty).join(', ')),
    ];
    final tel = pick('TEL');
    return QrInfo(QrKind.contact, raw, fields, action: tel == null ? null : Uri(scheme: 'tel', path: tel));
  }

  final uri = Uri.tryParse(v);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
    return QrInfo(QrKind.url, raw, [QrField('qLink', v)], action: uri);
  }
  if (lower.startsWith('www.') && !v.contains(' ')) {
    return QrInfo(QrKind.url, raw, [QrField('qLink', v)], action: Uri.tryParse('https://$v'));
  }
  return QrInfo(QrKind.text, raw, [QrField('qText', v)]);
}
