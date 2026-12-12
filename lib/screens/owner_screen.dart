import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../entity.dart';
import '../specs.dart';
import '../widgets.dart';
import 'property_screen.dart';
import 'reports.dart';

final ownersOpenSpec = ownersSpec.withOpen(
    (context, r) => Navigator.push(context, MaterialPageRoute(builder: (_) => OwnerScreen(r['id'] as int))));

/// One owner: details, properties, bank accounts and their statement.
class OwnerScreen extends StatefulWidget {
  const OwnerScreen(this.id, {super.key});
  final int id;

  @override
  State<OwnerScreen> createState() => _OwnerScreenState();
}

class _OwnerScreenState extends State<OwnerScreen> {
  Rec? _o;
  List<Rec> _props = [], _banks = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final o = await Db.row('owners', widget.id);
    final p = await Db.rows('''SELECT p.*, (SELECT COUNT(*) FROM units WHERE property_id=p.id) AS units,
        (SELECT COUNT(DISTINCT unit_id) FROM leases WHERE property_id=p.id AND status='active') AS rented
        FROM properties p WHERE owner_id=? ORDER BY name''', [widget.id]);
    final b = await Db.rows('SELECT * FROM owner_banks WHERE owner_id=?', [widget.id]);
    if (!mounted) return;
    setState(() {
      _o = o;
      _props = p;
      _banks = b;
    });
  }

  Future<void> _push(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    if (o == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    String s(String k) => o[k] == null ? '' : '${o[k]}';
    return Scaffold(
      appBar: BlueBar(title: Text(s('name')), actions: [
        IconButton(
          tooltip: tr('owner_statement'),
          icon: const Icon(Icons.summarize_rounded),
          onPressed: () => _push(ReportScreen(Reports.ownerStatement, ownerId: widget.id)),
        ),
        IconButton(tooltip: tr('edit'), icon: const Icon(Icons.edit_rounded), onPressed: () => _push(EntityForm(ownersSpec, row: o))),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Section(title: tr('owner_info'), icon: Icons.person_rounded, children: [
          FieldGrid(children: [
            KV(tr('id_number'), s('id_number')),
            KV(tr('mobile'), s('mobile')),
            KV(tr('nationality'), s('nationality')),
            KV(tr('email'), s('email')),
          ]),
        ]),
        Section(
          title: tr('properties'),
          icon: Icons.apartment_rounded,
          trailing: IconButton(
            tooltip: tr('new_property'),
            icon: const Icon(Icons.add_rounded, color: Colors.white),
            onPressed: () => _push(EntityForm(propertiesSpec, initial: {'owner_id': widget.id})),
          ),
          children: [
            if (_props.isEmpty) Empty(icon: Icons.apartment_rounded, message: tr('no_properties')),
            for (final p in _props)
              ListTile(
                leading: const Icon(Icons.apartment_rounded),
                title: Text('${p['name']}'),
                subtitle: Text('${p['units']} ${tr('units')} / ${p['rented']} ${tr('rented')}'),
                onTap: () => _push(PropertyScreen(p['id'] as int)),
              ),
          ],
        ),
        Section(
          title: tr('bank_accounts'),
          icon: Icons.account_balance_rounded,
          trailing: IconButton(
            tooltip: tr('add_account'),
            icon: const Icon(Icons.add_rounded, color: Colors.white),
            onPressed: () => _push(EntityForm(ownerBanksSpec(widget.id))),
          ),
          children: [
            for (final b in _banks)
              ListTile(
                leading: const Icon(Icons.account_balance_rounded),
                title: Text('${b['bank']}'),
                subtitle: Text([b['iban'], b['holder']].where((e) => e != null && '$e'.isNotEmpty).join('  ·  ')),
                onTap: () async => _push(EntityForm(ownerBanksSpec(widget.id), row: await Db.row('owner_banks', b['id'] as int))),
              ),
          ],
        ),
      ]),
    );
  }
}
