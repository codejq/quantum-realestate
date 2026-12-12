import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../lease_logic.dart';
import '../widgets.dart';
import 'lease_screen.dart';
import 'receipts.dart';

/// Rent status: every unpaid installment of the running leases, coloured
/// overdue (red), due within 30 days (orange) or later (grey).
class RentStatusScreen extends StatefulWidget {
  const RentStatusScreen({super.key});

  @override
  State<RentStatusScreen> createState() => _RentStatusScreenState();
}

class _RentStatusScreenState extends State<RentStatusScreen> {
  List<Rec> _rows = [];
  DueState? _only = DueState.overdue;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Db.rows('''SELECT i.*, l.no AS lease_no, l.id AS lease_id, t.name AS tenant, t.mobile AS tenant_mobile,
        p.name AS property, u.name AS unit
      FROM installments i JOIN leases l ON l.id=i.lease_id JOIN tenants t ON t.id=l.tenant_id
      JOIN properties p ON p.id=l.property_id JOIN units u ON u.id=l.unit_id
      WHERE l.status='active' AND i.paid < i.amount - 0.004 ORDER BY i.due''');
    if (mounted) setState(() => _rows = r);
  }

  @override
  Widget build(BuildContext context) {
    final day = today();
    final items = [for (final r in _rows) (r, Installment.fromRow(r))];
    double sum(DueState s) => r2(items.where((e) => dueState(e.$2, day) == s).fold(0.0, (a, e) => a + e.$2.left));
    final shown = items.where((e) => _only == null || dueState(e.$2, day) == _only).toList();
    Widget box(DueState? s, String label, double total, Color c) => InkWell(
          onTap: () => setState(() => _only = s),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: _only == s ? c : Colors.transparent, width: 2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: StatBox(label, app.amount(total), c),
          ),
        );
    return Scaffold(
      appBar: BlueBar(title: Text(tr('rent_status'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            box(DueState.overdue, tr('overdue'), sum(DueState.overdue), dueColor(DueState.overdue)),
            box(DueState.soon, tr('due_in_30_days'), sum(DueState.soon), dueColor(DueState.soon)),
            box(DueState.later, tr('regular'), sum(DueState.later), dueColor(DueState.later)),
            box(null, tr('all'), r2(items.fold(0.0, (a, e) => a + e.$2.left)), Colors.blue.shade700),
          ]),
        ),
        Expanded(
          child: shown.isEmpty
              ? Empty(icon: Icons.check_circle_outline_rounded, message: tr('nothing_due'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  itemCount: shown.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final (r, inst) = shown[i];
                    final c = dueColor(dueState(inst, day));
                    final late = day.difference(inst.due).inDays;
                    return Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: c.withValues(alpha: 0.6)),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: c, child: Text('${inst.seq}', style: const TextStyle(color: Colors.white))),
                        title: Text('${r['tenant']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${r['property']} / ${r['unit']}  ·  ${tr('lease_no')} ${r['lease_no']}\n'
                            '${tr('due_date')}: ${app.date(inst.due)}'
                            '${late > 0 ? '  ·  ${trf('days_late', {'n': late})}' : ''}'),
                        isThreeLine: true,
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(app.money(inst.left), style: TextStyle(fontWeight: FontWeight.bold, color: c)),
                          InkWell(
                            onTap: () async {
                              final ok = await Navigator.push<bool>(context,
                                  MaterialPageRoute(builder: (_) => ReceiptForm(leaseId: r['lease_id'] as int)));
                              if (ok == true) _load();
                            },
                            child: Text(tr('receive'), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                          ),
                        ]),
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => LeaseScreen(r['lease_id'] as int)));
                          _load();
                        },
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
