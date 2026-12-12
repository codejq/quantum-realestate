import 'dart:convert';

import '../app_state.dart';
import '../db.dart';
import '../entity.dart';
import '../invoicing.dart';
import '../lease_logic.dart';
import '../print/a4.dart' show A4Table;
import '../print/docs.dart';
import '../reports_data.dart';
import '../screens/invoices.dart' show invoiceSelectSql;
import '../screens/lease_screen.dart' show leaseStatus;
import '../specs.dart';
import '../strings.dart';

/// A file to send back instead of JSON.
class ApiFile {
  final List<int> bytes;
  final String type;
  final String? name;
  const ApiFile(this.bytes, this.type, [this.name]);
}

/// A request the user can fix; [message] is shown on the page.
class ApiError implements Exception {
  final int code;
  final String message;
  ApiError(this.message, [this.code = 400]);
  @override
  String toString() => message;
}

/// The JSON API behind the web page: the same actions as the app's screens,
/// on the same database and with the same rules.
class Api {
  Api._();

  /// The records the page edits with the generic list and form.
  static Map<String, Spec> get specs => {
        for (final s in [
          ownersSpec,
          propertiesSpec,
          unitsSpec,
          tenantsSpec,
          vouchersSpec,
          payoutsSpec,
          maintenanceSpec,
          custodiansSpec,
          custodyMovesSpec,
        ])
          s.table: s,
      };

  /// Settings the web page may change. Language, logo and ZATCA stay on the device.
  static const settingKeys = [
    'office_name', 'office_slogan', 'office_phone', 'office_address', 'office_cr', 'tax_number', //
    'vat_rate', 'currency', 'lease_terms', 'footer',
  ];

