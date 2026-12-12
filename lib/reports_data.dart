import 'app_state.dart';
import 'db.dart';
import 'lease_logic.dart';
import 'print/a4.dart';

/// Every report the app prints. Each one is built as A4 tables, so the
/// screen and the printed paper show the same thing.
enum Reports {
  tenantStatement(needsPeriod: true, party: 'tenant'),
  ownerStatement(needsPeriod: true, party: 'owner'),
  incomeExpenses(needsPeriod: true),
  netPerProperty(needsPeriod: true),
  overdue(),
  occupancy(),
  expiring(),
  vat(needsPeriod: true),
  custody(needsPeriod: true),
  maintenance(needsPeriod: true);

  const Reports({this.needsPeriod = false, this.party});
  final bool needsPeriod;

  /// 'tenant' or 'owner' when the report is about one of them.
  final String? party;

  String get key => switch (this) {
        tenantStatement => 'tenant_statement',
        ownerStatement => 'owner_statement',
        incomeExpenses => 'income_expenses',
        netPerProperty => 'net_per_property',
        overdue => 'overdue_rents',
        occupancy => 'occupancy',
        expiring => 'expiring_leases',
        vat => 'vat_report',
        custody => 'cash_custody',
        maintenance => 'maintenance_report',
      };
}

class ReportData {
  final String title;
  final String? subtitle; // the tenant or owner the report is about
  final List<A4Table> tables;
  final List<(String, String)> totals;
  const ReportData(this.title, {this.subtitle, this.tables = const [], this.totals = const []});
}

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;
String _s(Object? v) => v == null ? '' : '$v';
String _d(Object? v) => app.date(parseDbDate(v));
String _m(num v) => app.money(v);

/// Money collected in [from, to): each receipt line split into rent,
/// commission, VAT and other charges in proportion to its installment.
Future<List<Rec>> collectedLines(DateTime from, DateTime to, {String where = '1', List<Object?> args = const []}) async {
  final rows = await Db.rows('''SELECT rl.amount, r.date, r.id AS receipt_id, i.amount AS inst_amount, i.rent, i.commission, i.vat,
        l.id AS lease_id, l.property_id, l.tenant_id, p.name AS property, p.owner_id, p.commission_pct, p.commission_fixed,
        u.name AS unit, t.name AS tenant
      FROM receipt_lines rl JOIN receipts r ON r.id=rl.receipt_id JOIN installments i ON i.id=rl.installment_id
      JOIN leases l ON l.id=i.lease_id JOIN properties p ON p.id=l.property_id JOIN units u ON u.id=l.unit_id
      JOIN tenants t ON t.id=l.tenant_id
      WHERE r.voided=0 AND r.date>=? AND r.date<? AND $where ORDER BY r.date, r.id''', [dbDate(from), dbDate(to), ...args]);
  return [
    for (final r in rows)
      () {
        final share = _n(r['inst_amount']) <= 0 ? 0.0 : _n(r['amount']) / _n(r['inst_amount']);
        final rent = r2(_n(r['rent']) * share), commission = r2(_n(r['commission']) * share), vat = r2(_n(r['vat']) * share);
        return {...r, 'rent_part': rent, 'commission_part': commission, 'vat_part': vat, 'other_part': r2(_n(r['amount']) - rent - commission - vat)};
      }()
  ];
}

double _sum(Iterable<Rec> rows, String k) => r2(rows.fold(0.0, (a, r) => a + _n(r[k])));

