import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:quantum_aqar/app_state.dart';
import 'package:quantum_aqar/db.dart';
import 'package:quantum_aqar/lease_logic.dart';
import 'package:quantum_aqar/web/server.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Web access end to end: the page, the PIN, and the main actions through the
/// JSON API on a real SQLite file (records, a lease, a receipt, PDFs, a report,
/// settings and the backup).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // real sockets, not the test binding's fake client
  late String base;
  final client = HttpClient();
  String? cookie;

  Future<(int, List<int>, HttpClientResponse)> call(String path, {Object? body, bool header = true, bool auth = true}) async {
    final r = body == null ? await client.getUrl(Uri.parse('$base$path')) : await client.postUrl(Uri.parse('$base$path'));
    if (header) r.headers.set('X-QA', '1');
    if (auth && cookie != null) r.headers.set('Cookie', cookie!);
    if (body != null) {
      r.headers.contentType = ContentType.json;
      r.add(utf8.encode(jsonEncode(body)));
    }
    final res = await r.close();
    final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    return (res.statusCode, bytes, res);
  }

  Future<dynamic> json(String path, {Object? body}) async {
    final (code, bytes, _) = await call(path, body: body);
    final v = jsonDecode(utf8.decode(bytes));
    expect(code, 200, reason: '$path: $v');
    return v;
  }

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = '${Directory.systemTemp.path}/aqar_web_test.db';
    final f = File(Db.overridePath!);
    if (f.existsSync()) f.deleteSync();
    await app.load();
    await app.set('lang', 'en');
    await app.set('office_name', 'Web Test Office');
    await WebServer.start();
    base = 'http://127.0.0.1:${WebServer.port}';
  });

  tearDownAll(() async {
    await WebServer.stop();
    client.close(force: true);
  });

  test('the page loads, and the API needs the PIN', () async {
    final (code, page, _) = await call('/', auth: false);
    expect(code, 200);
    expect(utf8.decode(page), contains('Web Test Office'));
    expect((await call('/api/home', auth: false)).$1, 401);
    expect((await call('/api/login', body: {'pin': '000000'}, auth: false)).$1, 403);
    expect((await call('/api/login', body: {'pin': WebServer.pin}, header: false)).$1, 403);
    final (ok, _, res) = await call('/api/login', body: {'pin': WebServer.pin});
    expect(ok, 200);
    cookie = res.headers.value('set-cookie')!.split(';').first;
    expect((await json('/api/home'))['units'], 0);
  });

  test('records, a lease, a receipt, papers, a report and settings', () async {
    final spec = await json('/api/spec?table=properties');
    expect((spec['fields'] as List).map((f) => f['key']), contains('owner_id'));
    expect((await call('/api/spec?table=settings')).$1, 404);

    final owner = (await json('/api/save', body: {'table': 'owners', 'row': {'name': 'Saleh'}}))['id'];
    final prop = (await json('/api/save', body: {
      'table': 'properties',
      'row': {'name': 'Olaya', 'owner_id': owner, 'commission_pct': '2.5'}
    }))['id'];
    final unit = (await json('/api/save', body: {'table': 'units', 'row': {'property_id': prop, 'name': 'Flat 1', 'rent': '٣٠٠٠٠'}}))['id'];
    expect((await json('/api/record?table=units&id=$unit'))['rent'], 30000);
    final tenant = (await json('/api/save', body: {'table': 'tenants', 'row': {'name': 'Nour'}}))['id'];
    final (bad, _, _) = await call('/api/save', body: {'table': 'tenants', 'row': {'name': ''}});
    expect(bad, 400);
    expect((await json('/api/list?table=units&property_id=$prop')).length, 1);

    final start = dbDate(DateTime(today().year, 1, 1));
    final lease = {
      'property_id': prop, 'unit_id': unit, 'tenant_id': tenant, 'start': start, 'months': 12,
      'every_months': 6, 'annual_rent': 30000, 'vat_mode': 'none',
    };
    final plan = await json('/api/lease/preview', body: lease);
    expect((plan as List).map((i) => i['amount']), [15000, 15000]);
    final leaseId = (await json('/api/lease', body: lease))['id'];
    final detail = await json('/api/lease?id=$leaseId');
    expect(detail['lease']['tenant'], 'Nour');
    expect((await json('/api/rent_status')).length, greaterThan(0));

    final (tooMuch, _, _) = await call('/api/receipt', body: {'lease_id': leaseId, 'amount': 40000});
    expect(tooMuch, 400);
    final rc = await json('/api/receipt', body: {'lease_id': leaseId, 'amount': 15000, 'method': 'cash', 'date': start});
    expect((await json('/api/lease?id=$leaseId'))['plan'][0]['left'], 0);
    expect((await json('/api/receipts')).first['id'], rc['id']);

    for (final path in ['/api/lease/pdf?id=$leaseId', '/api/receipt/pdf?id=${rc['id']}', '/api/report/pdf?kind=occupancy']) {
      final (code, bytes, res) = await call(path);
      expect(code, 200, reason: path);
      expect(res.headers.contentType?.mimeType, 'application/pdf');
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    }
    final report = await json('/api/report?kind=tenantStatement&party=$tenant&from=$start');
    expect(report['subtitle'], 'Nour');
    expect((await call('/api/report?kind=tenantStatement')).$1, 400);

    await json('/api/settings', body: {'office_phone': '0112345678', 'lang': 'ar'});
    expect(app.get('office_phone'), '0112345678');
    expect(app.lang, 'en'); // language stays on the device

    final (code, backup, _) = await call('/api/backup');
    expect(code, 200);
    expect(latin1.decode(backup.sublist(0, 15)), 'SQLite format 3');

    await json('/api/receipt/void', body: {'id': rc['id']});
    expect((await json('/api/lease?id=$leaseId'))['plan'][0]['paid'], 0);
    await json('/api/lease/terminate', body: {'id': leaseId, 'date': dbDate(today())});
    expect((await json('/api/lease?id=$leaseId'))['lease']['status'], 'terminated');
  });
}
