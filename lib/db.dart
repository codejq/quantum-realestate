import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'lease_logic.dart';

typedef Rec = Map<String, Object?>;

/// Everything lives in one local SQLite file. Nothing leaves the device
/// except ZATCA reporting, which the user starts.
class Db {
  Db._();
  static Database? _db;
  static const _name = 'quantum_aqar.db';

  /// Tests point this at an in-memory database.
  static String? overridePath;

  static Future<String> path() async => overridePath ?? p.join(await getDatabasesPath(), _name);

  static Future<Database> get db async => _db ??= await _open();

  static Future<Database> _open() async {
    return openDatabase(await path(), version: 1, onConfigure: (d) async {
      await d.execute('PRAGMA foreign_keys = ON');
    }, onCreate: (d, v) async {
      final b = d.batch();
      for (final sql in schema) {
        b.execute(sql);
      }
      for (final t in ['building', 'villa', 'land', 'shop', 'farm', 'rest_house', 'warehouse']) {
        b.insert('property_types', {'name': t});
      }
      for (final t in ['apartment', 'shop', 'office', 'studio', 'villa', 'annex', 'warehouse', 'room']) {
        b.insert('unit_types', {'name': t});
      }
      await b.commit(noResult: true);
    });
  }

  static const schema = [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE property_types(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)',
    'CREATE TABLE unit_types(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)',
    '''CREATE TABLE owners(
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, id_number TEXT, mobile TEXT, phone2 TEXT,
      nationality TEXT, tax_number TEXT, email TEXT, address TEXT, note TEXT)''',
    '''CREATE TABLE owner_banks(
      id INTEGER PRIMARY KEY AUTOINCREMENT, owner_id INTEGER NOT NULL REFERENCES owners(id) ON DELETE CASCADE,
      bank TEXT NOT NULL, iban TEXT, holder TEXT)''',
    '''CREATE TABLE properties(
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, type TEXT, address TEXT, city TEXT,
      owner_id INTEGER REFERENCES owners(id), commission_pct REAL NOT NULL DEFAULT 0,
      commission_fixed REAL NOT NULL DEFAULT 0, insurance_to TEXT NOT NULL DEFAULT 'office',
      water_to TEXT NOT NULL DEFAULT 'office', tax_to TEXT NOT NULL DEFAULT 'office',
      rent_for TEXT NOT NULL DEFAULT 'owner', deed_no TEXT, electricity_no TEXT, note TEXT)''',
    '''CREATE TABLE units(
      id INTEGER PRIMARY KEY AUTOINCREMENT, property_id INTEGER NOT NULL REFERENCES properties(id) ON DELETE CASCADE,
      name TEXT NOT NULL, type TEXT, floor TEXT, rooms INTEGER NOT NULL DEFAULT 0, kitchens INTEGER NOT NULL DEFAULT 0,
      bathrooms INTEGER NOT NULL DEFAULT 0, ac TEXT, rent REAL NOT NULL DEFAULT 0, every_months INTEGER NOT NULL DEFAULT 6,
      electricity_no TEXT, water_no TEXT, note TEXT)''',
    '''CREATE TABLE tenants(
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, id_type TEXT, id_number TEXT, id_issuer TEXT,
      id_date TEXT, nationality TEXT, mobile TEXT, email TEXT, work TEXT, work_address TEXT, tax_number TEXT,
      representative TEXT, guarantor_name TEXT, guarantor_phone TEXT, guarantor_address TEXT, note TEXT)''',
    '''CREATE TABLE leases(
      id INTEGER PRIMARY KEY AUTOINCREMENT, no TEXT, property_id INTEGER NOT NULL REFERENCES properties(id),
      unit_id INTEGER NOT NULL REFERENCES units(id), tenant_id INTEGER NOT NULL REFERENCES tenants(id),
      sign_date TEXT NOT NULL, start TEXT NOT NULL, end TEXT NOT NULL, months INTEGER NOT NULL,
      purpose TEXT NOT NULL DEFAULT 'residential', annual_rent REAL NOT NULL, increase_pct REAL NOT NULL DEFAULT 0,
      every_months INTEGER NOT NULL DEFAULT 6, deposit REAL NOT NULL DEFAULT 0,
      commission_annual REAL NOT NULL DEFAULT 0, commission_fixed REAL NOT NULL DEFAULT 0,
      water REAL NOT NULL DEFAULT 0, services REAL NOT NULL DEFAULT 0, vat_mode TEXT NOT NULL DEFAULT 'none',
      vat_rate REAL NOT NULL DEFAULT 0, electricity_reading TEXT, terms TEXT,
      status TEXT NOT NULL DEFAULT 'active', ended_on TEXT, renewed_from INTEGER, note TEXT, created TEXT)''',
    'CREATE INDEX idx_leases_unit ON leases(unit_id)',
    '''CREATE TABLE installments(
      id INTEGER PRIMARY KEY AUTOINCREMENT, lease_id INTEGER NOT NULL REFERENCES leases(id) ON DELETE CASCADE,
      seq INTEGER NOT NULL, due TEXT NOT NULL, rent REAL NOT NULL DEFAULT 0, commission REAL NOT NULL DEFAULT 0,
      water REAL NOT NULL DEFAULT 0, services REAL NOT NULL DEFAULT 0, deposit REAL NOT NULL DEFAULT 0,
      vat REAL NOT NULL DEFAULT 0, amount REAL NOT NULL, paid REAL NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_installments_due ON installments(due)',
    '''CREATE TABLE receipts(
      id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, lease_id INTEGER REFERENCES leases(id),
      tenant_id INTEGER REFERENCES tenants(id), payer TEXT, amount REAL NOT NULL, method TEXT NOT NULL DEFAULT 'cash',
      ref TEXT, note TEXT, voided INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE receipt_lines(
      id INTEGER PRIMARY KEY AUTOINCREMENT, receipt_id INTEGER NOT NULL REFERENCES receipts(id) ON DELETE CASCADE,
      installment_id INTEGER NOT NULL REFERENCES installments(id), amount REAL NOT NULL)''',
    '''CREATE TABLE invoices(
      id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, lease_id INTEGER, receipt_id INTEGER,
      buyer TEXT, buyer_vat TEXT, lines TEXT NOT NULL, net REAL NOT NULL, vat REAL NOT NULL, total REAL NOT NULL,
      rate REAL NOT NULL, type TEXT NOT NULL DEFAULT '388', ref_id INTEGER, voided INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE zatca_docs(
      id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_id INTEGER NOT NULL, type TEXT NOT NULL,
      uuid TEXT NOT NULL, icv INTEGER NOT NULL, hash TEXT NOT NULL, qr TEXT NOT NULL,
      xml TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', message TEXT, created TEXT NOT NULL)''',
    '''CREATE TABLE vouchers(
      id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, property_id INTEGER REFERENCES properties(id),
      unit_id INTEGER, category TEXT, payee TEXT, amount REAL NOT NULL, method TEXT NOT NULL DEFAULT 'cash',
      charge_owner INTEGER NOT NULL DEFAULT 1, note TEXT, voided INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE owner_payouts(
      id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, owner_id INTEGER NOT NULL REFERENCES owners(id),
      amount REAL NOT NULL, method TEXT NOT NULL DEFAULT 'transfer', ref TEXT, note TEXT)''',
    '''CREATE TABLE maintenance(
      id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, property_id INTEGER REFERENCES properties(id),
      unit_id INTEGER, tenant_id INTEGER, title TEXT NOT NULL, details TEXT, status TEXT NOT NULL DEFAULT 'open',
      cost REAL NOT NULL DEFAULT 0, done_on TEXT)''',
    'CREATE TABLE custodians(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT, note TEXT)',
    '''CREATE TABLE custody_moves(
      id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, custodian_id INTEGER NOT NULL REFERENCES custodians(id),
      kind TEXT NOT NULL, amount REAL NOT NULL, property_id INTEGER, note TEXT)''',
  ];

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Replaces the database with [file] (a backup). Returns false if it is not one.
  static Future<bool> restore(File file) async {
    try {
      final test = await openReadOnlyDatabase(file.path);
      final t = await test.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='leases'");
      await test.close();
      if (t.isEmpty) return false;
    } catch (_) {
      return false;
    }
    await close();
    await file.copy(await path());
    return true;
  }

  // ---------- settings ----------
  static Future<Map<String, String>> settings() async {
    final rows = await (await db).query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] ?? '') as String};
  }