Future<ReportData> buildReport(Reports kind, {DateTime? from, DateTime? to, int? partyId}) async {
  final day = today();
  final f = from ?? DateTime(day.year), t = to ?? DateTime(day.year + 1);
  final title = tr(kind.key);
  switch (kind) {
    case Reports.tenantStatement:
      final tenant = await Db.row('tenants', partyId ?? 0);
      final inst = await Db.rows('''SELECT i.*, l.no AS lease_no, p.name AS property, u.name AS unit FROM installments i
          JOIN leases l ON l.id=i.lease_id JOIN properties p ON p.id=l.property_id JOIN units u ON u.id=l.unit_id
          WHERE l.tenant_id=? AND i.due>=? AND i.due<? ORDER BY i.due''', [partyId, dbDate(f), dbDate(t)]);
      final rec = await Db.rows("SELECT * FROM receipts WHERE tenant_id=? AND voided=0 AND date>=? AND date<? ORDER BY date",
          [partyId, dbDate(f), dbDate(t)]);
      final due = _sum(inst, 'amount'), paid = _sum(inst, 'paid');
      return ReportData(title, subtitle: _s(tenant?['name']), tables: [
        A4Table(
          caption: tr('installments'),
          headers: [tr('lease_no'), tr('unit'), tr('due_date'), tr('amount'), tr('paid'), tr('remaining')],
          flex: const [2, 4, 3, 3, 3, 3],
          numeric: const {3, 4, 5},
          rows: [
            for (final i in inst)
              ['${i['lease_no']}', '${i['property']} / ${i['unit']}', _d(i['due']), _m(_n(i['amount'])), _m(_n(i['paid'])), _m(r2(_n(i['amount']) - _n(i['paid'])))]
          ],
          total: [tr('total'), '', '', _m(due), _m(paid), _m(r2(due - paid))],
        ),
        A4Table(
          caption: tr('receipts'),
          headers: [tr('number'), tr('date'), tr('method'), tr('amount')],
          flex: const [2, 3, 3, 3],
          numeric: const {3},
          rows: [for (final r in rec) ['#${r['id']}', _d(r['date']), tr(_s(r['method'])), _m(_n(r['amount']))]],
          total: [tr('total'), '', '', _m(_sum(rec, 'amount'))],
        ),
      ], totals: [
        (tr('total_due'), _m(due)),
        (tr('paid'), _m(paid)),
        (tr('remaining'), _m(r2(due - paid))),
      ]);

    case Reports.ownerStatement:
      final owner = await Db.row('owners', partyId ?? 0);
      final lines = await collectedLines(f, t, where: 'p.owner_id=?', args: [partyId]);
      // The office's management fee on the rent it collects for the owner.
      double fee(Rec r) => r2(_n(r['rent_part']) * _n(r['commission_pct']) / 100);
      final rent = _sum(lines, 'rent_part');
      final fees = r2(lines.fold(0.0, (a, r) => a + fee(r)));
      final exp = await Db.rows('''SELECT v.*, p.name AS property FROM vouchers v JOIN properties p ON p.id=v.property_id
          WHERE p.owner_id=? AND v.charge_owner=1 AND v.voided=0 AND v.date>=? AND v.date<? ORDER BY v.date''', [partyId, dbDate(f), dbDate(t)]);
      final pay = await Db.rows('SELECT * FROM owner_payouts WHERE owner_id=? AND date>=? AND date<? ORDER BY date', [partyId, dbDate(f), dbDate(t)]);
      final expenses = _sum(exp, 'amount'), paidOut = _sum(pay, 'amount');
      final due = r2(rent - fees - expenses);
      return ReportData(title, subtitle: _s(owner?['name']), tables: [
        A4Table(
          caption: tr('rent_collected'),
          headers: [tr('date'), tr('unit'), tr('tenant'), tr('rent'), tr('management_fee')],
          flex: const [3, 4, 4, 3, 3],
          numeric: const {3, 4},
          rows: [
            for (final r in lines.where((r) => _n(r['rent_part']) > 0))
              [_d(r['date']), '${r['property']} / ${r['unit']}', _s(r['tenant']), _m(_n(r['rent_part'])), _m(fee(r))]
          ],
          total: [tr('total'), '', '', _m(rent), _m(fees)],
        ),
        A4Table(
          caption: tr('expenses_charged'),
          headers: [tr('date'), tr('property'), tr('category'), tr('amount')],
          flex: const [3, 4, 4, 3],
          numeric: const {3},
          rows: [for (final v in exp) [_d(v['date']), _s(v['property']), tr(_s(v['category'])), _m(_n(v['amount']))]],
          total: [tr('total'), '', '', _m(expenses)],
        ),
        A4Table(
          caption: tr('owner_payouts'),
          headers: [tr('date'), tr('method'), tr('reference'), tr('amount')],
          flex: const [3, 3, 4, 3],
          numeric: const {3},
          rows: [for (final p in pay) [_d(p['date']), tr(_s(p['method'])), _s(p['ref']), _m(_n(p['amount']))]],
          total: [tr('total'), '', '', _m(paidOut)],
        ),
      ], totals: [
        (tr('rent_collected'), _m(rent)),
        (tr('management_fee'), minus(fees)),
        (tr('expenses_charged'), minus(expenses)),
        (tr('net_for_owner'), _m(due)),
        (tr('owner_payouts'), minus(paidOut)),
        (tr('balance_due_to_owner'), _m(r2(due - paidOut))),
      ]);

    case Reports.incomeExpenses:
      final lines = await collectedLines(f, t);
      final other = await Db.rows("SELECT * FROM receipts WHERE lease_id IS NULL AND voided=0 AND date>=? AND date<?", [dbDate(f), dbDate(t)]);
      final exp = await Db.rows('''SELECT category, SUM(amount) AS amount FROM vouchers WHERE voided=0 AND date>=? AND date<?
          GROUP BY category ORDER BY amount DESC''', [dbDate(f), dbDate(t)]);
      final income = [
        (tr('rent'), _sum(lines, 'rent_part')),
        (tr('commission'), _sum(lines, 'commission_part')),
        (tr('vat'), _sum(lines, 'vat_part')),
        (tr('other_charges'), _sum(lines, 'other_part')),
        (tr('other_receipts'), _sum(other, 'amount')),
      ];
      final inTotal = r2(income.fold(0.0, (a, e) => a + e.$2)), outTotal = _sum(exp, 'amount');
      return ReportData(title, tables: [
        A4Table(
          caption: tr('income'),
          headers: [tr('item'), tr('amount')],
          flex: const [6, 3],
          numeric: const {1},
          rows: [for (final e in income) [e.$1, _m(e.$2)]],
          total: [tr('total'), _m(inTotal)],
        ),
        A4Table(
          caption: tr('expenses'),
          headers: [tr('category'), tr('amount')],
          flex: const [6, 3],
          numeric: const {1},
          rows: [for (final e in exp) [tr(_s(e['category']).isEmpty ? 'other' : _s(e['category'])), _m(_n(e['amount']))]],
          total: [tr('total'), _m(outTotal)],
        ),
      ], totals: [
        (tr('income'), _m(inTotal)),
        (tr('expenses'), minus(outTotal)),
        (tr('net'), _m(r2(inTotal - outTotal))),
      ]);

    case Reports.netPerProperty:
      final props = await Db.rows('SELECT id, name FROM properties ORDER BY name');
      final lines = await collectedLines(f, t);
      final exp = await Db.rows('SELECT property_id, SUM(amount) AS amount FROM vouchers WHERE voided=0 AND date>=? AND date<? GROUP BY property_id',
          [dbDate(f), dbDate(t)]);
      final rows = <List<String>>[];
      var ti = 0.0, te = 0.0;
      for (final p in props) {
        final inc = _sum(lines.where((l) => l['property_id'] == p['id']), 'rent_part');
        final e = _n(exp.where((x) => x['property_id'] == p['id']).firstOrNull?['amount']);
        ti += inc;
        te += e;
        rows.add([_s(p['name']), _m(inc), _m(e), _m(r2(inc - e))]);
      }
      return ReportData(title, tables: [
        A4Table(
          headers: [tr('property'), tr('rent_collected'), tr('expenses'), tr('net')],
          flex: const [5, 3, 3, 3],
          numeric: const {1, 2, 3},
          rows: rows,
          total: [tr('total'), _m(r2(ti)), _m(r2(te)), _m(r2(ti - te))],
        ),
      ]);

    case Reports.overdue:
      final inst = await Db.rows('''SELECT i.*, l.no AS lease_no, t.name AS tenant, t.mobile, p.name AS property, u.name AS unit
          FROM installments i JOIN leases l ON l.id=i.lease_id JOIN tenants t ON t.id=l.tenant_id
          JOIN properties p ON p.id=l.property_id JOIN units u ON u.id=l.unit_id
          WHERE l.status='active' AND i.paid < i.amount - 0.004 AND i.due<? ORDER BY t.name, i.due''', [dbDate(day)]);
      final total = r2(inst.fold(0.0, (a, i) => a + _n(i['amount']) - _n(i['paid'])));
      return ReportData(title, tables: [
        A4Table(
          headers: [tr('tenant'), tr('mobile'), tr('unit'), tr('due_date'), tr('days'), tr('remaining')],
          flex: const [4, 3, 4, 3, 2, 3],
          numeric: const {4, 5},
          rows: [
            for (final i in inst)
              [_s(i['tenant']), _s(i['mobile']), '${i['property']} / ${i['unit']}', _d(i['due']),
                '${day.difference(parseDbDate(i['due'])!).inDays}', _m(r2(_n(i['amount']) - _n(i['paid'])))]
          ],
          total: [tr('total'), '', '', '', '', _m(total)],
        ),
      ], totals: [(tr('total_overdue'), _m(total))]);

    case Reports.occupancy:
      final units = await Db.rows('''SELECT u.*, p.name AS property, t.name AS tenant, l.end AS lease_end, l.annual_rent
          FROM units u JOIN properties p ON p.id=u.property_id
          LEFT JOIN leases l ON l.unit_id=u.id AND l.status='active' LEFT JOIN tenants t ON t.id=l.tenant_id
          ORDER BY p.name, u.id''');
      final rented = units.where((u) => u['tenant'] != null).length;
      return ReportData(title, tables: [
        A4Table(
          headers: [tr('property'), tr('unit'), tr('status'), tr('tenant'), tr('ends'), tr('annual_rent')],
          flex: const [4, 3, 2, 4, 3, 3],
          numeric: const {5},
          rows: [
            for (final u in units)
              [_s(u['property']), _s(u['name']), tr(u['tenant'] == null ? 'vacant' : 'rented'), _s(u['tenant']),
                _d(u['lease_end']), _m(_n(u['tenant'] == null ? u['rent'] : u['annual_rent']))]
          ],
        ),
      ], totals: [
        (tr('units'), '${units.length}'),
        (tr('rented'), '$rented'),
        (tr('vacant'), '${units.length - rented}'),
      ]);

    case Reports.expiring:
      final leases = await Db.rows("${Db.leaseSelect} WHERE l.status='active' AND l.end<? ORDER BY l.end",
          [dbDate(day.add(const Duration(days: 61)))]);
      return ReportData(title, tables: [
        A4Table(
          headers: [tr('lease_no'), tr('tenant'), tr('mobile'), tr('unit'), tr('ends'), tr('annual_rent')],
          flex: const [2, 4, 3, 4, 3, 3],
          numeric: const {5},
          rows: [
            for (final l in leases)
              [_s(l['no']), _s(l['tenant']), _s(l['tenant_mobile']), '${l['property']} / ${l['unit']}', _d(l['end']), _m(_n(l['annual_rent']))]
          ],
        ),
      ]);

    case Reports.vat:
      final inv = await Db.rows('SELECT * FROM invoices WHERE date>=? AND date<? ORDER BY id',
          [f.toIso8601String(), t.toIso8601String()]);
      double sign(Rec r) => r['type'] == '381' ? -1 : 1;
      final net = r2(inv.fold(0.0, (a, r) => a + sign(r) * _n(r['net'])));
      final vat = r2(inv.fold(0.0, (a, r) => a + sign(r) * _n(r['vat'])));
      return ReportData(title, tables: [
        A4Table(
          headers: [tr('number'), tr('date'), tr('customer'), tr('net'), tr('vat'), tr('total')],
          flex: const [3, 3, 4, 3, 3, 3],
          numeric: const {3, 4, 5},
          rows: [
            for (final r in inv)
              [r['type'] == '381' ? 'CN-${r['id']}' : 'INV-${r['id']}', app.date(DateTime.parse(_s(r['date']))), _s(r['buyer']),
                _m(sign(r) * _n(r['net'])), _m(sign(r) * _n(r['vat'])), _m(sign(r) * _n(r['total']))]
          ],
          total: [tr('total'), '', '', _m(net), _m(vat), _m(r2(net + vat))],
        ),
      ], totals: [
        (tr('total_before_vat'), _m(net)),
        (tr('vat_due'), _m(vat)),
      ]);

    case Reports.custody:
      final people = await Db.rows('SELECT * FROM custodians ORDER BY name');
      final moves = await Db.rows('''SELECT m.*, c.name AS custodian, p.name AS property FROM custody_moves m
          JOIN custodians c ON c.id=m.custodian_id LEFT JOIN properties p ON p.id=m.property_id
          WHERE m.date>=? AND m.date<? ORDER BY m.date''', [dbDate(f), dbDate(t)]);
      final all = await Db.rows('SELECT custodian_id, kind, amount FROM custody_moves');
      double bal(Object? id) => r2(all.where((m) => m['custodian_id'] == id).fold(0.0, (a, m) => a + (m['kind'] == 'issue' ? 1 : -1) * _n(m['amount'])));
      return ReportData(title, tables: [
        A4Table(
          caption: tr('custodians'),
          headers: [tr('name'), tr('open_balance')],
          flex: const [6, 3],
          numeric: const {1},
          rows: [for (final c in people) [_s(c['name']), _m(bal(c['id']))]],
          total: [tr('total'), _m(r2(people.fold(0.0, (a, c) => a + bal(c['id']))))],
        ),
        A4Table(
          caption: tr('custody_moves'),
          headers: [tr('date'), tr('custodian'), tr('move_kind'), tr('property'), tr('amount')],
          flex: const [3, 4, 3, 4, 3],
          numeric: const {4},
          rows: [for (final m in moves) [_d(m['date']), _s(m['custodian']), tr(_s(m['kind'])), _s(m['property']), _m(_n(m['amount']))]],
        ),
      ]);

    case Reports.maintenance:
      final rows = await Db.rows('''SELECT m.*, p.name AS property, u.name AS unit FROM maintenance m
          LEFT JOIN properties p ON p.id=m.property_id LEFT JOIN units u ON u.id=m.unit_id
          WHERE m.date>=? AND m.date<? ORDER BY m.date''', [dbDate(f), dbDate(t)]);
      return ReportData(title, tables: [
        A4Table(
          headers: [tr('date'), tr('request_title'), tr('unit'), tr('status'), tr('cost')],
          flex: const [3, 5, 4, 3, 3],
          numeric: const {4},
          rows: [
            for (final m in rows)
              [_d(m['date']), _s(m['title']), [m['property'], m['unit']].where((e) => e != null).join(' / '), tr(_s(m['status'])), _m(_n(m['cost']))]
          ],
          total: [tr('total'), '', '', '', _m(_sum(rows, 'cost'))],
        ),
      ]);
  }
}
