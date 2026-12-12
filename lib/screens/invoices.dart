import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../print/docs.dart';
import '../widgets.dart';
import '../zatca/service.dart';
import 'zatca.dart';

const invoiceSelectSql = '''SELECT i.*, l.no AS lease_no, p.name AS property, u.name AS unit,
    z.id AS zatca_id, z.status AS zatca_status, z.message AS zatca_message
  FROM invoices i LEFT JOIN leases l ON l.id=i.lease_id LEFT JOIN properties p ON p.id=l.property_id
  LEFT JOIN units u ON u.id=l.unit_id LEFT JOIN zatca_docs z ON z.invoice_id=i.id''';

/// Opens the printable tax invoice or credit note [id].
Future<void> openInvoice(BuildContext context, int id) async {
  final rows = await Db.rows('$invoiceSelectSql WHERE i.id=?', [id]);
  if (rows.isEmpty || !context.mounted) return;
  final inv = rows.first;
  final z = await Db.zatcaDoc(id);
  if (!context.mounted) return;
  final name = inv['type'] == '381' ? 'CN-$id' : 'INV-$id';
  PdfScreen.open(context, name, () => invoicePdf(inv, zatcaDoc: z), fileName: name);
}

Color zatcaColor(String? status) => switch (status) {
      'reported' => Colors.green,
      'rejected' => Colors.red,
      'pending' => Colors.orange,
      _ => Colors.grey,
    };

/// Every tax invoice and credit note, with its ZATCA status.
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<Rec> _rows = [];
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    Zatca.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Zatca.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final r = await Db.rows('$invoiceSelectSql ORDER BY i.id DESC LIMIT 500');
    if (mounted) setState(() => _rows = r);
  }

  Future<void> _sendPending() async {
    setState(() => _sending = true);
    final n = await Zatca.sendPending();
    if (!mounted) return;
    setState(() => _sending = false);
    toast(context, '${tr('zatca_reported')}: $n');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(title: Text(tr('tax_invoices')), actions: [
        if (app.zatcaPhase2)
          IconButton(
            tooltip: tr('zatca_send_pending'),
            onPressed: _sending ? null : _sendPending,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload_outlined),
          ),
        IconButton(
          tooltip: tr('zatca_phase2'),
          icon: const Icon(Icons.verified_outlined),
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const ZatcaScreen()));
            _load();
          },
        ),
      ]),
      body: _rows.isEmpty
          ? Empty(icon: Icons.receipt_long_outlined, message: tr('no_invoices'))
          : ListView.separated(
              itemCount: _rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final r = _rows[i];
                final note = r['type'] == '381';
                final status = r['zatca_status'] as String?;
                return ListTile(
                  leading: Icon(note ? Icons.undo : Icons.receipt_long, color: note ? Colors.red : null),
                  title: Text(
                    '${note ? 'CN' : 'INV'}-${r['id']}  ${r['buyer'] ?? ''}',
                    style: TextStyle(decoration: r['voided'] == 1 ? TextDecoration.lineThrough : null),
                  ),
                  subtitle: Text([
                    app.dateTime(DateTime.parse(r['date'] as String)),
                    if (r['property'] != null) '${r['property']} / ${r['unit']}',
                  ].join('  ·  ')),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(app.money((r['total'] as num).toDouble()), style: const TextStyle(fontWeight: FontWeight.bold)),
                      Pill(tr('zatca_status_${status ?? 'phase1'}'), zatcaColor(status)),
                    ],
                  ),
                  onTap: () => openInvoice(context, r['id'] as int),
                  onLongPress: status == 'rejected' && r['zatca_message'] != null
                      ? () => showDialog(
                          context: context,
                          builder: (_) => AlertDialog(content: SelectableText('${r['zatca_message']}')))
                      : null,
                );
              },
            ),
    );
  }
}
