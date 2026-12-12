import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../app_state.dart';
import '../db.dart';
import '../invoicing.dart';
import '../lease_logic.dart';
import '../zatca.dart';
import 'a4.dart';

String _s(Object? v) => v == null ? '' : '$v';
double _n(Object? v) => (v as num?)?.toDouble() ?? 0;
String _d(Object? v) => app.date(parseDbDate(v));

/// The lease contract: parties, the main terms, the payment schedule, the
/// written terms and three signature boxes (lessor, tenant, office).
Future<Uint8List> leaseContractPdf(Rec l, List<Installment> plan, {Rec? tenant}) async {
  await pdfFonts();
  final t = tenant ?? await Db.row('tenants', l['tenant_id'] as int) ?? const {};
  final months = l['months'] as int;
  final terms = _s(l['terms']).isNotEmpty ? _s(l['terms']) : app.leaseTerms;
  final vat = vatModeOf(l['vat_mode']);
  final sched = A4Table(
    caption: tr('payment_schedule'),
    headers: ['#', tr('due_date'), tr('rent'), tr('other_amounts'), tr('vat'), tr('amount')],
    flex: const [1, 3, 3, 3, 2, 3],
    numeric: const {2, 3, 4, 5},
    rows: [
      for (final i in plan)
        [
          '${i.seq}',
          app.date(i.due),
          app.amount(i.rent),
          app.amount(i.commission + i.water + i.services + i.deposit),
          app.amount(i.vat),
          app.amount(i.amount),
        ]
    ],
    total: [
      '',
      tr('total'),
      app.amount(plan.fold(0.0, (a, i) => a + i.rent)),
      app.amount(plan.fold(0.0, (a, i) => a + i.commission + i.water + i.services + i.deposit)),
      app.amount(plan.fold(0.0, (a, i) => a + i.vat)),
      app.amount(plan.fold(0.0, (a, i) => a + i.amount)),
    ],
  );
  return a4Pdf(A4Doc(
    title: tr('lease_contract'),
    info: [
      (tr('lease_no'), _s(l['no'])),
      (tr('sign_date'), _d(l['sign_date'])),
    ],
    voided: l['status'] == 'terminated',
    body: [
      tx(trf('contract_intro', {'date': _d(l['sign_date'])}), style: normal),
      pw.SizedBox(height: 8),
      factsGrid([
        (tr('first_party'), _s(l['owner']).isEmpty ? (app.officeName.isEmpty ? '-' : app.officeName) : _s(l['owner'])),
        (tr('id_number'), _s(l['owner_id_number'])),
        (tr('second_party'), _s(t['name'])),
        (tr('id_number'), _s(t['id_number'])),
        (tr('nationality'), _s(t['nationality'])),
        (tr('mobile'), _s(t['mobile'])),
        (tr('work'), _s(t['work'])),
        (tr('representative'), _s(t['representative'])),
      ]),
      pw.SizedBox(height: 10),
      factsGrid([
        (tr('property'), _s(l['property'])),
        (tr('unit'), '${_s(l['unit'])}${_s(l['unit_type']).isEmpty ? '' : ' (${tr(_s(l['unit_type']))})'}'),
        (tr('address'), [_s(l['property_address']), _s(l['city'])].where((e) => e.isNotEmpty).join(', ')),
        (tr('purpose'), tr(_s(l['purpose']))),
        (tr('start'), _d(l['start'])),
        (tr('end'), _d(l['end'])),
        (tr('duration'), '${app.number(months)} ${tr('months')}'),
        (tr('pay_every'), '${l['every_months']} ${tr('months')}'),
        (tr('annual_rent'), app.money(_n(l['annual_rent']))),
        (tr('increase_pct'), '${app.number(_n(l['increase_pct']))}%'),
        (tr('deposit'), app.money(_n(l['deposit']))),
        (tr('commission_annual'), app.money(_n(l['commission_annual']))),
        (tr('water'), app.money(_n(l['water']))),
        (tr('services'), app.money(_n(l['services']))),
        (tr('vat'), vat == VatMode.none ? tr('vat_none') : '${tr('vat_${vat.name}')} ${app.number(_n(l['vat_rate']))}%'),
        (tr('electricity_reading'), _s(l['electricity_reading'])),
        if (t['guarantor_name'] != null && _s(t['guarantor_name']).isNotEmpty) ...[
          (tr('guarantor'), _s(t['guarantor_name'])),
          (tr('guarantor_phone'), _s(t['guarantor_phone'])),
        ],
      ]),
      pw.SizedBox(height: 12),
    ],
    tables: [sched],
    after: [
      if (terms.trim().isNotEmpty) ...[
        tx(tr('lease_terms'), style: bold.copyWith(fontSize: 11, color: accent)),
        pw.SizedBox(height: 4),
        for (final line in terms.trim().split('\n'))
          pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: tx(line, style: normal)),
      ],
      signatures([
        (tr('first_party_lessor'), _s(l['owner']).isEmpty ? app.officeName : _s(l['owner'])),
        (tr('second_party_tenant'), _s(t['name'])),
        (tr('the_office'), app.officeName),
      ]),
    ],
  ));
}

