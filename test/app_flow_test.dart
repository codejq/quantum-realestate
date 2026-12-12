import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:quantum_aqar/app_state.dart';
import 'package:quantum_aqar/db.dart';
import 'package:quantum_aqar/invoicing.dart';
import 'package:quantum_aqar/lease_logic.dart';
import 'package:quantum_aqar/print/docs.dart';
import 'package:quantum_aqar/reports_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The main path through the app on a real SQLite file: an owner, a property
/// with two units, a commercial lease with VAT, a receipt with its tax
/// invoice, the reports, a voided receipt with its credit note, and every
/// paper printed in both languages.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late int leaseId, ownerId, tenantId;
  final start = DateTime(today().year, 1, 1);

  bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = '${Directory.systemTemp.path}/aqar_flow_test.db';
    final f = File(Db.overridePath!);
    if (f.existsSync()) f.deleteSync();
    await app.load();
    await app.set('lang', 'en');
    await app.set('office_name', 'Quantum Aqar Office');
    await app.set('tax_number', '399999999900003');

    ownerId = await Db.save('owners', {'name': 'Saleh Al Harbi', 'mobile': '0500000001'});
    final prop = await Db.save('properties', {'name': 'Olaya Tower', 'type': 'building', 'owner_id': ownerId, 'commission_pct': 2.5});
    final shop = await Db.save('units', {'property_id': prop, 'name': 'Shop 1', 'type': 'shop', 'rent': 100000});
    await Db.save('units', {'property_id': prop, 'name': 'Flat 2', 'type': 'apartment', 'rent': 30000});
    tenantId = await Db.save('tenants', {'name': 'Nour Trading', 'mobile': '0550000002', 'tax_number': '311111111100003'});
    final terms = LeaseTerms(
      start: start,
      months: 12,
      every: 6,
      annualRent: 100000,
      commissionAnnual: 2500,
      vatMode: VatMode.both,
      vatRate: 15,
    );
    leaseId = await Db.addLease({
      'property_id': prop,
      'unit_id': shop,
      'tenant_id': tenantId,
      'sign_date': dbDate(start),
      'start': dbDate(start),
      'end': dbDate(leaseEnd(start, 12)),
      'months': 12,
      'purpose': 'commercial',
      'annual_rent': 100000,
      'every_months': 6,
      'commission_annual': 2500,
      'vat_mode': 'both',
      'vat_rate': 15,
      'terms': 'The tenant keeps the shop clean.\nNo subletting.',
    }, buildSchedule(terms));
  });

  test('a receipt pays the oldest installment and issues a tax invoice', () async {
    final plan = await Db.installments(leaseId);
    expect(plan.length, 2);
    // First installment: 50,000 rent + 2,500 commission + 15 % VAT on both.
    expect(plan.first.amount, 60375);
    final id = await Invoicing.receive(
      {'date': dbDate(start), 'lease_id': leaseId, 'tenant_id': tenantId, 'amount': 60375, 'method': 'transfer'},
      allocate(plan, 60375),
    );
    final after = await Db.installments(leaseId);
    expect(after.first.settled, isTrue);
    expect(after.last.paid, 0);
    final inv = (await Db.rows("SELECT * FROM invoices WHERE receipt_id=?", [id])).single;
    expect(inv['type'], '388');
    expect(inv['net'], 52500);
    expect(inv['vat'], 7875);
    expect(inv['total'], 60375);
    expect(inv['buyer_vat'], '311111111100003');
    expect(InvoiceLine.decode(inv['lines'] as String).map((l) => l.net), [50000, 2500]);
  });

  test('reports show the lease, the rent and the office commission', () async {
    final from = DateTime(start.year), to = DateTime(start.year + 1);
    final occ = await buildReport(Reports.occupancy);
    expect(occ.totals.map((e) => e.$2), ['2', '1', '1']);
    final owner = await buildReport(Reports.ownerStatement, from: from, to: to, partyId: ownerId);
    expect(owner.tables.first.total![3], app.money(50000));
    expect(owner.tables.first.total![4], app.money(1250));
    expect(owner.totals.last.$2, app.money(48750));
    final vat = await buildReport(Reports.vat, from: from, to: to);
    expect(vat.totals.last.$2, app.money(7875));
    final tenant = await buildReport(Reports.tenantStatement, from: from, to: to, partyId: tenantId);
    expect(tenant.totals.first.$2, app.money(117875));
    expect(tenant.totals.last.$2, app.money(57500));
    for (final k in Reports.values) {
      final d = await buildReport(k, from: from, to: to, partyId: k.party == 'owner' ? ownerId : tenantId);
      expect(isPdf(await reportPdf(d.title, period: 'p', tables: d.tables, totals: d.totals)), isTrue, reason: k.key);
    }
  });

  test('every paper prints in English and Arabic', () async {
    final lease = (await Db.lease(leaseId))!;
    final plan = await Db.installments(leaseId);
    final receipt = (await Db.rows('${Db.receiptSelect} WHERE r.lease_id=?', [leaseId])).first;
    final inv = (await Db.rows('SELECT * FROM invoices')).first;
    for (final lang in ['en', 'ar']) {
      await app.set('lang', lang);
      final contract = await leaseContractPdf(lease, plan);
      expect(isPdf(contract), isTrue);
      expect(isPdf(await receiptPdf(receipt)), isTrue);
      final invoice = await invoicePdf(inv);
      expect(isPdf(invoice), isTrue);
      final out = Directory('${Directory.systemTemp.path}/aqar_pdfs')..createSync();
      File('${out.path}/contract_$lang.pdf').writeAsBytesSync(contract);
      File('${out.path}/invoice_$lang.pdf').writeAsBytesSync(invoice);
      File('${out.path}/receipt_$lang.pdf').writeAsBytesSync(await receiptPdf(receipt));
      final d = await buildReport(Reports.ownerStatement, from: DateTime(start.year), to: DateTime(start.year + 1), partyId: ownerId);
      File('${out.path}/owner_$lang.pdf').writeAsBytesSync(await reportPdf(d.title, period: 'p', tables: d.tables, totals: d.totals));
    }
    await app.set('lang', 'en');
  });

  test('voiding a receipt reopens the installment and issues a credit note', () async {
    final r = (await Db.rows('SELECT id FROM receipts WHERE lease_id=?', [leaseId])).first;
    await Invoicing.voidReceipt(r['id'] as int);
    expect((await Db.installments(leaseId)).first.paid, 0);
    final notes = await Db.rows("SELECT * FROM invoices WHERE type='381'");
    expect(notes.single['total'], 60375);
    expect((await Db.rows("SELECT voided FROM invoices WHERE type='388'")).single['voided'], 1);
    final vat = await buildReport(Reports.vat, from: DateTime(start.year), to: DateTime(start.year + 1));
    expect(vat.totals.last.$2, app.money(0));
  });
}