  static Future<Object?> handle(String method, String path, Map<String, String> q, Map<String, dynamic> b) async {
    switch ((method, path)) {
      case ('GET', '/api/meta'):
        return meta();
      case ('GET', '/api/home'):
        return _home();
      // ---- generic records
      case ('GET', '/api/spec'):
        return _spec(_specOf(q['table']));
      case ('GET', '/api/list'):
        return _list(_specOf(q['table']), q);
      case ('GET', '/api/record'):
        final s = _specOf(q['table']);
        return await Db.row(s.table, _int(q['id'])) ?? (throw ApiError(tr('not_found'), 404));
      case ('POST', '/api/save'):
        return _save(_specOf(b['table']), b['row']);
      case ('POST', '/api/delete'):
        final s = _specOf(b['table']);
        if (!s.canDelete || !await Db.delete(s.table, _int(b['id']))) throw ApiError(tr('in_use'));
        return {'ok': true};
      case ('GET', '/api/print'):
        final s = _specOf(q['table']);
        if (s.printDoc == null) throw ApiError(tr('not_found'), 404);
        final rows = await Db.rows('SELECT * FROM (${s.listSql}) WHERE id=?', [_int(q['id'])]);
        if (rows.isEmpty) throw ApiError(tr('not_found'), 404);
        return ApiFile(await s.printDoc!(rows.first), 'application/pdf', '${s.table}-${q['id']}.pdf');
      // ---- leases
      case ('GET', '/api/leases'):
        return _leases();
      case ('GET', '/api/lease'):
        return _lease(_int(q['id']));
      case ('GET', '/api/lease/options'):
        return _leaseOptions();
      case ('POST', '/api/lease/preview'):
        final t = _terms(b);
        return [for (final i in buildSchedule(t)) _inst(i)];
      case ('POST', '/api/lease'):
        return _addLease(b);
      case ('POST', '/api/lease/terminate'):
        await Db.terminateLease(_int(b['id']), _date(b['date']) ?? today());
        return {'ok': true};
      case ('GET', '/api/lease/pdf'):
        final id = _int(q['id']);
        final l = await Db.lease(id) ?? (throw ApiError(tr('not_found'), 404));
        return ApiFile(await leaseContractPdf(l, await Db.installments(id)), 'application/pdf', 'lease-${l['no'] ?? id}.pdf');
      // ---- rent status and receipts
      case ('GET', '/api/rent_status'):
        return _rentStatus();
      case ('GET', '/api/receipts'):
        return [for (final r in await Db.rows('${Db.receiptSelect} ORDER BY r.id DESC LIMIT 1000')) _receipt(r)];
      case ('POST', '/api/receipt'):
        return _receive(b);
      case ('POST', '/api/receipt/void'):
        await Invoicing.voidReceipt(_int(b['id']));
        return {'ok': true};
      case ('GET', '/api/receipt/pdf'):
        final rows = await Db.rows('${Db.receiptSelect} WHERE r.id=?', [_int(q['id'])]);
        if (rows.isEmpty) throw ApiError(tr('not_found'), 404);
        return ApiFile(await receiptPdf(rows.first), 'application/pdf', 'receipt-${q['id']}.pdf');
      // ---- tax invoices
      case ('GET', '/api/invoices'):
        return [for (final i in await Db.rows('$invoiceSelectSql ORDER BY i.id DESC LIMIT 500')) _invoice(i)];
      case ('GET', '/api/invoice/pdf'):
        final id = _int(q['id']);
        final rows = await Db.rows('$invoiceSelectSql WHERE i.id=?', [id]);
        if (rows.isEmpty) throw ApiError(tr('not_found'), 404);
        final name = rows.first['type'] == '381' ? 'CN-$id' : 'INV-$id';
        return ApiFile(await invoicePdf(rows.first, zatcaDoc: await Db.zatcaDoc(id)), 'application/pdf', '$name.pdf');
      // ---- reports and settings
      case ('GET', '/api/reports'):
        return [
          for (final k in Reports.values) {'key': k.key, 'kind': k.name, 'period': k.needsPeriod, 'party': k.party},
        ];
      case ('GET', '/api/parties'):
        final table = q['kind'] == 'owner' ? 'owners' : 'tenants';
        return await Db.rows('SELECT id, name FROM $table ORDER BY name');
      case ('GET', '/api/report'):
        final (kind, d) = await _report(q);
        return {
          'title': d.title,
          'subtitle': d.subtitle,
          'period': kind.needsPeriod ? _periodText(q) : null,
          'tables': [for (final t in d.tables) _table(t)],
          'totals': [for (final t in d.totals) [t.$1, t.$2]],
        };
      case ('GET', '/api/report/pdf'):
        final (kind, d) = await _report(q);
        final title = (d.subtitle ?? '').isEmpty ? d.title : '${d.title}: ${d.subtitle}';
        return ApiFile(
            await reportPdf(title, period: kind.needsPeriod ? _periodText(q) : null, tables: d.tables, totals: d.totals),
            'application/pdf',
            '${kind.key}.pdf');
      case ('GET', '/api/settings'):
        return {for (final k in settingKeys) k: app.get(k)};
      case ('POST', '/api/settings'):
        for (final k in settingKeys) {
          if (b.containsKey(k)) await app.set(k, '${b[k] ?? ''}'.trim());
        }
        return meta();
    }
    return null;
  }

  static Map<String, dynamic> decode(List<int> bytes) =>
      bytes.isEmpty ? {} : (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();

  // ------------------------------------------------------------------ helpers

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? (throw ApiError(tr('invalid')));
  static int? _intOrNull(Object? v) => v == null || v == '' ? null : _int(v);
  static double _num(Object? v) {
    if (v is num) return v.toDouble();
    final s = '${v ?? ''}'.trim().replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}').replaceAll('٫', '.');
    return double.tryParse(s.replaceAll(',', '')) ?? 0;
  }

  static String? _text(Object? v) {
    final s = '${v ?? ''}'.trim();
    return s.isEmpty ? null : s;
  }

  static DateTime? _date(Object? v) => parseDbDate(_text(v));

  static Spec _specOf(Object? table) => specs['$table'] ?? (throw ApiError(tr('not_found'), 404));

  static double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

  static Map<String, Object?> meta() => {
        'lang': app.lang,
        'rtl': app.rtl,
        'office': app.officeName.isEmpty ? tr('app') : app.officeName,
        'currency': app.currency,
        'decimals': app.decimals,
        'vatRate': app.vatRate,
        'zatca': app.zatcaEnabled,
        'today': dbDate(today()),
        't': S.all(app.lang),
      };