  static Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- generic ----------
  static Future<List<Rec>> rows(String sql, [List<Object?> args = const []]) async =>
      (await db).rawQuery(sql, args);

  static Future<int> exec(String sql, [List<Object?> args = const []]) async => (await db).rawUpdate(sql, args);

  static Future<Rec?> row(String table, int id) async {
    final r = await (await db).query(table, where: 'id=?', whereArgs: [id]);
    return r.isEmpty ? null : r.first;
  }

  /// Inserts [values], or updates the row when it has an id. Returns the id.
  static Future<int> save(String table, Rec values) async {
    final d = await db;
    final v = Map<String, Object?>.from(values);
    final id = v.remove('id') as int?;
    if (id == null) return d.insert(table, v);
    await d.update(table, v, where: 'id=?', whereArgs: [id]);
    return id;
  }

  /// Deletes a row. Returns false when other rows still use it.
  static Future<bool> delete(String table, int id) async {
    try {
      await (await db).delete(table, where: 'id=?', whereArgs: [id]);
      return true;
    } on DatabaseException {
      return false;
    }
  }

  static Future<List<String>> names(String table) async =>
      [for (final r in await rows('SELECT name FROM $table ORDER BY id')) r['name'] as String];

  // ---------- leases ----------
  /// Saves a new lease and its payment schedule in one transaction.
  static Future<int> addLease(Rec lease, List<Installment> plan) async {
    return (await db).transaction((t) async {
      final id = await t.insert('leases', lease);
      if ((lease['no'] ?? '').toString().isEmpty) await t.update('leases', {'no': '$id'}, where: 'id=?', whereArgs: [id]);
      for (final i in plan) {
        await t.insert('installments', {...i.toRow(), 'lease_id': id});
      }
      return id;
    });
  }

