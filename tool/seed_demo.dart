// Fills a database with demo data for screenshots and trying the app:
//   AQAR_DB=/tmp/demo.db flutter test tool/seed_demo.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:quantum_aqar/app_state.dart';
import 'package:quantum_aqar/db.dart';
import 'package:quantum_aqar/invoicing.dart';
import 'package:quantum_aqar/lease_logic.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('demo data', () async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = Platform.environment['AQAR_DB'] ?? '/tmp/aqar_demo.db';
    final f = File(Db.overridePath!);
    if (f.existsSync()) f.deleteSync();
    await app.load();
    final lang = Platform.environment['AQAR_LANG'] ?? 'ar';
    await app.set('lang', lang);
    await app.set('office_name', 'مكتب كوانتم للعقارات');
    await app.set('office_slogan', 'إدارة وتأجير العقارات');
    await app.set('office_phone', '0112345678');
    await app.set('office_address', 'الرياض، حي العليا، طريق الملك فهد');
    await app.set('office_cr', '1010123456');
    await app.set('tax_number', '399999999900003');

    final o1 = await Db.save('owners', {'name': 'صالح بن محمد الحربي', 'mobile': '0500000001', 'id_number': '1023456789'});
    final o2 = await Db.save('owners', {'name': 'نورة عبدالله القحطاني', 'mobile': '0500000002', 'id_number': '1034567890'});
    final p1 = await Db.save('properties', {
      'name': 'عمارة العليا', 'type': 'building', 'owner_id': o1, 'city': 'الرياض',
      'address': 'حي العليا، شارع التحلية', 'deed_no': '310112004455', 'commission_pct': 2.5,
    });
    final p2 = await Db.save('properties', {
      'name': 'مجمع الياسمين التجاري', 'type': 'building', 'owner_id': o2, 'city': 'الرياض',
      'address': 'حي الياسمين، طريق أنس بن مالك', 'deed_no': '410556778899', 'commission_pct': 5,
    });
    final flats = <int>[];
    for (var i = 1; i <= 12; i++) {
      flats.add(await Db.save('units', {
        'property_id': p1, 'name': 'شقة ${100 + i}', 'type': 'apartment', 'floor': '${(i + 2) ~/ 3}',
        'rent': 30000 + (i % 3) * 5000, 'every_months': 6, 'rooms': 3, 'bathrooms': 2, 'kitchens': 1,
      }));
    }
    final shops = <int>[];
    for (var i = 1; i <= 6; i++) {
      shops.add(await Db.save('units', {'property_id': p2, 'name': 'محل $i', 'type': 'shop', 'rent': 60000 + i * 5000, 'every_months': 3}));
    }
    final names = [
      ('أحمد سعد العتيبي', '0551110001'), ('فهد ناصر الدوسري', '0551110002'), ('محمد علي الشهري', '0551110003'),
      ('خالد إبراهيم الزهراني', '0551110004'), ('ريم سلطان المطيري', '0551110005'),
    ];
    final tenants = [
      for (final n in names) await Db.save('tenants', {'name': n.$1, 'mobile': n.$2, 'id_type': 'national_id', 'id_number': '10${n.$2.substring(4)}', 'nationality': 'سعودي'}),
    ];
    final shopTenant = await Db.save('tenants', {'name': 'مؤسسة نور التجارية', 'mobile': '0552220001', 'id_type': 'cr', 'id_number': '1010998877', 'tax_number': '311111111100003'});
    final shopTenant2 = await Db.save('tenants', {'name': 'شركة الأفق للاتصالات', 'mobile': '0552220002', 'id_type': 'cr', 'id_number': '1010776655', 'tax_number': '322222222200003'});

    final day = today();
    Future<int> lease(int prop, int unit, int tenant, DateTime start, double rent, int every,
        {String purpose = 'residential', double commission = 0, VatMode vat = VatMode.none}) async {
      final t = LeaseTerms(start: start, months: 12, every: every, annualRent: rent, commissionAnnual: commission, vatMode: vat, vatRate: vat == VatMode.none ? 0 : 15);
      return Db.addLease({
        'property_id': prop, 'unit_id': unit, 'tenant_id': tenant, 'sign_date': dbDate(start), 'start': dbDate(start),
        'end': dbDate(leaseEnd(start, 12)), 'months': 12, 'purpose': purpose, 'annual_rent': rent, 'every_months': every,
        'commission_annual': commission, 'vat_mode': vat.name, 'vat_rate': vat == VatMode.none ? 0 : 15,
        'created': DateTime.now().toIso8601String(),
      }, buildSchedule(t));
    }

    Future<void> pay(int leaseId, int count, DateTime on) async {
      final plan = await Db.installments(leaseId);
      final amount = plan.take(count).fold(0.0, (a, i) => a + i.amount);
      final l = await Db.lease(leaseId);
      await Invoicing.receive({'date': dbDate(on), 'lease_id': leaseId, 'tenant_id': l!['tenant_id'], 'amount': amount, 'method': 'transfer'},
          allocate(plan, amount));
    }

    // Residential leases: one overdue, one due soon, the rest paid up.
    final l1 = await lease(p1, flats[0], tenants[0], DateTime(day.year, 3, 1), 30000, 6);
    await pay(l1, 1, DateTime(day.year, 3, 1));
    final l2 = await lease(p1, flats[1], tenants[1], DateTime(day.year, 6, 25), 35000, 6);
    await pay(l2, 1, DateTime(day.year, 6, 25));
    final l3 = await lease(p1, flats[2], tenants[2], DateTime(day.year, 8, 1), 40000, 6);
    await pay(l3, 1, DateTime(day.year, 8, 1));
    final l4 = await lease(p1, flats[3], tenants[3], DateTime(day.year, 10, 1), 30000, 12);
    await pay(l4, 1, DateTime(day.year, 10, 1));
    await lease(p1, flats[4], tenants[4], DateTime(day.year, 11, 15), 35000, 6);
    // Commercial leases with VAT on rent and commission.
    final s1 = await lease(p2, shops[0], shopTenant, DateTime(day.year, 1, 1), 65000, 3, purpose: 'commercial', commission: 3250, vat: VatMode.both);
    await pay(s1, 3, DateTime(day.year, 7, 2));
    final s2 = await lease(p2, shops[1], shopTenant2, DateTime(day.year, 6, 1), 70000, 3, purpose: 'commercial', commission: 3500, vat: VatMode.both);
    await pay(s2, 2, DateTime(day.year, 9, 1));

    await Db.save('vouchers', {'date': dbDate(DateTime(day.year, 11, 20)), 'category': 'maintenance', 'payee': 'مؤسسة الصيانة الذهبية', 'amount': 1850, 'method': 'cash', 'property_id': p1, 'charge_owner': 1});
    await Db.save('vouchers', {'date': dbDate(DateTime(day.year, 12, 1)), 'category': 'electricity', 'payee': 'الشركة السعودية للكهرباء', 'amount': 920, 'method': 'transfer', 'property_id': p2, 'charge_owner': 1});
    await Db.save('maintenance', {'date': dbDate(day), 'title': 'تسريب مياه في المطبخ', 'property_id': p1, 'unit_id': flats[2], 'tenant_id': tenants[2], 'status': 'open'});
    await Db.save('maintenance', {'date': dbDate(DateTime(day.year, 11, 2)), 'title': 'صيانة مكيف', 'property_id': p1, 'unit_id': flats[0], 'status': 'done', 'cost': 450});
    final c = await Db.save('custodians', {'name': 'عبدالرحمن الموظف', 'phone': '0553330001'});
    await Db.save('custody_moves', {'date': dbDate(DateTime(day.year, 12, 1)), 'custodian_id': c, 'kind': 'issue', 'amount': 3000});
    await Db.save('custody_moves', {'date': dbDate(DateTime(day.year, 12, 5)), 'custodian_id': c, 'kind': 'expense', 'amount': 650, 'property_id': p1, 'note': 'أدوات سباكة'});
    await Db.save('owner_payouts', {'date': dbDate(DateTime(day.year, 9, 5)), 'owner_id': o2, 'amount': 120000, 'method': 'transfer'});
    await Db.close();
  });
}
