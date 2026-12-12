import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../lease_logic.dart';
import '../widgets.dart';
import 'lease_form.dart';
import 'lease_screen.dart';

/// All lease contracts, filtered by status and searchable.
class LeasesScreen extends StatefulWidget {
  const LeasesScreen({super.key});

  @override
  State<LeasesScreen> createState() => _LeasesScreenState();
}

class _LeasesScreenState extends State<LeasesScreen> {
  static const _filters = ['all', 'active', 'expired', 'ending_soon', 'renewed', 'terminated'];
  List<Rec> _rows = [];
  String _filter = 'active';
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Db.rows('${Db.leaseSelect} ORDER BY l.id DESC');
    if (mounted) setState(() => _rows = r);
  }

  Future<void> _push(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  bool _keep(Rec l, DateTime day) {
    final s = leaseStatus(l, day);
    return switch (_filter) {
      'all' => true,
      'ending_soon' => s == 'active' && parseDbDate(l['end'])!.isBefore(day.add(const Duration(days: 61))),
      _ => s == _filter,
    };
  }

  @override
  Widget build(BuildContext context) {
    final day = today();
    final q = _q.trim().toLowerCase();
    final rows = _rows
        .where((l) => _keep(l, day))
        .where((l) => q.isEmpty || '${l['no']} ${l['tenant']} ${l['property']} ${l['unit']} ${l['tenant_mobile']}'.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: BlueBar(title: Text(tr('leases'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _push(const LeaseForm()),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_lease')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search')),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            for (final f in _filters)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(label: Text(tr(f)), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
              ),
          ]),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Empty(icon: Icons.description_rounded)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final l = rows[i];
                    final s = leaseStatus(l, day);
                    final left = r2(((l['total'] as num?) ?? 0) - ((l['paid'] as num?) ?? 0));
                    return Card(
                      child: ListTile(
                        leading: IconBadge(Icons.description_rounded, statusColor(s), size: 40),
                        title: Text('${tr('lease_no')} ${l['no']}  ·  ${l['tenant']}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${l['property']} / ${l['unit']}\n'
                            '${app.date(parseDbDate(l['start']))} - ${app.date(parseDbDate(l['end']))}'
                            '${left > 0 ? '  ·  ${tr('remaining')}: ${app.money(left)}' : ''}'),
                        isThreeLine: true,
                        trailing: Pill(tr(s), statusColor(s)),
                        onTap: () => _push(LeaseScreen(l['id'] as int)),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
