import 'dart:convert';

import 'app_state.dart';
import 'db.dart';
import 'lease_logic.dart';
import 'zatca/service.dart';

/// One line on a tax invoice. The name carries both languages, because a
/// tax invoice in Saudi Arabia is read in Arabic and often in English too.
class InvoiceLine {
  final String name;
  final double qty;
  final double unitNet;
  const InvoiceLine(this.name, this.qty, this.unitNet);
  double get net => r2(qty * unitNet);

  Map<String, Object> toJson() => {'name': name, 'qty': qty, 'unit': unitNet};

  static String encode(List<InvoiceLine> lines) => jsonEncode([for (final l in lines) l.toJson()]);

  static List<InvoiceLine> decode(String s) => [
        for (final m in (jsonDecode(s) as List).cast<Map<String, dynamic>>())
          InvoiceLine(m['name'] as String, (m['qty'] as num).toDouble(), (m['unit'] as num).toDouble())
      ];
}

/// Receipts and the tax invoices that go with them.
///
/// A receipt that pays a taxable part of a lease (commercial rent, the
/// office's commission, services) issues a simplified tax invoice for that
/// part. When ZATCA Phase 2 is connected the invoice is signed at once, so
/// the printed QR carries the signature even offline. Voiding the receipt
/// issues a credit note (381) against the invoice.
class Invoicing {
  Invoicing._();

  static const rentName = 'إيجار / Rent';
  static const commissionName = 'عمولة المكتب / Office commission';

  /// The taxable lines for money [allocation] (installment id → amount) of [lease].
  static List<InvoiceLine> linesFor(Rec lease, List<Installment> plan, Map<int, double> allocation) {
    final mode = vatModeOf(lease['vat_mode'] as String?);
    var rent = 0.0, commission = 0.0;
    for (final i in plan) {
      final paid = allocation[i.id] ?? 0;
      if (paid <= 0) continue;
      if (mode == VatMode.rent || mode == VatMode.both) {
        rent += taxablePart(i, paid, vatOnRent: true, vatOnCommission: false).$1;
      }
      if (mode == VatMode.commission || mode == VatMode.both) {
        commission += taxablePart(i, paid, vatOnRent: false, vatOnCommission: true).$1;
      }
    }
    return [
      if (r2(rent) > 0) InvoiceLine(rentName, 1, r2(rent)),
      if (r2(commission) > 0) InvoiceLine(commissionName, 1, r2(commission)),
    ];
  }

  /// Saves a receipt, issues its tax invoice when part of it is taxable, and
  /// signs that invoice when Phase 2 is on. Returns the receipt id.
  static Future<int> receive(Rec receipt, Map<int, double> allocation) async {
    final id = await Db.addReceipt(receipt, allocation);
    final leaseId = receipt['lease_id'] as int?;
    if (leaseId == null || !app.zatcaEnabled) return id;
    final lease = await Db.lease(leaseId);
    if (lease == null) return id;
    final rate = (lease['vat_rate'] as num?)?.toDouble() ?? 0;
    if (rate <= 0) return id;
    final lines = linesFor(lease, await Db.installments(leaseId), allocation);
    if (lines.isEmpty) return id;
    final net = r2(lines.fold(0.0, (a, l) => a + l.net));
    final vat = r2(net * rate / 100);
    final invoiceId = await Db.save('invoices', {
      'date': DateTime.now().toIso8601String(),
      'lease_id': leaseId,
      'receipt_id': id,
      'buyer': lease['tenant'],
      'buyer_vat': lease['tenant_tax_number'],
      'lines': InvoiceLine.encode(lines),
      'net': net,
      'vat': vat,
      'total': r2(net + vat),
      'rate': rate,
      'type': '388',
    });
    await _sign(invoiceId);
    return id;
  }

  /// Voids a receipt and, when it had a tax invoice, issues the credit note.
  static Future<void> voidReceipt(int receiptId) async {
    await Db.voidReceipt(receiptId);
    final invs = await Db.rows("SELECT * FROM invoices WHERE receipt_id=? AND type='388' AND voided=0", [receiptId]);
    for (final inv in invs) {
      await Db.exec('UPDATE invoices SET voided=1 WHERE id=?', [inv['id']]);
      final note = Map<String, Object?>.of(inv)
        ..remove('id')
        ..['date'] = DateTime.now().toIso8601String()
        ..['type'] = '381'
        ..['ref_id'] = inv['id']
        ..['voided'] = 0;
      final noteId = await Db.save('invoices', note);
      await _sign(noteId);
    }
  }

  /// Signing must never lose the receipt: a failure leaves the invoice
  /// unsigned, with its Phase 1 QR, and it shows in the invoices list.
  static Future<void> _sign(int invoiceId) async {
    try {
      await Zatca.sign(invoiceId);
    } catch (_) {}
  }
}