/// A receipt voucher (سند قبض), with the installments it paid.
Future<Uint8List> receiptPdf(Rec r) async {
  await pdfFonts();
  final lines = await Db.rows('''SELECT rl.amount, i.seq, i.due FROM receipt_lines rl
      JOIN installments i ON i.id=rl.installment_id WHERE rl.receipt_id=? ORDER BY i.seq''', [r['id']]);
  final amount = _n(r['amount']);
  return a4Pdf(A4Doc(
    title: tr('receipt_voucher'),
    info: [(tr('number'), '#${r['id']}'), (tr('date'), _d(r['date'])), (tr('method'), tr(_s(r['method'])))],
    voided: r['voided'] == 1,
    partyLabel: tr('received_from'),
    partyName: _s(r['tenant']).isEmpty ? '-' : _s(r['tenant']),
    partyLines: [
      if (_s(r['tenant_mobile']).isNotEmpty) '${tr('mobile')}: ${r['tenant_mobile']}',
      if (r['lease_no'] != null) '${tr('lease_no')}: ${r['lease_no']}  ·  ${r['property']} / ${r['unit']}',
      if (_s(r['ref']).isNotEmpty) '${tr('reference')}: ${r['ref']}',
    ],
    tables: [
      if (lines.isNotEmpty)
        A4Table(
          headers: [tr('installment'), tr('due_date'), tr('amount')],
          flex: const [2, 4, 4],
          numeric: const {2},
          rows: [
            for (final l in lines) ['${l['seq']}', _d(l['due']), app.money(_n(l['amount']))]
          ],
        ),
    ],
    note: _s(r['note']),
    totals: [(tr('amount_received'), app.money(amount))],
    after: [
      signatures([(tr('receiver'), app.officeName), (tr('payer'), _s(r['tenant']))])
    ],
  ));
}

/// A payment voucher (سند صرف): an expense on a property or the office.
Future<Uint8List> paymentVoucherPdf(Rec v) async {
  await pdfFonts();
  return a4Pdf(A4Doc(
    title: tr('payment_voucher'),
    info: [(tr('number'), '#${v['id']}'), (tr('date'), _d(v['date'])), (tr('method'), tr(_s(v['method'])))],
    voided: v['voided'] == 1,
    partyLabel: tr('paid_to'),
    partyName: _s(v['payee']).isEmpty ? '-' : _s(v['payee']),
    partyLines: [
      if (_s(v['category']).isNotEmpty) '${tr('category')}: ${tr(_s(v['category']))}',
      if (_s(v['property']).isNotEmpty) '${tr('property')}: ${v['property']}${_s(v['unit']).isEmpty ? '' : ' / ${v['unit']}'}',
      v['charge_owner'] == 1 ? tr('charged_to_owner') : tr('charged_to_office'),
    ],
    note: _s(v['note']),
    totals: [(tr('amount_paid'), app.money(_n(v['amount'])))],
    after: [
      signatures([(tr('payer'), app.officeName), (tr('receiver'), _s(v['payee']))])
    ],
  ));
}

