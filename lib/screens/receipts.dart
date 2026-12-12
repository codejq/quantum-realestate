import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../invoicing.dart';
import '../lease_logic.dart';
import '../print/docs.dart';
import '../specs.dart';
import '../widgets.dart';
import 'invoices.dart';

const receiptSelectSql = Db.receiptSelect;

/// All receipt vouchers, newest first.
class ReceiptsScreen extends StatefulWidget {
  const ReceiptsScreen({super.key});

  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> {
  List<Rec> _rows = [];
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Db.rows('$receiptSelectSql ORDER BY r.id DESC LIMIT 1000');
    if (mounted) setState(() => _rows = r);
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = q.isEmpty
        ? _rows
        : _rows.where((r) => '${r['id']} ${r['tenant']} ${r['property']} ${r['unit']} ${r['lease_no']}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: BlueBar(title: Text(tr('receipts'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const ReceiptForm()));
          if (ok == true) _load();
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_receipt')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search')),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Empty(icon: Icons.receipt_long_rounded)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                  children: [for (final r in rows) Card(child: receiptTile(context, r, _load))],
                ),
        ),
      ]),
    );
  }
}

/// One receipt: print, its tax invoice and cancel.
Widget receiptTile(BuildContext context, Rec r, VoidCallback reload) {
  final voided = r['voided'] == 1;
  return ListTile(
    contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 4),
    leading: Icon(Icons.receipt_long_rounded, color: voided ? Colors.red : Colors.green.shade700),
    title: Text('#${r['id']}  ${r['tenant'] ?? ''}', style: TextStyle(decoration: voided ? TextDecoration.lineThrough : null)),
    subtitle: Text([
      app.date(parseDbDate(r['date'])),
      tr('${r['method']}'),
      if (r['property'] != null) '${r['property']} / ${r['unit']}',
    ].join('  ·  ')),
    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
      Text(app.money((r['amount'] as num).toDouble()), style: const TextStyle(fontWeight: FontWeight.bold)),
      PopupMenuButton<String>(
        onSelected: (v) async {
          switch (v) {
            case 'print':
              PdfScreen.open(context, '${tr('receipt_voucher')} #${r['id']}', () => receiptPdf(r), fileName: 'receipt-${r['id']}');
            case 'invoice':
              final inv = await Db.rows('SELECT id FROM invoices WHERE receipt_id=? AND type=?', [r['id'], '388']);
              if (inv.isEmpty || !context.mounted) return;
              openInvoice(context, inv.first['id'] as int);
            case 'void':
              if (!await confirm(context, tr('void_receipt_confirm'))) return;
              await Invoicing.voidReceipt(r['id'] as int);
              reload();
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'print', child: Text(tr('print'))),
          PopupMenuItem(value: 'invoice', child: Text(tr('tax_invoice'))),
          if (!voided) PopupMenuItem(value: 'void', child: Text(tr('void_receipt'))),
        ],
      ),
    ]),
  );
}

/// Receives a payment towards a lease and spreads it over the unpaid
/// installments, oldest first. Taxable leases get a ZATCA tax invoice.
class ReceiptForm extends StatefulWidget {
  const ReceiptForm({super.key, this.leaseId});
  final int? leaseId;

  @override
  State<ReceiptForm> createState() => _ReceiptFormState();
}

