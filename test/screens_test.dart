import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:quantum_aqar/app_state.dart';
import 'package:quantum_aqar/db.dart';
import 'package:quantum_aqar/entity.dart';
import 'package:quantum_aqar/lease_logic.dart';
import 'package:quantum_aqar/main.dart';
import 'package:quantum_aqar/screens/lease_form.dart';
import 'package:quantum_aqar/screens/lease_screen.dart';
import 'package:quantum_aqar/screens/leases.dart';
import 'package:quantum_aqar/screens/owner_screen.dart';
import 'package:quantum_aqar/screens/property_screen.dart';
import 'package:quantum_aqar/screens/receipts.dart';
import 'package:quantum_aqar/screens/rent_status.dart';
import 'package:quantum_aqar/screens/reports.dart';
import 'package:quantum_aqar/screens/settings.dart';
import 'package:quantum_aqar/screens/invoices.dart';
import 'package:quantum_aqar/specs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every screen in both languages, with data, on a phone and a desktop size.
void main() {
  late int leaseId, propId, ownerId;

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = '${Directory.systemTemp.path}/aqar_screens_test.db';
    final f = File(Db.overridePath!);
    if (f.existsSync()) f.deleteSync();
    await app.load();
    ownerId = await Db.save('owners', {'name': 'صالح الحربي'});
    propId = await Db.save('properties', {'name': 'برج العليا', 'type': 'building', 'owner_id': ownerId, 'commission_pct': 2.5});
    final unit = await Db.save('units', {'property_id': propId, 'name': 'شقة 1', 'type': 'apartment', 'rent': 30000});
    await Db.save('units', {'property_id': propId, 'name': 'شقة 2', 'type': 'apartment', 'rent': 28000});
    final tenant = await Db.save('tenants', {'name': 'نور', 'mobile': '0550000002'});
    final start = DateTime(today().year - 1, today().month, 1);
    leaseId = await Db.addLease({
      'property_id': propId,
      'unit_id': unit,
      'tenant_id': tenant,
      'sign_date': dbDate(start),
      'start': dbDate(start),
      'end': dbDate(leaseEnd(start, 24)),
      'months': 24,
      'annual_rent': 30000,
    }, buildSchedule(LeaseTerms(start: start, months: 24, every: 6, annualRent: 30000)));
    final plan = await Db.installments(leaseId);
    await Db.addReceipt({'date': dbDate(start), 'lease_id': leaseId, 'tenant_id': tenant, 'amount': 15000, 'method': 'cash'},
        allocate(plan, 15000));
  });

  Future<void> show(WidgetTester tester, Widget w) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(w);
      for (var i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        await tester.pump();
      }
    });
    await tester.pump();
    expect(tester.takeException(), isNull, reason: _name(w is AqarApp ? w.home : w));
  }

  Widget wrap(Widget child) => AqarApp(home: child);

  for (final lang in ['ar', 'en']) {
    for (final size in [const Size(400, 860), const Size(1280, 800)]) {
      testWidgets('every screen opens ($lang, ${size.width.toInt()} wide)', (tester) async {
        await tester.runAsync(() => app.set('lang', lang));
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await show(tester, const AqarApp());
        expect(find.text(tr('properties')), findsWidgets);
        for (final w in <Widget>[
          EntityList(propertiesOpenSpec),
          EntityList(ownersOpenSpec),
          EntityList(tenantsSpec),
          EntityList(vouchersSpec),
          EntityList(maintenanceSpec),
          PropertyScreen(propId),
          OwnerScreen(ownerId),
          const LeasesScreen(),
          LeaseScreen(leaseId),
          const LeaseForm(),
          LeaseForm(propertyId: propId),
          const RentStatusScreen(),
          const ReceiptsScreen(),
          ReceiptForm(leaseId: leaseId),
          const InvoicesScreen(),
          const ReportsScreen(),
          for (final r in Reports.values) ReportScreen(r),
          const SettingsScreen(),
          EntityForm(propertiesSpec),
          EntityForm(tenantsSpec),
        ]) {
          await show(tester, wrap(w));
        }
      });
    }
  }
}

String _name(Widget? w) => '${w.runtimeType} ${w is EntityList ? w.spec.table : w is ReportScreen ? w.kind : w is EntityForm ? w.spec.table : ''}';
