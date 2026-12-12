import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../lease_logic.dart';
import '../print/docs.dart';
import '../widgets.dart';
import 'lease_form.dart';
import 'receipts.dart';

/// One lease: its terms, payment schedule and receipts, with print, receive
/// payment, renew and terminate.
class LeaseScreen extends StatefulWidget {
  const LeaseScreen(this.id, {super.key});
  final int id;

  @override
  State<LeaseScreen> createState() => _LeaseScreenState();
}

class _LeaseScreenState extends State<LeaseScreen> {
  Rec? _l;
  List<Installment> _plan = [];
  List<Rec> _receipts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Db.lease(widget.id);
    final plan = await Db.installments(widget.id);
    final rc = await Db.rows('$receiptSelectSql WHERE r.lease_id=? ORDER BY r.id DESC', [widget.id]);
    if (mounted) {
      setState(() {
        _l = l;
        _plan = plan;
        _receipts = rc;
      });
    }
  }

  Future<void> _receive() async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ReceiptForm(leaseId: widget.id)));
    if (ok == true) _load();
  }

  Future<void> _terminate() async {
    final d = await showDatePicker(
      context: context,
      helpText: tr('terminate_on'),
      initialDate: today(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    if (!await confirm(context, tr('terminate_confirm'))) return;
    await Db.terminateLease(widget.id, d);
    _load();
  }

  Future<void> _delete() async {
    if (_receipts.isNotEmpty) {
      toast(context, tr('lease_has_receipts'));
      return;
    }
    if (!await confirm(context, tr('delete_confirm'))) return;
    await Db.delete('leases', widget.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    if (l == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final day = today();
    final status = leaseStatus(l, day);
    final total = (l['total'] as num).toDouble(), paid = (l['paid'] as num).toDouble();
    final overdue = _plan.where((i) => dueState(i, day) == DueState.overdue).fold(0.0, (a, i) => a + i.left);
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('lease')} ${l['no']}'),
        actions: [
          IconButton(
            tooltip: tr('print_contract'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () => PdfScreen.open(context, '${tr('lease_contract')} ${l['no']}', () => leaseContractPdf(l, _plan),
                fileName: 'lease-${l['no']}'),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'renew':
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => LeaseForm(renewFrom: l)));
                  _load();
                case 'terminate':
                  _terminate();
                case 'delete':
                  _delete();
              }
            },
            itemBuilder: (_) => [
              if (l['status'] == 'active') PopupMenuItem(value: 'renew', child: Text(tr('renew_lease'))),
              if (l['status'] == 'active') PopupMenuItem(value: 'terminate', child: Text(tr('terminate_lease'))),
              PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
            ],
          ),
        ],
      ),
      floatingActionButton: l['status'] == 'terminated' || paid >= total - 0.004
          ? null
          : FloatingActionButton.extended(
              onPressed: _receive,
              icon: const Icon(Icons.price_check_rounded),
              label: Text(tr('receive_payment')),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('${l['tenant']}', style: Theme.of(context).textTheme.titleLarge),
                  ),
                  Pill(tr(status), statusColor(status)),
                ]),
                const SizedBox(height: 4),
                Text('${l['property']} / ${l['unit']}  ·  ${tr(l['purpose'] as String)}'),
                Text('${app.date(parseDbDate(l['start']))}  →  ${app.date(parseDbDate(l['end']))}  ·  ${l['months']} ${tr('months')}'),
                if (l['ended_on'] != null) Text('${tr('ended_on')}: ${app.date(parseDbDate(l['ended_on']))}'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  StatBox(tr('contract_total'), app.amount(total), Colors.blueGrey.shade700),
                  StatBox(tr('paid'), app.amount(paid), Colors.green.shade700),
                  StatBox(tr('remaining'), app.amount(total - paid), Colors.orange.shade800),
                  StatBox(tr('overdue'), app.amount(overdue), Colors.red.shade700),
                ]),
              ]),
            ),
          ),
          Section(title: tr('payment_schedule'), icon: Icons.table_rows_rounded, children: [
            for (final i in _plan)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: dueColor(dueState(i, day)).withValues(alpha: 0.15),
                  child: Text('${i.seq}', style: TextStyle(fontSize: 12, color: dueColor(dueState(i, day)))),
                ),
                title: Text(app.date(i.due), style: TextStyle(color: dueColor(dueState(i, day)), fontWeight: FontWeight.w600)),
                subtitle: Text('${tr('paid')} ${app.amount(i.paid)}  ·  ${tr('remaining')} ${app.amount(i.left)}'),
                trailing: Text(app.money(i.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
          ]),
          Section(title: tr('receipts'), icon: Icons.receipt_long_rounded, children: [
            if (_receipts.isEmpty) Text(tr('nothing')),
            for (final r in _receipts) receiptTile(context, r, _load),
          ]),
        ]),
      ),
    );
  }
}

/// active, expired (past its end but not closed), ended (renewed) or terminated.
String leaseStatus(Rec l, DateTime day) {
  final s = l['status'] as String;
  if (s == 'active' && parseDbDate(l['end'])!.isBefore(day)) return 'expired';
  return s;
}

Color statusColor(String s) => switch (s) {
      'active' => Colors.green.shade700,
      'expired' => Colors.orange.shade800,
      'terminated' => Colors.red.shade700,
      _ => Colors.blueGrey,
    };