class _ReceiptFormState extends State<ReceiptForm> {
  List<Rec> _leases = [];
  int? _lease;
  List<Installment> _plan = [];
  DateTime _date = today();
  String _method = 'cash';
  final _amount = TextEditingController();
  final _ref = TextEditingController();
  final _note = TextEditingController();
  final _payer = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _lease = widget.leaseId;
    _load();
  }

  Future<void> _load() async {
    _leases = await Db.rows('''SELECT * FROM (${Db.leaseSelect}) WHERE (status!='terminated' AND total-paid>0.004)
        OR id=? ORDER BY tenant''', [_lease]);
    await _pick(_lease);
  }

  Future<void> _pick(int? id) async {
    _lease = id;
    _plan = id == null ? [] : await Db.installments(id);
    // Suggest what is due now: everything overdue or due within 30 days, else the next installment.
    final day = today();
    final due = _plan.where((i) => !i.settled && dueState(i, day) != DueState.later).fold(0.0, (a, i) => a + i.left);
    final next = _plan.where((i) => !i.settled).firstOrNull;
    final v = due > 0 ? due : (next?.left ?? 0);
    _amount.text = v > 0 ? app.number(r2(v)) : '';
    if (mounted) setState(() {});
  }

  double get _amt => parseNum(_amount.text) ?? 0;
  double get _left => _plan.fold(0.0, (a, i) => a + i.left);

  Future<void> _save() async {
    final amount = r2(_amt);
    if (amount <= 0) {
      toast(context, tr('amount_required'));
      return;
    }
    if (_lease == null && _payer.text.trim().isEmpty) {
      toast(context, tr('payer_required'));
      return;
    }
    if (_lease != null && amount > r2(_left) + 0.004) {
      toast(context, '${tr('more_than_due')}: ${app.money(_left)}');
      return;
    }
    setState(() => _saving = true);
    final l = _leases.where((x) => x['id'] == _lease).firstOrNull;
    final id = await Invoicing.receive(
      {
        'date': dbDate(_date),
        'lease_id': _lease,
        'tenant_id': l?['tenant_id'],
        'payer': _lease == null ? _payer.text.trim() : null,
        'amount': amount,
        'method': _method,
        'ref': _ref.text.trim(),
        'note': _note.text.trim(),
      },
      _lease == null ? const {} : allocate(_plan, amount),
    );
    if (!mounted) return;
    Navigator.pop(context, true);
    final r = (await Db.rows('$receiptSelectSql WHERE r.id=?', [id])).first;
    if (mounted) PdfScreen.open(context, '${tr('receipt_voucher')} #$id', () => receiptPdf(r), fileName: 'receipt-$id');
  }

  @override
  Widget build(BuildContext context) {
    final alloc = _lease == null ? const <int, double>{} : allocate(_plan, _amt);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('new_receipt'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Section(title: tr('receipt_voucher'), icon: Icons.receipt_long_rounded, children: [
          FieldGrid(children: [
            DropdownButtonFormField<int?>(
              key: ValueKey('l${_leases.length}'),
              initialValue: _leases.any((l) => l['id'] == _lease) ? _lease : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('lease')),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(tr('no_lease'))),
                for (final l in _leases)
                  DropdownMenuItem(value: l['id'] as int, child: Text('${l['no']} · ${l['tenant']} · ${l['property']} / ${l['unit']}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _pick,
            ),
            if (_lease == null) TextField(controller: _payer, decoration: InputDecoration(labelText: '${tr('received_from')} *')),
            DateField(label: tr('date'), value: _date, onChanged: (d) => setState(() => _date = d ?? _date)),
            NumField(controller: _amount, label: '${tr('amount')} *', required: true, onChanged: (_) => setState(() {})),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: InputDecoration(labelText: tr('method')),
              items: [for (final m in methods) DropdownMenuItem(value: m, child: Text(tr(m)))],
              onChanged: (v) => setState(() => _method = v!),
            ),
            TextField(controller: _ref, decoration: InputDecoration(labelText: tr('reference'))),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _note, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: tr('note'))),
        ]),
        if (_lease != null)
          Section(title: tr('allocation'), icon: Icons.table_rows_rounded, children: [
            KV(tr('remaining_on_lease'), app.money(_left), bold: true),
            for (final i in _plan.where((i) => !i.settled))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text('${i.seq}', style: const TextStyle(fontSize: 12))),
                title: Text(app.date(i.due), style: TextStyle(color: dueColor(dueState(i, today())))),
                subtitle: Text('${tr('remaining')} ${app.amount(i.left)}'),
                trailing: Text(alloc[i.id] == null ? '-' : app.money(alloc[i.id]!),
                    style: TextStyle(fontWeight: FontWeight.bold, color: alloc[i.id] == null ? null : Colors.green.shade700)),
              ),
          ]),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save_and_print')),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}