  /// Ends a lease early: unpaid future installments are removed.
  static Future<void> terminateLease(int id, DateTime on) async {
    final d = await db;
    final day = dbDate(on);
    await d.transaction((t) async {
      await t.update('leases', {'status': 'terminated', 'ended_on': day}, where: 'id=?', whereArgs: [id]);
      await t.delete('installments', where: 'lease_id=? AND paid=0 AND due>?', whereArgs: [id, day]);
    });
  }

  static Future<List<Installment>> installments(int leaseId) async => [
        for (final r in await rows('SELECT * FROM installments WHERE lease_id=? ORDER BY seq', [leaseId]))
          Installment.fromRow(r)
      ];

  /// A lease with its property, unit, tenant and owner names.
  static const leaseSelect = '''SELECT l.*, p.name AS property, p.address AS property_address, p.city AS city,
      u.name AS unit, u.type AS unit_type, t.name AS tenant, t.mobile AS tenant_mobile, t.tax_number AS tenant_tax_number,
      t.id_number AS tenant_id_number, o.name AS owner,
      o.id_number AS owner_id_number, o.nationality AS owner_nationality, o.mobile AS owner_mobile,
      (SELECT IFNULL(SUM(amount),0) FROM installments WHERE lease_id=l.id) AS total,
      (SELECT IFNULL(SUM(paid),0) FROM installments WHERE lease_id=l.id) AS paid
    FROM leases l JOIN properties p ON p.id=l.property_id JOIN units u ON u.id=l.unit_id
    JOIN tenants t ON t.id=l.tenant_id LEFT JOIN owners o ON o.id=p.owner_id''';

  static Future<Rec?> lease(int id) async {
    final r = await rows('$leaseSelect WHERE l.id=?', [id]);
    return r.isEmpty ? null : r.first;
  }

  // ---------- receipts ----------
  /// Saves a receipt and adds its allocations to the installments' paid amounts.
  static Future<int> addReceipt(Rec receipt, Map<int, double> allocation) async {
    return (await db).transaction((t) async {
      final id = await t.insert('receipts', receipt);
      for (final e in allocation.entries) {
        if (e.value <= 0) continue;
        await t.insert('receipt_lines', {'receipt_id': id, 'installment_id': e.key, 'amount': e.value});
        await t.rawUpdate('UPDATE installments SET paid=ROUND(paid+?,2) WHERE id=?', [e.value, e.key]);
      }
      return id;
    });
  }

  /// Cancels a receipt: its amounts come off the installments again.
  static Future<void> voidReceipt(int id) async {
    await (await db).transaction((t) async {
      final lines = await t.query('receipt_lines', where: 'receipt_id=?', whereArgs: [id]);
      for (final l in lines) {
        await t.rawUpdate('UPDATE installments SET paid=MAX(0,ROUND(paid-?,2)) WHERE id=?', [l['amount'], l['installment_id']]);
      }
      await t.update('receipts', {'voided': 1}, where: 'id=?', whereArgs: [id]);
    });
  }

  static const receiptSelect = '''SELECT r.*, l.no AS lease_no, IFNULL(t.name, r.payer) AS tenant, t.mobile AS tenant_mobile,
      u.name AS unit, p.name AS property
    FROM receipts r LEFT JOIN leases l ON l.id=r.lease_id LEFT JOIN tenants t ON t.id=r.tenant_id
    LEFT JOIN units u ON u.id=l.unit_id LEFT JOIN properties p ON p.id=l.property_id''';

  // ---------- ZATCA ----------
  static Future<int> addZatcaDoc(Rec row) async => (await db).insert('zatca_docs', row);

  static Future<Rec?> zatcaDoc(int invoiceId) async {
    final r = await (await db).query('zatca_docs', where: 'invoice_id=?', whereArgs: [invoiceId]);
    return r.isEmpty ? null : r.first;
  }

  static Future<List<Rec>> zatcaPending() async =>
      (await db).query('zatca_docs', where: "status!='reported'", orderBy: 'icv');

  static Future<void> setZatcaStatus(int id, String status, String message) async {
    await (await db).update('zatca_docs', {'status': status, 'message': message}, where: 'id=?', whereArgs: [id]);
  }
}
