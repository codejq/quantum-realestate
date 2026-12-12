import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../lease_logic.dart';
import '../specs.dart';
import '../widgets.dart';
import 'invoices.dart';
import 'lease_form.dart';
import 'leases.dart';
import 'owner_screen.dart';
import 'property_screen.dart';
import 'receipts.dart';
import 'rent_status.dart';
import 'reports.dart';
import 'settings.dart';
import '../entity.dart';

/// The home page: the office's figures at a glance and a tile for each module.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Rec _stats = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final day = dbDate(today());
    final soon = dbDate(today().add(const Duration(days: 31)));
    final r = (await Db.rows('''SELECT
        (SELECT COUNT(*) FROM properties) AS properties,
        (SELECT COUNT(*) FROM units) AS units,
        (SELECT COUNT(DISTINCT unit_id) FROM leases WHERE status='active') AS rented,
        (SELECT IFNULL(SUM(i.amount-i.paid),0) FROM installments i JOIN leases l ON l.id=i.lease_id
           WHERE l.status='active' AND i.paid < i.amount-0.004 AND i.due<?) AS overdue,
        (SELECT IFNULL(SUM(i.amount-i.paid),0) FROM installments i JOIN leases l ON l.id=i.lease_id
           WHERE l.status='active' AND i.paid < i.amount-0.004 AND i.due>=? AND i.due<?) AS soon''', [day, day, soon]))
        .first;
    if (mounted) setState(() => _stats = r);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final tiles = <(IconData, Color, String, Widget)>[
      (Icons.apartment_rounded, const Color(0xFF1565C0), 'properties', EntityList(propertiesOpenSpec)),
      (Icons.person_rounded, const Color(0xFF5E35B1), 'owners', EntityList(ownersOpenSpec)),
      (Icons.badge_rounded, const Color(0xFF0288D1), 'tenants', EntityList(tenantsSpec)),
      (Icons.description_rounded, const Color(0xFF00897B), 'leases', const LeasesScreen()),
      (Icons.event_note_rounded, const Color(0xFFC62828), 'rent_status', const RentStatusScreen()),
      (Icons.move_to_inbox_rounded, const Color(0xFF2E7D32), 'receipts', const ReceiptsScreen()),
      (Icons.outbox_rounded, const Color(0xFFEF6C00), 'payment_vouchers', EntityList(vouchersSpec)),
      (Icons.payments_rounded, const Color(0xFF6D4C41), 'owner_payouts', EntityList(payoutsSpec)),
      (Icons.receipt_long_rounded, const Color(0xFF3949AB), 'tax_invoices', const InvoicesScreen()),
      (Icons.handyman_rounded, const Color(0xFF546E7A), 'maintenance_requests', EntityList(maintenanceSpec)),
      (Icons.account_balance_wallet_rounded, const Color(0xFFD81B60), 'cash_custody', const _CustodyScreen()),
      (Icons.insights_rounded, const Color(0xFF00838F), 'reports', const ReportsScreen()),
      (Icons.tune_rounded, const Color(0xFF455A64), 'settings', const SettingsScreen()),
    ];
    int n(String k) => (_stats[k] as num?)?.toInt() ?? 0;
    double m(String k) => (_stats[k] as num?)?.toDouble() ?? 0;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(const LeaseForm()),
        icon: const Icon(Icons.note_add_rounded),
        label: Text(tr('new_lease')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          Container(
            decoration: const BoxDecoration(
              gradient: blueGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 16, 16, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconBadge(Icons.location_city_rounded, Color(0xFF64B5F6), size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.officeName.isEmpty ? tr('app') : app.officeName,
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                    Text(app.date(DateTime.now()), style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _stat(tr('properties'), '${n('properties')}'),
                _stat(tr('units'), '${n('units')}'),
                _stat(tr('rented'), '${n('rented')}'),
                _stat(tr('vacant'), '${n('units') - n('rented')}'),
                _stat(tr('overdue'), app.amount(m('overdue')), color: const Color(0xFFFF8A80)),
                _stat(tr('due_in_30_days'), app.amount(m('soon')), color: const Color(0xFFFFD180)),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 900 ? 6 : (MediaQuery.sizeOf(context).width > 600 ? 4 : 3),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: MediaQuery.sizeOf(context).width > 900 ? 1.5 : 1,
              children: [
                for (final t in tiles)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(t.$4),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        IconBadge(t.$1, t.$2, size: 52),
                        const SizedBox(height: 8),
                        Text(tr(t.$3), textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _stat(String label, String value, {Color color = Colors.white}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );
}

/// Cash custody: the people holding office cash, and the money given, spent and returned.
class _CustodyScreen extends StatelessWidget {
  const _CustodyScreen();

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: BlueBar(
            title: Text(tr('cash_custody')),
            bottom: TabBar(
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.white,
              tabs: [Tab(text: tr('custody_moves')), Tab(text: tr('custodians'))],
            ),
          ),
          body: TabBarView(children: [
            EntityList(custodyMovesSpec, bar: false),
            EntityList(custodiansSpec, bar: false),
          ]),
        ),
      );
}