  static Future<Rec> _home() async {
    final day = dbDate(today());
    final soon = dbDate(today().add(const Duration(days: 31)));
    return (await Db.rows('''SELECT
        (SELECT COUNT(*) FROM properties) AS properties,
        (SELECT COUNT(*) FROM units) AS units,
        (SELECT COUNT(DISTINCT unit_id) FROM leases WHERE status='active') AS rented,
        (SELECT IFNULL(SUM(i.amount-i.paid),0) FROM installments i JOIN leases l ON l.id=i.lease_id
           WHERE l.status='active' AND i.paid < i.amount-0.004 AND i.due<?) AS overdue,
        (SELECT IFNULL(SUM(i.amount-i.paid),0) FROM installments i JOIN leases l ON l.id=i.lease_id
           WHERE l.status='active' AND i.paid < i.amount-0.004 AND i.due>=? AND i.due<?) AS soon''', [day, day, soon]))
        .first;
  }

  // ---- generic records

  static Future<Map<String, Object?>> _spec(Spec s) async => {
        'table': s.table,
        'title': s.title,
        'one': s.one,
        'canDelete': s.canDelete,
        'print': s.printDoc != null,
        'fields': [
          for (final f in s.fields)
            {
              'key': f.key,
              'label': f.label,
              'type': f.type.name,
              'required': f.required,
              'section': f.section,
              'initial': f.type == F.date && f.initial == null ? dbDate(today()) : f.initial,
              if (f.type == F.choice)
                'options': f.choicesTable != null
                    ? [for (final n in await Db.names(f.choicesTable!)) [n, tr(n)]]
                    : [for (final c in f.choices) [c, tr(c)]],
              if (f.type == F.ref)
                'options': [for (final r in await Db.rows(f.refSql!)) [r['id'], '${r['name']}']],
            },
        ],
      };

  static Future<List<Rec>> _list(Spec s, Map<String, String> q) async {
    var sql = 'SELECT * FROM (${s.listSql})';
    final args = <Object?>[];
    // Filters on the record's own columns, such as ?owner_id=3.
    final cols = {for (final f in s.fields) f.key};
    final where = [
      for (final e in q.entries)
        if (cols.contains(e.key)) '${e.key}=?',
    ];
    for (final e in q.entries) {
      if (cols.contains(e.key)) args.add(e.value);
    }
    if (where.isNotEmpty) sql += ' WHERE ${where.join(' AND ')}';
    sql += ' ORDER BY id DESC LIMIT 2000';
    return [
      for (final r in await Db.rows(sql, args))
        {'id': r['id'], 'title': s.titleOf(r), 'subtitle': s.subtitleOf(r), 'tag': _tag(s.table, r)},
    ];
  }

  static List<String>? _tag(String table, Rec r) {
    if (r['voided'] == 1) return [tr('voided'), 'red'];
    if (table == 'maintenance') {
      final st = '${r['status'] ?? 'open'}';
      return [tr(st), st == 'done' ? 'green' : st == 'in_progress' ? 'orange' : 'red'];
    }
    if (table == 'tenants' && _n(r['active']) > 0) return [tr('active'), 'green'];
    if (table == 'custodians') return [app.money(_n(r['balance'])), ''];
    return null;
  }

  static Future<Map<String, Object?>> _save(Spec s, Object? body) async {
    if (body is! Map) throw ApiError(tr('invalid'));
    final row = <String, Object?>{};
    for (final f in s.fields) {
      if (!body.containsKey(f.key)) continue;
      final v = body[f.key];
      final value = switch (f.type) {
        F.number => _text(v) == null ? null : _num(v),
        F.integer => _text(v) == null ? null : _num(v).round(),
        F.check => v == true || v == 1 || v == '1' ? 1 : 0,
        F.ref => _intOrNull(v),
        F.date => _date(v) == null ? null : dbDate(_date(v)!),
        _ => _text(v),
      };
      if (f.required && (value == null || (f.type == F.number && value == 0))) {
        throw ApiError('${tr(f.label)}: ${tr('required')}');
      }
      row[f.key] = value;
    }
    final id = _intOrNull(body['id']);
    if (id != null) row['id'] = id;
    return {'id': await Db.save(s.table, row)};
  }

  // ---- leases

  static Map<String, Object?> _inst(Installment i) => {
        'id': i.id,
        'seq': i.seq,
        'due': dbDate(i.due),
        'rent': i.rent,
        'commission': i.commission,
        'other': r2(i.water + i.services + i.deposit),
        'vat': i.vat,
        'amount': i.amount,
        'paid': i.paid,
        'left': i.left,
        'state': dueState(i, today()).name,
      };

