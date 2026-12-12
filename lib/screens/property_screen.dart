import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../entity.dart';
import '../lease_logic.dart';
import '../specs.dart';
import '../widgets.dart';
import 'lease_form.dart';
import 'lease_screen.dart';

/// Properties list: tapping a property opens its page with its units.
final propertiesOpenSpec = propertiesSpec.withOpen((context, r) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => PropertyScreen(r['id'] as int))));

/// One property: its details, counts (units, rented, vacant) and its units,
/// each showing its current tenant or that it is vacant.
class PropertyScreen extends StatefulWidget {
  const PropertyScreen(this.id, {super.key});
  final int id;

  @override
  State<PropertyScreen> createState() => _PropertyScreenState();
}

class _PropertyScreenState extends State<PropertyScreen> {
  Rec? _p;
  List<Rec> _units = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = (await Db.rows('SELECT p.*, o.name AS owner, o.mobile AS owner_mobile FROM properties p '
            'LEFT JOIN owners o ON o.id=p.owner_id WHERE p.id=?', [widget.id]))
        .firstOrNull;
    final u = await Db.rows('''SELECT u.*, l.id AS lease_id, l.end AS lease_end, t.name AS tenant, t.mobile AS tenant_mobile
        FROM units u LEFT JOIN leases l ON l.unit_id=u.id AND l.status='active'
        LEFT JOIN tenants t ON t.id=l.tenant_id WHERE u.property_id=? ORDER BY u.id''', [widget.id]);
    if (!mounted) return;
    setState(() {
      _p = p;
      _units = u;
    });
  }

  Future<void> _push(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  Future<void> _edit(Spec s, Rec? row, {Rec initial = const {}}) async {
    final full = row == null ? null : await Db.row(s.table, row['id'] as int);
    if (!mounted) return;
    await _push(EntityForm(s, row: full, initial: initial));
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final rented = _units.where((u) => u['lease_id'] != null).length;
    String s(String k) => p[k] == null ? '' : '${p[k]}';
    return Scaffold(
      appBar: BlueBar(title: Text(s('name')), actions: [
        IconButton(tooltip: tr('edit'), icon: const Icon(Icons.edit_rounded), onPressed: () => _edit(propertiesSpec, p)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(unitsSpec, null, initial: {'property_id': widget.id}),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_unit')),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
        Section(title: tr('property_info'), icon: Icons.apartment_rounded, children: [
          FieldGrid(children: [
            KV(tr('property_type'), p['type'] == null ? '' : tr(s('type'))),
            KV(tr('city'), s('city')),
            KV(tr('property_address'), s('address')),
            KV(tr('owner'), s('owner')),
            KV(tr('mobile'), s('owner_mobile')),
            KV(tr('deed_no'), s('deed_no')),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            StatBox(tr('units'), '${_units.length}', Colors.blue.shade700),
            StatBox(tr('rented'), '$rented', Colors.green.shade700),
            StatBox(tr('vacant'), '${_units.length - rented}', Colors.red.shade700),
          ]),
        ]),
        Section(title: tr('units'), icon: Icons.door_front_door_rounded, children: [
          if (_units.isEmpty) Empty(icon: Icons.door_front_door_rounded, message: tr('no_units')),
          for (final u in _units) _unitTile(u),
        ]),
      ]),
    );
  }

  Widget _unitTile(Rec u) {
    final leased = u['lease_id'] != null;
    final color = leased ? Colors.green.shade700 : Colors.red.shade700;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: IconBadge(Icons.door_front_door_rounded, color, size: 40),
        title: Text('${u['name']}${u['type'] == null ? '' : '  ·  ${tr('${u['type']}')}'}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(leased
            ? '${u['tenant']}  ·  ${tr('ends')} ${app.date(parseDbDate(u['lease_end']))}'
            : '${tr('annual_rent')}: ${app.money((u['rent'] as num?) ?? 0)}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Pill(tr(leased ? 'rented' : 'vacant'), color),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'edit' => _edit(unitsSpec, u),
              'lease' => _push(LeaseForm(propertyId: widget.id, unitId: u['id'] as int)),
              _ => null,
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(tr('edit'))),
              if (!leased) PopupMenuItem(value: 'lease', child: Text(tr('new_lease'))),
            ],
          ),
        ]),
        onTap: () => leased
            ? _push(LeaseScreen(u['lease_id'] as int))
            : _push(LeaseForm(propertyId: widget.id, unitId: u['id'] as int)),
      ),
    );
  }
}