/// An amount handed over to a property owner.
Future<Uint8List> payoutPdf(Rec p) async {
  await pdfFonts();
  return a4Pdf(A4Doc(
    title: tr('owner_payout'),
    info: [(tr('number'), '#${p['id']}'), (tr('date'), _d(p['date'])), (tr('method'), tr(_s(p['method'])))],
    partyLabel: tr('owner'),
    partyName: _s(p['owner']),
    partyLines: [if (_s(p['ref']).isNotEmpty) '${tr('reference')}: ${p['ref']}'],
    note: _s(p['note']),
    totals: [(tr('amount_paid'), app.money(_n(p['amount'])))],
    after: [
      signatures([(tr('the_office'), app.officeName), (tr('owner'), _s(p['owner']))])
    ],
  ));
}

/// A report on the A4 template: a title, the period, tables and totals.
Future<Uint8List> reportPdf(String title,
    {String? period, List<A4Table> tables = const [], List<(String, String)> totals = const []}) {
  return a4Pdf(A4Doc(
    title: title,
    info: [
      if (period != null) (tr('period'), period),
      (tr('printed_on'), app.date(DateTime.now())),
    ],
    tables: tables,
    totals: totals,
  ));
}

/// A simplified tax invoice (388) or credit note (381). The QR is the signed
/// Phase 2 one when the invoice was signed, otherwise the Phase 1 TLV code.
Future<Uint8List> invoicePdf(Rec inv, {Rec? zatcaDoc}) async {
  await pdfFonts();
  final note = inv['type'] == '381';
  final lines = InvoiceLine.decode(_s(inv['lines']));
  final rate = _n(inv['rate']);
  final date = DateTime.parse(_s(inv['date']));
  final qr = zatcaDoc?['qr'] as String? ??
      zatcaQr(
        seller: app.get('zatca_name', app.officeName),
        vatNumber: app.taxNumber,
        date: date,
        total: _n(inv['total']),
        vat: _n(inv['vat']),
      );
  return a4Pdf(A4Doc(
    title: note ? tr('credit_note') : tr('simplified_tax_invoice'),
    info: [
      (tr('number'), note ? 'CN-${inv['id']}' : 'INV-${inv['id']}'),
      (tr('date'), app.dateTime(date)),
      if (note) (tr('for_invoice'), 'INV-${inv['ref_id']}'),
      (tr('vat_number'), app.taxNumber),
    ],
    voided: inv['voided'] == 1,
    partyLabel: tr('customer'),
    partyName: _s(inv['buyer']).isEmpty ? '-' : _s(inv['buyer']),
    partyLines: [
      if (_s(inv['buyer_vat']).isNotEmpty) '${tr('vat_number')}: ${inv['buyer_vat']}',
      if (inv['lease_no'] != null) '${tr('lease_no')}: ${inv['lease_no']}  ·  ${inv['property']} / ${inv['unit']}',
      if (inv['receipt_id'] != null) '${tr('receipt_voucher')}: #${inv['receipt_id']}',
    ],
    tables: [
      A4Table(
        headers: [tr('description'), tr('net'), '${tr('vat')} ${app.number(rate)}%', tr('total')],
        flex: const [6, 3, 3, 3],
        numeric: const {1, 2, 3},
        rows: [
          for (final l in lines)
            [l.name, app.money(l.net), app.money(r2(l.net * rate / 100)), app.money(r2(l.net * (1 + rate / 100)))]
        ],
      ),
    ],
    totals: [
      (tr('total_before_vat'), app.money(_n(inv['net']))),
      ('${tr('vat')} ${app.number(rate)}%', app.money(_n(inv['vat']))),
      (tr('total_with_vat'), app.money(_n(inv['total']))),
    ],
    qr: qr,
    note: note ? tr('credit_note_reason') : null,
  ));
}