  static Future<List<Rec>> _leases() async {
    final day = today();
    return [
      for (final l in await Db.rows('${Db.leaseSelect} ORDER BY l.id DESC'))
        {
          ...l,
          'state': leaseStatus(l, day),
          'ending_soon': leaseStatus(l, day) == 'active' && parseDbDate(l['end'])!.isBefore(day.add(const Duration(days: 61))),
        },
    ];
  }

  static Future<Map<String, Object?>> _lease(int id) async {
    final l = await Db.lease(id) ?? (throw ApiError(tr('not_found'), 404));
    return {
      'lease': {...l, 'state': leaseStatus(l, today())},
      'plan': [for (final i in await Db.installments(id)) _inst(i)],
      'receipts': [
        for (final r in await Db.rows('${Db.receiptSelect} WHERE r.lease_id=? ORDER BY r.id DESC', [id])) _receipt(r),
      ],
    };
  }

  static Future<Map<String, Object?>> _leaseOptions() async => {
        'properties': await Db.rows('SELECT id, name, commission_pct FROM properties ORDER BY name'),
        'units': await Db.rows('''SELECT u.id, u.property_id, u.name, u.rent, u.every_months,
            (SELECT COUNT(*) FROM leases WHERE unit_id=u.id AND status='active') AS busy FROM units u ORDER BY u.id'''),
        'tenants': await Db.rows('SELECT id, name FROM tenants ORDER BY name'),
        'vatRate': app.vatRate,
        'terms': app.leaseTerms,
      };

  static LeaseTerms _terms(Map<String, dynamic> b) {
    final start = _date(b['start']) ?? today();
    final months = _num(b['months']).round();
    if (months <= 0 || _num(b['annual_rent']) <= 0) throw ApiError(tr('lease_need_rent'));
    final vat = vatModeOf(_text(b['vat_mode']));
    return LeaseTerms(
      start: start,
      months: months,
      every: _num(b['every_months']).round().clamp(1, 120),
      annualRent: _num(b['annual_rent']),
      increasePct: _num(b['increase_pct']),
      commissionAnnual: _num(b['commission_annual']),
      commissionFixed: _num(b['commission_fixed']),
      water: _num(b['water']),
      services: _num(b['services']),
      deposit: _num(b['deposit']),
      vatMode: vat,
      vatRate: vat == VatMode.none ? 0 : app.vatRate,
    );
  }

  static Future<Map<String, Object?>> _addLease(Map<String, dynamic> b) async {
    final property = _intOrNull(b['property_id']), unit = _intOrNull(b['unit_id']), tenant = _intOrNull(b['tenant_id']);
    if (property == null || unit == null || tenant == null) throw ApiError(tr('lease_pick_all'));
    final t = _terms(b);
    final id = await Db.addLease({
      'no': _text(b['no']),
      'property_id': property,
      'unit_id': unit,
      'tenant_id': tenant,
      'sign_date': dbDate(_date(b['sign_date']) ?? today()),
      'start': dbDate(t.start),
      'end': dbDate(leaseEnd(t.start, t.months)),
      'months': t.months,
      'purpose': _text(b['purpose']) == 'commercial' ? 'commercial' : 'residential',
      'annual_rent': t.annualRent,
      'increase_pct': t.increasePct,
      'every_months': t.every,
      'deposit': t.deposit,
      'commission_annual': t.commissionAnnual,
      'commission_fixed': t.commissionFixed,
      'water': t.water,
      'services': t.services,
      'vat_mode': t.vatMode.name,
      'vat_rate': t.vatRate,
      'electricity_reading': _text(b['electricity_reading']),
      'terms': _text(b['terms']),
      'created': DateTime.now().toIso8601String(),
    }, buildSchedule(t));
    return {'id': id};
  }

  // ---- rent status and receipts

