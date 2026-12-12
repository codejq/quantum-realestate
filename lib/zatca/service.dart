import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../app_state.dart';
import '../db.dart';
import '../invoicing.dart';
import 'api.dart';
import 'crypto.dart';
import 'onboard.dart';
import 'xml.dart';

/// ZATCA Phase 2 in the app: onboarding, signing each tax invoice as it is
/// issued (so the printed QR carries the signature, even offline) and
/// reporting to Fatoora. Copied from Quantum POS; only the document source
/// changed from a sale to an invoice.
class Zatca {
  Zatca._();
  static const _store = FlutterSecureStorage();
  static const _credsKey = 'zatca_creds';
  static ZCreds? _creds;

  /// Ticks whenever a document's status changes, so open screens can reload.
  static final changes = ValueNotifier<int>(0);

  static Future<ZCreds?> creds() async {
    if (_creds != null) return _creds;
    final s = await _store.read(key: _credsKey);
    if (s == null || s.isEmpty) return null;
    return _creds = ZCreds.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  /// Seller details used in every invoice, from Settings › ZATCA.
  static ZSeller seller() => ZSeller(
        name: app.get('zatca_name', app.officeName),
        vat: app.taxNumber,
        crn: app.get('zatca_crn', app.officeCr),
        street: app.get('zatca_street'),
        building: app.get('zatca_building'),
        district: app.get('zatca_district'),
        city: app.get('zatca_city'),
        postal: app.get('zatca_postal'),
      );

  /// Onboards this device with ZATCA and starts a new invoice chain.
  static Future<void> connect(String env, String otp, {void Function(String)? log}) async {
    final s = seller();
    final serial = app.get('zatca_serial').isNotEmpty ? app.get('zatca_serial') : uuidV4();
    final info = CsrInfo(
      vatNumber: s.vat,
      orgName: s.name,
      branch: app.get('zatca_branch', 'Main branch'),
      commonName: 'QuantumAqar-${serial.substring(0, 8)}',
      egsSerial: '1-QuantumAqar|2-${defaultTargetPlatform.name}|3-$serial',
      address: '${s.building} ${s.street}, ${s.district}, ${s.city}',
      category: app.get('zatca_category', 'Real Estate'),
    );
    final c = await onboard(api: ZatcaApi(env), info: info, seller: s, otp: otp, log: log);
    await _store.write(key: _credsKey, value: c.encode());
    _creds = c;
    await app.set('zatca_serial', serial);
    await app.set('zatca_icv', '0');
    await app.set('zatca_pih', firstPih);
    await app.set('zatca_env', env);
  }

  static Future<void> disconnect() async {
    await _store.delete(key: _credsKey);
    _creds = null;
    await app.set('zatca_env', '');
  }

  /// The ZATCA document for invoice [inv] (a row of the invoices table).
  static ZDoc docFor(Rec inv, int icv, String pih) {
    final type = inv['type'] as String;
    return ZDoc(
      type: type,
      id: type == '388' ? 'INV-${inv['id']}' : 'CN-${inv['id']}',
      uuid: uuidV4(),
      icv: icv,
      pih: pih,
      issued: DateTime.parse(inv['date'] as String),
      payment: const {'cash': '10', 'card': '48', 'transfer': '30', 'cheque': '20'}[inv['method']] ?? '10',
      lines: [for (final l in InvoiceLine.decode(inv['lines'] as String)) ZLine(l.name, l.qty, l.unitNet)],
      rate: (inv['rate'] as num).toDouble(),
      buyer: inv['buyer'] as String?,
      refId: inv['ref_id'] == null ? null : 'INV-${inv['ref_id']}',
      reason: type == '388' ? null : 'Cancellation of the receipt',
    );
  }

  /// Signs invoice [invoiceId] and stores it. Returns false when Phase 2 is
  /// not set up. Sends it when auto-send is on.
  static Future<bool> sign(int invoiceId) async {
    if (!app.zatcaPhase2) return false;
    final c = await creds();
    if (c == null) return false;
    final inv = (await Db.rows(
        'SELECT i.*, r.method FROM invoices i LEFT JOIN receipts r ON r.id=i.receipt_id WHERE i.id=?', [invoiceId]))
        .firstOrNull;
    if (inv == null) return false;
    final icv = (int.tryParse(app.get('zatca_icv')) ?? 0) + 1;
    final d = docFor(inv, icv, app.get('zatca_pih', firstPih));
    final signed = signDoc(d, seller(), c.key, c.cert);
    final id = await Db.addZatcaDoc({
      'invoice_id': invoiceId,
      'type': d.type,
      'uuid': signed.uuid,
      'icv': icv,
      'hash': signed.hash,
      'qr': signed.qr,
      'xml': signed.xml,
      'created': DateTime.now().toIso8601String(),
    });
    await app.set('zatca_icv', '$icv');
    await app.set('zatca_pih', signed.hash);
    if (app.zatcaAutoSend) unawaited(send(id).catchError((_) => ''));
    return true;
  }

  /// Reports one stored document. Returns the status shown to the user.
  static Future<String> send(int docId) async {
    try {
      return await _send(docId);
    } finally {
      changes.value++;
    }
  }

  static Future<String> _send(int docId) async {
    final d = await Db.row('zatca_docs', docId);
    if (d == null) return 'pending';
    final c = await creds();
    if (c == null) return 'not_connected';
    try {
      final r = await ZatcaApi(c.env).report(c.token, c.secret, d['hash'] as String, d['uuid'] as String,
          base64.encode(utf8.encode(d['xml'] as String)));
      final status = r.ok && r.errors.isEmpty ? 'reported' : (r.code == 409 ? 'reported' : 'rejected');
      final msg = r.summary;
      if (r.code >= 500 || r.code == 401 || r.code == 429) {
        await Db.setZatcaStatus(docId, 'pending', msg);
        return 'pending';
      }
      await Db.setZatcaStatus(docId, status, msg);
      return status;
    } catch (e) {
      await Db.setZatcaStatus(docId, 'pending', '$e');
      return 'pending';
    }
  }

  /// Sends every document ZATCA has not accepted yet. Returns how many were reported.
  static Future<int> sendPending() async {
    var n = 0;
    for (final d in await Db.zatcaPending()) {
      if (d['status'] == 'rejected') continue;
      if (await send(d['id'] as int) == 'reported') n++;
    }
    return n;
  }
}
