import 'package:flutter/material.dart';

import '../about.dart';
import '../app_state.dart';
import '../db.dart';
import '../print/a4.dart';
import '../print/docs.dart';
import '../reports_data.dart';
import '../widgets.dart';

export '../reports_data.dart' show Reports;

const _icons = {
  Reports.tenantStatement: (Icons.badge_rounded, Color(0xFF0288D1)),
  Reports.ownerStatement: (Icons.person_rounded, Color(0xFF5E35B1)),
  Reports.incomeExpenses: (Icons.swap_vert_rounded, Color(0xFF2E7D32)),
  Reports.netPerProperty: (Icons.apartment_rounded, Color(0xFF00897B)),
  Reports.overdue: (Icons.warning_amber_rounded, Color(0xFFC62828)),
  Reports.occupancy: (Icons.door_front_door_rounded, Color(0xFF1565C0)),
  Reports.expiring: (Icons.event_busy_rounded, Color(0xFFEF6C00)),
  Reports.vat: (Icons.percent_rounded, Color(0xFF6D4C41)),
  Reports.custody: (Icons.account_balance_wallet_rounded, Color(0xFFD81B60)),
  Reports.maintenance: (Icons.handyman_rounded, Color(0xFF546E7A)),
};

/// The reports menu.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: BlueBar(title: Text(tr('reports'))),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 5 : 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final r in Reports.values)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportScreen(r))),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      IconBadge(_icons[r]!.$1, _icons[r]!.$2, size: 48),
                      const SizedBox(height: 8),
                      Text(tr(r.key),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
            ],
          ),
          // The bigger system from the same team, for offices that outgrow these reports.
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: InkWell(
              onTap: openBilling,
              child: Text(
                tr('more_reports'),
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 12, color: Theme.of(context).hintColor, decoration: TextDecoration.underline),
              ),
            ),
          ),
        ]),
      );
}

/// One report: its period and party, shown on screen and printed on the A4 template.
class ReportScreen extends StatefulWidget {
  const ReportScreen(this.kind, {super.key, this.ownerId, this.tenantId});
  final Reports kind;
  final int? ownerId;
  final int? tenantId;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  Period _period = Period.year();
  List<Rec> _parties = [];
  int? _party;
  ReportData? _data;

  Reports get k => widget.kind;

  @override
  void initState() {
    super.initState();
    _party = widget.ownerId ?? widget.tenantId;
    _init();
  }

  Future<void> _init() async {
    if (k.party != null) {
      _parties = await Db.rows('SELECT id, name FROM ${k.party}s ORDER BY name');
      _party ??= _parties.firstOrNull?['id'] as int?;
    }
    await _load();
  }

  Future<void> _load() async {
    if (k.party != null && _party == null) {
      if (mounted) setState(() => _data = ReportData(tr(k.key)));
      return;
    }
    final d = await buildReport(k, from: _period.from, to: _period.to, partyId: _party);
    if (mounted) setState(() => _data = d);
  }

  String get _periodText => '${app.date(_period.from)} - ${app.date(_period.to.subtract(const Duration(days: 1)))}';

  void _print() {
    final d = _data;
    if (d == null) return;
    final title = d.subtitle == null || d.subtitle!.isEmpty ? d.title : '${d.title}: ${d.subtitle}';
    PdfScreen.open(context, title,
        () => reportPdf(title, period: k.needsPeriod ? _periodText : null, tables: d.tables, totals: d.totals),
        fileName: k.key);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: BlueBar(title: Text(tr(k.key)), actions: [
        IconButton(tooltip: tr('print'), icon: const Icon(Icons.print_rounded), onPressed: d == null ? null : _print),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        if (k.needsPeriod)
          PeriodBar(
              value: _period,
              onChanged: (p) {
                setState(() => _period = p);
                _load();
              }),
        if (k.party != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: DropdownButtonFormField<int>(
              key: ValueKey('$_party${_parties.length}'),
              initialValue: _parties.any((p) => p['id'] == _party) ? _party : null,
              decoration: InputDecoration(labelText: tr(k.party!)),
              items: [for (final p in _parties) DropdownMenuItem(value: p['id'] as int, child: Text('${p['name']}'))],
              onChanged: (v) {
                setState(() => _party = v);
                _load();
              },
            ),
          ),
        if (d == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        if (d != null) ...[
          for (final t in d.tables) _table(context, t),
          if (d.totals.isNotEmpty)
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  for (final (i, e) in d.totals.indexed) KV(e.$1, e.$2, bold: i == d.totals.length - 1),
                ]),
              ),
            ),
        ],
      ]),
    );
  }

  Widget _table(BuildContext context, A4Table t) {
    final cs = Theme.of(context).colorScheme;
    Widget row(List<String> cells, {TextStyle? style, Color? color}) => Container(
          color: color,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            for (final (i, c) in cells.indexed)
              Expanded(
                flex: t.flex[i],
                child: Text(c, style: style, textAlign: t.numeric.contains(i) ? TextAlign.end : TextAlign.start),
              ),
          ]),
        );
    return Section(title: t.caption ?? tr(k.key), children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: (MediaQuery.sizeOf(context).width - 48).clamp(640, 2000),
          child: Column(children: [
            row(t.headers, style: const TextStyle(fontWeight: FontWeight.bold), color: cs.primaryContainer),
            if (t.rows.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(tr('no_data'))),
            for (final (i, r) in t.rows.indexed)
              row(r, color: i.isOdd ? cs.surfaceContainerHighest.withValues(alpha: 0.4) : null),
            if (t.total != null)
              row(t.total!, style: const TextStyle(fontWeight: FontWeight.bold), color: cs.secondaryContainer),
          ]),
        ),
      ),
    ]);
  }
}