  static Future<List<Rec>> _rentStatus() async {
    final day = today();
    final rows = await Db.rows('''SELECT i.*, l.no AS lease_no, l.id AS lease_id, t.name AS tenant, t.mobile AS tenant_mobile,
        p.name AS property, u.name AS unit
      FROM installments i JOIN leases l ON l.id=i.lease_id JOIN tenants t ON t.id=l.tenant_id
      JOIN properties p ON p.id=l.property_id JOIN units u ON u.id=l.unit_id
      WHERE l.status='active' AND i.paid < i.amount - 0.004 ORDER BY i.due''');
    return [
      for (final r in rows)
        {
          'lease_id': r['lease_id'],
          'lease_no': r['lease_no'],
          'tenant': r['tenant'],
          'mobile': r['tenant_mobile'],
          'property': r['property'],
          'unit': r['unit'],
          ..._inst(Installment.fromRow(r)),
          'late': day.difference(parseDbDate(r['due'])!).inDays,
        },
    ];
  }

  static Map<String, Object?> _receipt(Rec r) => {
        'id': r['id'],
        'date': r['date'],
        'tenant': r['tenant'],
        'lease_no': r['lease_no'],
        'lease_id': r['lease_id'],
        'property': r['property'],
        'unit': r['unit'],
        'amount': r['amount'],
        'method': r['method'],
        'voided': r['voided'] == 1,
      };

  static Future<Map<String, Object?>> _receive(Map<String, dynamic> b) async {
    final amount = r2(_num(b['amount']));
    if (amount <= 0) throw ApiError(tr('amount_required'));
    final lease = _intOrNull(b['lease_id']);
    final payer = _text(b['payer']);
    if (lease == null && payer == null) throw ApiError(tr('payer_required'));
    var alloc = const <int, double>{};
    int? tenant;
    if (lease != null) {
      final l = await Db.lease(lease) ?? (throw ApiError(tr('not_found'), 404));
      tenant = l['tenant_id'] as int?;
      final plan = await Db.installments(lease);
      final left = plan.fold(0.0, (a, i) => a + i.left);
      if (amount > r2(left) + 0.004) throw ApiError('${tr('more_than_due')}: ${app.money(left)}');
      alloc = allocate(plan, amount);
    }
    final method = _text(b['method']) ?? 'cash';
    if (!methods.contains(method)) throw ApiError(tr('invalid'));
    final id = await Invoicing.receive({
      'date': dbDate(_date(b['date']) ?? today()),
      'lease_id': lease,
      'tenant_id': tenant,
      'payer': lease == null ? payer : null,
      'amount': amount,
      'method': method,
      'ref': _text(b['ref']) ?? '',
      'note': _text(b['note']) ?? '',
    }, alloc);
    final inv = await Db.rows("SELECT id FROM invoices WHERE receipt_id=? AND type='388'", [id]);
    return {'id': id, 'invoice': inv.isEmpty ? null : inv.first['id']};
  }

  static Map<String, Object?> _invoice(Rec i) => {
        'id': i['id'],
        'type': i['type'],
        'date': i['date'],
        'buyer': i['buyer'],
        'lease_no': i['lease_no'],
        'property': i['property'],
        'unit': i['unit'],
        'net': i['net'],
        'vat': i['vat'],
        'total': r2(_n(i['net']) + _n(i['vat'])),
        'zatca': i['zatca_status'],
      };

  // ---- reports

  static (DateTime, DateTime) _range(Map<String, String> q) {
    final day = today();
    final from = _date(q['from']) ?? DateTime(day.year, day.month);
    final to = _date(q['to']) ?? day;
    return (from, to.add(const Duration(days: 1)));
  }

  static String _periodText(Map<String, String> q) {
    final (from, to) = _range(q);
    return '${app.date(from)} - ${app.date(to.subtract(const Duration(days: 1)))}';
  }

  static Future<(Reports, ReportData)> _report(Map<String, String> q) async {
    final kind = Reports.values.where((k) => k.name == q['kind']).firstOrNull ?? (throw ApiError(tr('not_found'), 404));
    final (from, to) = _range(q);
    final party = _intOrNull(q['party']);
    if (kind.party != null && party == null) throw ApiError(tr('pick_${kind.party}'));
    return (kind, await buildReport(kind, from: from, to: to, partyId: party));
  }

  static Map<String, Object?> _table(A4Table t) => {
        'caption': t.caption,
        'headers': t.headers,
        'numeric': t.numeric.toList(),
        'rows': t.rows,
        'total': t.total,
      };
}
