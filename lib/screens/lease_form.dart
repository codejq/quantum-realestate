import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../entity.dart';
import '../lease_logic.dart';
import '../specs.dart';
import '../widgets.dart';
import 'lease_screen.dart';

/// A new lease: property and unit, tenant, dates, money terms and VAT, with
/// the payment schedule shown as it will be saved.
class LeaseForm extends StatefulWidget {
  const LeaseForm({super.key, this.propertyId, this.unitId, this.renewFrom});
  final int? propertyId;
  final int? unitId;

  /// A lease being renewed: its terms are copied and the new one starts the day after it ends.
  final Rec? renewFrom;

  @override
  State<LeaseForm> createState() => _LeaseFormState();
}

class _LeaseFormState extends State<LeaseForm> {
  final _form = GlobalKey<FormState>();
  List<Rec> _properties = [], _units = [], _tenants = [];
  int? _property, _unit, _tenant;
  DateTime _sign = today(), _start = today();
  String _purpose = 'residential';
  VatMode _vat = VatMode.none;
  final _no = TextEditingController();
  final _months = TextEditingController(text: '12');
  final _every = TextEditingController(text: '6');
  final _rent = TextEditingController();
  final _increase = TextEditingController();
  final _deposit = TextEditingController();
  final _commission = TextEditingController();
  final _commissionFixed = TextEditingController();
  final _water = TextEditingController();
  final _services = TextEditingController();
  final _meter = TextEditingController();
  final _terms = TextEditingController(text: app.leaseTerms);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _property = widget.propertyId;
    _unit = widget.unitId;
    final r = widget.renewFrom;
    if (r != null) {
      _property = r['property_id'] as int;
      _unit = r['unit_id'] as int;
      _tenant = r['tenant_id'] as int;
      _start = parseDbDate(r['end'])!.add(const Duration(days: 1));
      _purpose = r['purpose'] as String;
      _vat = vatModeOf(r['vat_mode']);
      _months.text = '${r['months']}';
      _every.text = '${r['every_months']}';
      final inc = (r['increase_pct'] as num).toDouble();
      // The renewed lease starts from the rent of the old one's last year.
      final lastYear = ((r['months'] as int) - 1) ~/ 12;
      _rent.text = app.number(r2((r['annual_rent'] as num).toDouble() * _pow(1 + inc / 100, lastYear)));
      for (final (c, k) in [
        (_increase, 'increase_pct'),
        (_commission, 'commission_annual'),
        (_services, 'services'),
      ]) {
        c.text = numText((r[k] as num).toDouble());
      }
      _terms.text = (r['terms'] as String?) ?? app.leaseTerms;
    }
    _load();
  }

  static double _pow(double b, int e) {
    var r = 1.0;
    for (var i = 0; i < e; i++) {
      r *= b;
    }
    return r;
  }

  Future<void> _load() async {
    _properties = await Db.rows('SELECT id, name FROM properties ORDER BY name');
    _tenants = await Db.rows('SELECT id, name FROM tenants ORDER BY name');
    await _loadUnits();
  }

  Future<void> _loadUnits() async {
    _units = _property == null
        ? []
        : await Db.rows('''SELECT u.*, (SELECT COUNT(*) FROM leases WHERE unit_id=u.id AND status='active') AS busy
            FROM units u WHERE property_id=? ORDER BY u.id''', [_property]);
    if (!_units.any((u) => u['id'] == _unit)) _unit = null;
    if (mounted) setState(() {});
  }

  void _pickUnit(int? id) {
    setState(() => _unit = id);
    final u = _units.where((u) => u['id'] == id).firstOrNull;
    if (u == null || widget.renewFrom != null) return;
    if ((u['rent'] as num) > 0) _rent.text = app.number(u['rent'] as num);
    _every.text = '${u['every_months']}';
  }

  Future<void> _newTenant() async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EntityForm(tenantsSpec)));
    if (ok != true) return;
    _tenants = await Db.rows('SELECT id, name FROM tenants ORDER BY name');
    final last = await Db.rows('SELECT MAX(id) AS id FROM tenants');
    setState(() => _tenant = last.first['id'] as int?);
  }

  double _num(TextEditingController c) => parseNum(c.text) ?? 0;
  int get _m => (parseNum(_months.text) ?? 0).round();

  LeaseTerms get _terms0 => LeaseTerms(
        start: _start,
        months: _m,
        every: (parseNum(_every.text) ?? 1).round().clamp(1, 120),
        annualRent: _num(_rent),
        increasePct: _num(_increase),
        commissionAnnual: _num(_commission),
        commissionFixed: _num(_commissionFixed),
        water: _num(_water),
        services: _num(_services),
        deposit: _num(_deposit),
        vatMode: _vat,
        vatRate: _vat == VatMode.none ? 0 : app.vatRate,
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_property == null || _unit == null || _tenant == null) {
      toast(context, tr('lease_pick_all'));
      return;
    }
    if (_m <= 0 || _num(_rent) <= 0) {
      toast(context, tr('lease_need_rent'));
      return;
    }
    final busy = _units.firstWhere((u) => u['id'] == _unit)['busy'] as int;
    if (busy > 0 && widget.renewFrom == null && !await confirm(context, tr('unit_already_rented'))) return;
    setState(() => _saving = true);
    final t = _terms0;
    final row = <String, Object?>{
      'no': _no.text.trim().isEmpty ? null : _no.text.trim(),
      'property_id': _property,
      'unit_id': _unit,
      'tenant_id': _tenant,
      'sign_date': dbDate(_sign),
      'start': dbDate(_start),
      'end': dbDate(leaseEnd(_start, _m)),
      'months': _m,
      'purpose': _purpose,
      'annual_rent': t.annualRent,
      'increase_pct': t.increasePct,
      'every_months': t.every,
      'deposit': t.deposit,
      'commission_annual': t.commissionAnnual,
      'commission_fixed': t.commissionFixed,
      'water': t.water,
      'services': t.services,
      'vat_mode': _vat.name,
      'vat_rate': t.vatRate,
      'electricity_reading': _meter.text.trim(),
      'terms': _terms.text.trim(),
      'renewed_from': widget.renewFrom?['id'],
      'created': DateTime.now().toIso8601String(),
    };
    final id = await Db.addLease(row, buildSchedule(t));
    if (widget.renewFrom != null) {
      await Db.save('leases', {'id': widget.renewFrom!['id'], 'status': 'renewed'});
    }
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => LeaseScreen(id)));
  }

  Widget _num0(TextEditingController c, String label, {bool required = false}) =>
      NumField(controller: c, label: required ? '${tr(label)} *' : tr(label), required: required, onChanged: (_) => setState(() {}));

  @override
  Widget build(BuildContext context) {
    final plan = _m > 0 && _num(_rent) > 0 ? buildSchedule(_terms0) : <Installment>[];
    final total = plan.fold(0.0, (a, i) => a + i.amount);
    return Scaffold(
      appBar: BlueBar(title: Text(tr(widget.renewFrom == null ? 'new_lease' : 'renew_lease'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Section(title: tr('property_unit_info'), icon: Icons.home_work_rounded, children: [
            FieldGrid(children: [
              DropdownButtonFormField<int>(
                key: ValueKey('p${_properties.length}'),
                initialValue: _has(_properties, _property),
                isExpanded: true,
                decoration: InputDecoration(labelText: '${tr('property')} *'),
                items: [for (final p in _properties) DropdownMenuItem(value: p['id'] as int, child: Text('${p['name']}'))],
                onChanged: (v) {
                  _property = v;
                  _loadUnits();
                },
              ),
              DropdownButtonFormField<int>(
                key: ValueKey('u$_property${_units.length}'),
                initialValue: _has(_units, _unit),
                isExpanded: true,
                decoration: InputDecoration(labelText: '${tr('unit')} *'),
                items: [
                  for (final u in _units)
                    DropdownMenuItem(
                      value: u['id'] as int,
                      child: Text('${u['name']}${(u['busy'] as int) > 0 ? '  (${tr('rented')})' : ''}'),
                    )
                ],
                onChanged: _pickUnit,
              ),
              TextFormField(controller: _no, decoration: InputDecoration(labelText: tr('lease_no'), helperText: tr('lease_no_hint'))),
              DropdownButtonFormField<String>(
                initialValue: _purpose,
                decoration: InputDecoration(labelText: tr('purpose')),
                items: [for (final p in ['residential', 'commercial']) DropdownMenuItem(value: p, child: Text(tr(p)))],
                onChanged: (v) => setState(() => _purpose = v!),
              ),
              TextFormField(controller: _meter, decoration: InputDecoration(labelText: tr('electricity_reading'))),
            ]),
          ]),
          Section(
            title: tr('tenant_info'),
            icon: Icons.badge_rounded,
            trailing: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _newTenant,
              icon: const Icon(Icons.person_add_rounded, size: 18),
              label: Text(tr('new_tenant')),
            ),
            children: [
              DropdownButtonFormField<int>(
                key: ValueKey('t${_tenants.length}$_tenant'),
                initialValue: _has(_tenants, _tenant),
                isExpanded: true,
                decoration: InputDecoration(labelText: '${tr('tenant')} *'),
                items: [for (final t in _tenants) DropdownMenuItem(value: t['id'] as int, child: Text('${t['name']}'))],
                onChanged: (v) => setState(() => _tenant = v),
              ),
            ],
          ),
          Section(title: tr('lease_dates'), icon: Icons.date_range_rounded, children: [
            FieldGrid(children: [
              DateField(label: tr('sign_date'), value: _sign, onChanged: (d) => setState(() => _sign = d ?? _sign)),
              DateField(label: tr('start'), required: true, value: _start, onChanged: (d) => setState(() => _start = d ?? _start)),
              _num0(_months, 'duration_months', required: true),
              InputDecorator(
                decoration: InputDecoration(labelText: tr('end')),
                child: Text(_m > 0 ? app.date(leaseEnd(_start, _m)) : '-'),
              ),
            ]),
          ]),
          Section(title: tr('lease_money'), icon: Icons.payments_rounded, children: [
            FieldGrid(children: [
              _num0(_rent, 'annual_rent', required: true),
              _num0(_every, 'pay_every_months', required: true),
              _num0(_increase, 'increase_pct'),
              _num0(_deposit, 'deposit'),
              _num0(_commission, 'commission_annual'),
              _num0(_commissionFixed, 'commission_fixed'),
              _num0(_water, 'water'),
              _num0(_services, 'services'),
            ]),
          ]),
          Section(title: tr('vat'), icon: Icons.percent_rounded, children: [
            DropdownButtonFormField<VatMode>(
              initialValue: _vat,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('vat_mode'),
                helperText: _vat == VatMode.none ? null : '${tr('vat_rate')}: ${app.number(app.vatRate)}%',
              ),
              items: [for (final m in VatMode.values) DropdownMenuItem(value: m, child: Text(tr('vat_${m.name}')))],
              onChanged: (v) => setState(() => _vat = v!),
            ),
          ]),
          Section(title: tr('payment_schedule'), icon: Icons.table_rows_rounded, children: [
            if (plan.isEmpty)
              Text(tr('schedule_hint'))
            else ...[
              for (final i in plan)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(radius: 14, child: Text('${i.seq}', style: const TextStyle(fontSize: 12))),
                  title: Text(app.date(i.due)),
                  subtitle: Text([
                    '${tr('rent')} ${app.amount(i.rent)}',
                    if (i.commission > 0) '${tr('commission')} ${app.amount(i.commission)}',
                    if (i.water > 0) '${tr('water')} ${app.amount(i.water)}',
                    if (i.services > 0) '${tr('services')} ${app.amount(i.services)}',
                    if (i.deposit > 0) '${tr('deposit')} ${app.amount(i.deposit)}',
                    if (i.vat > 0) '${tr('vat')} ${app.amount(i.vat)}',
                  ].join('  ·  ')),
                  trailing: Text(app.money(i.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              const Divider(),
              KV(tr('total'), app.money(total), bold: true),
            ],
          ]),
          Section(title: tr('lease_terms'), icon: Icons.gavel_rounded, children: [
            TextFormField(controller: _terms, minLines: 4, maxLines: 14, decoration: InputDecoration(hintText: tr('lease_terms_hint'))),
          ]),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('save_lease')),
          ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}

int? _has(List<Rec> rows, int? id) => rows.any((r) => r['id'] == id) ? id : null;
