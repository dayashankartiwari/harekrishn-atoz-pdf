import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/qr_parse.dart';

void main() {
  test('UPI payment', () {
    final r = parseQr('upi://pay?pa=dayaraj111-1@okhdfcbank&pn=Dayashankar%20R.%20Tiwari&aid=uGICAgIDQk5aBQg');
    expect(r.kind, QrKind.upi);
    expect(r.fields.first.value, 'Dayashankar R. Tiwari');
    expect(r.fields.map((f) => f.value), contains('dayaraj111-1@okhdfcbank'));
    expect(r.action, isNotNull);
  });
  test('UPI with amount', () {
    final r = parseQr('upi://pay?pa=a@b&pn=Shop&am=25.50&cu=INR&tn=Tea');
    expect(r.fields.map((f) => f.value), containsAll(['₹25.50', 'Tea']));
  });
  test('Wi-Fi', () {
    final r = parseQr(r'WIFI:T:WPA;S:Home Net;P:pass\;word;;');
    expect(r.kind, QrKind.wifi);
    expect(r.fields.map((f) => f.value), containsAll(['Home Net', 'WPA', 'pass;word']));
  });
  test('link, www link and text', () {
    expect(parseQr('https://scanfam.example.com/x').kind, QrKind.url);
    expect(parseQr('www.example.com').action.toString(), 'https://www.example.com');
    expect(parseQr('hello world').kind, QrKind.text);
  });
  test('phone, mail, sms, geo', () {
    expect(parseQr('tel:+919999999999').kind, QrKind.phone);
    final m = parseQr('mailto:a@b.com?subject=Hi&body=There');
    expect(m.kind, QrKind.email);
    expect(m.fields.map((f) => f.value), containsAll(['a@b.com', 'Hi', 'There']));
    expect(parseQr('SMSTO:+9199:hello').kind, QrKind.sms);
    expect(parseQr('geo:12.97,77.59').kind, QrKind.location);
  });
  test('contact card', () {
    final r = parseQr('BEGIN:VCARD\nVERSION:3.0\nFN:Asha Rao\nTEL;TYPE=CELL:+911234\nEMAIL:asha@x.com\nEND:VCARD');
    expect(r.kind, QrKind.contact);
    expect(r.fields.map((f) => f.value), containsAll(['Asha Rao', '+911234', 'asha@x.com']));
  });
}
