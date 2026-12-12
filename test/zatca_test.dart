// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';
import 'package:quantum_aqar/invoicing.dart';
import 'package:quantum_aqar/zatca.dart';
import 'package:quantum_aqar/zatca/api.dart';
import 'package:quantum_aqar/zatca/crypto.dart';
import 'package:quantum_aqar/zatca/der.dart';
import 'package:quantum_aqar/zatca/onboard.dart';
import 'package:quantum_aqar/zatca/service.dart';
import 'package:quantum_aqar/zatca/xml.dart';

const seller = ZSeller(
  name: 'Quantum Aqar Test Office',
  vat: '399999999900003',
  crn: '1010010000',
  street: 'King Fahd Road',
  building: '1234',
  district: 'Al Olaya',
  city: 'Riyadh',
  postal: '12345',
);

final info = CsrInfo(
  vatNumber: seller.vat,
  orgName: seller.name,
  branch: 'Main branch',
  commonName: 'QuantumAqar-1',
  egsSerial: '1-QuantumAqar|2-Test|3-${uuidV4()}',
  address: 'Riyadh',
  category: 'Real Estate',
);

/// A tax invoice row as the app stores it: half a year's commercial rent and
/// the office's commission, with 15 % VAT.
Map<String, Object?> invoiceRow({String type = '388', int id = 1, int? refId}) => {
      'id': id,
      'date': DateTime.now().toIso8601String(),
      'buyer': 'Nour Trading',
      'lines': InvoiceLine.encode(const [
        InvoiceLine(Invoicing.rentName, 1, 50000),
        InvoiceLine(Invoicing.commissionName, 1, 2500),
      ]),
      'net': 52500.0,
      'vat': 7875.0,
      'total': 60375.0,
      'rate': 15.0,
      'type': type,
      'ref_id': refId,
      'method': 'transfer',
    };

void main() {
  test('signature verifies with the public key', () {
    final k = ZKey.generate();
    final msg = utf8.encode('hello');
    final der = DerNode.parse(k.sign(msg)).children;
    final v = ECDSASigner(SHA256Digest())
      ..init(
          false,
          PublicKeyParameter<ECPublicKey>(
              ECPublicKey(ECCurve_secp256k1().curve.decodePoint(k.publicPoint), ECCurve_secp256k1())));
    expect(v.verifySignature(Uint8List.fromList(msg), ECSignature(der[0].bigInt, der[1].bigInt)), isTrue);
  });

  test('CSR is well-formed DER', () {
    final pem = buildCsr(ZKey.generate(), info, 'sandbox');
    final b64 = pem.replaceAll(RegExp(r'-----[A-Z ]+-----|\s'), '');
    final csr = DerNode.parse(Uint8List.fromList(base64.decode(b64)));
    expect(csr.children.length, 3);
  });

  test('an invoice row becomes a ZATCA document with the same totals', () {
    final d = Zatca.docFor(invoiceRow(), 1, firstPih);
    expect(d.taxable, 52500);
    expect(d.tax, 7875);
    expect(d.totalWithTax, 60375);
    expect(d.payment, '30');
    final xml = unsignedXml(d, seller);
    expect(xml, contains('INV-1'));
    expect(xml, contains('60375.00'));
    final note = Zatca.docFor(invoiceRow(type: '381', id: 2, refId: 1), 2, firstPih);
    expect(note.refId, 'INV-1');
    expect(unsignedXml(note, seller), contains('CN-2'));
  });

  test('Phase 1 QR carries the five TLV fields', () {
    final b = base64.decode(zatcaQr(seller: 'مكتب', vatNumber: seller.vat, date: DateTime.utc(2026, 1, 1), total: 115, vat: 15));
    final fields = <int, String>{};
    for (var i = 0; i < b.length;) {
      fields[b[i]] = utf8.decode(b.sublist(i + 2, i + 2 + b[i + 1]));
      i += 2 + b[i + 1];
    }
    expect(fields, {1: 'مكتب', 2: seller.vat, 3: '2026-01-01T00:00:00Z', 4: '115.00', 5: '15.00'});
  });

  // Talks to ZATCA's developer portal (fixed OTP 123345), so it needs
  // internet. Set NO_NETWORK=1 to skip it where gw-fatoora is unreachable.
  test('sandbox onboarding, compliance checks and reporting a rent invoice and its credit note', () async {
    final api = ZatcaApi('sandbox');
    final creds = await onboard(api: api, info: info, seller: seller, otp: '123345', log: print, strict: true);
    final s = signDoc(Zatca.docFor(invoiceRow(), 10, firstPih), seller, creds.key, creds.cert);
    final r = await api.report(creds.token, creds.secret, s.hash, s.uuid, s.xmlBase64);
    print('invoice → ${r.code} ${r.summary}');
    expect(r.errors, isEmpty);
    expect(r.warnings, isEmpty);
    final n = signDoc(Zatca.docFor(invoiceRow(type: '381', id: 2, refId: 1), 11, s.hash), seller, creds.key, creds.cert);
    final r2 = await api.report(creds.token, creds.secret, n.hash, n.uuid, n.xmlBase64);
    print('credit note → ${r2.code} ${r2.summary}');
    expect(r2.errors, isEmpty);
    expect(r2.warnings, isEmpty);
  },
      timeout: const Timeout(Duration(minutes: 3)),
      skip: Platform.environment['NO_NETWORK'] == '1' ? 'no network' : false);
}
