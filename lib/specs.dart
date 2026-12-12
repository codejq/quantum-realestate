import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'entity.dart';
import 'lease_logic.dart';
import 'print/docs.dart';
import 'widgets.dart';

/// How each kind of record is listed and edited (the generic screens).
const methods = ['cash', 'transfer', 'card', 'cheque'];

String _s(Object? v) => v == null ? '' : '$v';
String _join(List<Object?> parts) => parts.map(_s).where((e) => e.isNotEmpty).join('  ·  ');
double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

const _ownersRef = 'SELECT id, name FROM owners ORDER BY name';
const _propertiesRef = 'SELECT id, name FROM properties ORDER BY name';

final ownersSpec = Spec(
  table: 'owners',
  title: 'owners',
  one: 'new_owner',
  icon: Icons.person_rounded,
  listSql: '''SELECT o.*, (SELECT COUNT(*) FROM properties WHERE owner_id=o.id) AS props FROM owners o''',
  titleOf: (r) => _s(r['name']),
  subtitleOf: (r) => _join([r['mobile'], r['id_number'], '${r['props'] ?? 0} ${tr('properties')}']),
  fields: const [
    Fld('name', 'owner_name', required: true),
    Fld('id_number', 'id_number'),
    Fld('mobile', 'mobile', type: F.phone),
    Fld('phone2', 'phone2', type: F.phone),
    Fld('nationality', 'nationality'),
    Fld('tax_number', 'tax_number'),
    Fld('email', 'email', type: F.email),
    Fld('address', 'owner_address'),
    Fld('note', 'note', type: F.multiline),
  ],
);

Spec ownerBanksSpec(int ownerId) => Spec(
      table: 'owner_banks',
      title: 'bank_accounts',
      one: 'add_account',
      icon: Icons.account_balance_rounded,
      listSql: 'SELECT * FROM owner_banks WHERE owner_id=$ownerId',
      titleOf: (r) => _s(r['bank']),
      subtitleOf: (r) => _join([r['iban'], r['holder']]),
      fields: [
        Fld('owner_id', 'owner', type: F.ref, refSql: _ownersRef, required: true, initial: ownerId),
        const Fld('bank', 'bank', required: true),
        const Fld('iban', 'iban'),
        const Fld('holder', 'account_holder'),
      ],
    );

final propertiesSpec = Spec(
  table: 'properties',
  title: 'properties',
  one: 'new_property',
  icon: Icons.apartment_rounded,
  listSql: '''SELECT p.*, o.name AS owner,
      (SELECT COUNT(*) FROM units WHERE property_id=p.id) AS units,
      (SELECT COUNT(DISTINCT unit_id) FROM leases WHERE property_id=p.id AND status='active') AS rented
    FROM properties p LEFT JOIN owners o ON o.id=p.owner_id''',
  titleOf: (r) => _s(r['name']),
  subtitleOf: (r) => _join([
    r['type'] == null ? null : tr(_s(r['type'])),
    r['city'],
    r['owner'],
    '${r['units']} ${tr('units')} / ${r['rented']} ${tr('rented')}',
  ]),
  fields: const [
    Fld('type', 'property_type', type: F.choice, choicesTable: 'property_types', section: 'property_info'),
    Fld('name', 'property_name', required: true, section: 'property_info'),
    Fld('address', 'property_address', section: 'property_info'),
    Fld('city', 'city', section: 'property_info'),
    Fld('deed_no', 'deed_no', section: 'property_info'),
    Fld('electricity_no', 'electricity_no', section: 'property_info'),
    Fld('owner_id', 'owner', type: F.ref, refSql: _ownersRef, section: 'owner_info'),
    Fld('commission_pct', 'commission_pct', type: F.number, initial: 2.5, section: 'financial_settings'),
    Fld('commission_fixed', 'commission_fixed', type: F.number, section: 'financial_settings'),
    Fld('insurance_to', 'insurance_to', type: F.choice, choices: ['office', 'owner'], section: 'financial_settings'),
    Fld('water_to', 'water_to', type: F.choice, choices: ['office', 'owner'], section: 'financial_settings'),
    Fld('tax_to', 'tax_to', type: F.choice, choices: ['office', 'owner'], section: 'financial_settings'),
    Fld('rent_for', 'rent_for', type: F.choice, choices: ['owner', 'office'], section: 'financial_settings'),
    Fld('note', 'note', type: F.multiline, section: 'property_info'),
  ],
);

final unitsSpec = Spec(
  table: 'units',
  title: 'units',
  one: 'new_unit',
  icon: Icons.door_front_door_rounded,
  listSql: '''SELECT u.*, p.name AS property FROM units u JOIN properties p ON p.id=u.property_id''',
  titleOf: (r) => _s(r['name']),
  subtitleOf: (r) => _join([r['property'], r['floor'], app.money(_n(r['rent']))]),
  fields: const [
    Fld('property_id', 'property', type: F.ref, refSql: _propertiesRef, required: true),
    Fld('name', 'unit_name', required: true),
    Fld('type', 'unit_type', type: F.choice, choicesTable: 'unit_types'),
    Fld('floor', 'floor'),
    Fld('rent', 'annual_rent', type: F.number),
    Fld('every_months', 'pay_every_months', type: F.integer, initial: 6),
    Fld('rooms', 'rooms', type: F.integer),
    Fld('kitchens', 'kitchens', type: F.integer),
    Fld('bathrooms', 'bathrooms', type: F.integer),
    Fld('ac', 'ac'),
    Fld('electricity_no', 'electricity_no'),
    Fld('water_no', 'water_no'),
    Fld('note', 'note', type: F.multiline),
  ],
);

final tenantsSpec = Spec(
  table: 'tenants',
  title: 'tenants',
  one: 'new_tenant',
  icon: Icons.badge_rounded,
  listSql: '''SELECT t.*, (SELECT COUNT(*) FROM leases WHERE tenant_id=t.id AND status='active') AS active FROM tenants t''',
  titleOf: (r) => _s(r['name']),
  subtitleOf: (r) => _join([r['mobile'], r['id_number'], r['nationality']]),
  trailing: (r) => (r['active'] as int? ?? 0) > 0 ? Pill(tr('active'), Colors.green.shade700) : null,
  fields: const [
    Fld('name', 'tenant_name', required: true, section: 'tenant_info'),
    Fld('id_type', 'id_type', type: F.choice, choices: ['national_id', 'iqama', 'passport', 'cr'], section: 'tenant_info'),
    Fld('id_number', 'id_number', section: 'tenant_info'),
    Fld('id_issuer', 'id_issuer', section: 'tenant_info'),
    Fld('id_date', 'id_date', section: 'tenant_info'),
    Fld('nationality', 'nationality', section: 'tenant_info'),
    Fld('mobile', 'mobile', type: F.phone, section: 'tenant_info'),
    Fld('email', 'email', type: F.email, section: 'tenant_info'),
    Fld('tax_number', 'tax_number', section: 'tenant_info'),
    Fld('work', 'work', section: 'tenant_info'),
    Fld('work_address', 'work_address', section: 'tenant_info'),
    Fld('representative', 'representative', section: 'tenant_info'),
    Fld('guarantor_name', 'guarantor', section: 'guarantor_info'),
    Fld('guarantor_phone', 'guarantor_phone', type: F.phone, section: 'guarantor_info'),
    Fld('guarantor_address', 'guarantor_address', section: 'guarantor_info'),
    Fld('note', 'note', type: F.multiline, section: 'tenant_info'),
  ],
);

const voucherCategories = [
  'maintenance',
  'electricity',
  'water',
  'cleaning',
  'security',
  'salaries',
  'office_rent',
  'government_fees',
  'other',
];

final vouchersSpec = Spec(
  table: 'vouchers',
  title: 'payment_vouchers',
  one: 'new_payment_voucher',
  icon: Icons.outbox_rounded,
  listSql: '''SELECT v.*, p.name AS property, u.name AS unit FROM vouchers v
      LEFT JOIN properties p ON p.id=v.property_id LEFT JOIN units u ON u.id=v.unit_id''',
  titleOf: (r) => '#${r['id']}  ${_s(r['payee']).isEmpty ? tr(_s(r['category'])) : r['payee']}',
  subtitleOf: (r) => _join([app.date(parseDbDate(r['date'])), tr(_s(r['category'])), r['property'], app.money(_n(r['amount']))]),
  trailing: (r) => r['voided'] == 1 ? Pill(tr('voided'), Colors.red.shade700) : null,
  printDoc: paymentVoucherPdf,
  fields: const [
    Fld('date', 'date', type: F.date, required: true),
    Fld('category', 'category', type: F.choice, choices: voucherCategories),
    Fld('payee', 'paid_to'),
    Fld('amount', 'amount', type: F.number, required: true),
    Fld('method', 'method', type: F.choice, choices: methods),
    Fld('property_id', 'property', type: F.ref, refSql: _propertiesRef),
    Fld('charge_owner', 'charge_owner', type: F.check, initial: 1),
    Fld('voided', 'voided', type: F.check),
    Fld('note', 'note', type: F.multiline),
  ],
);

final payoutsSpec = Spec(
  table: 'owner_payouts',
  title: 'owner_payouts',
  one: 'new_owner_payout',
  icon: Icons.payments_rounded,
  listSql: 'SELECT p.*, o.name AS owner FROM owner_payouts p JOIN owners o ON o.id=p.owner_id',
  titleOf: (r) => '#${r['id']}  ${r['owner']}',
  subtitleOf: (r) => _join([app.date(parseDbDate(r['date'])), tr(_s(r['method'])), app.money(_n(r['amount']))]),
  printDoc: payoutPdf,
  fields: const [
    Fld('date', 'date', type: F.date, required: true),
    Fld('owner_id', 'owner', type: F.ref, refSql: _ownersRef, required: true),
    Fld('amount', 'amount', type: F.number, required: true),
    Fld('method', 'method', type: F.choice, choices: ['transfer', 'cash', 'cheque']),
    Fld('ref', 'reference'),
    Fld('note', 'note', type: F.multiline),
  ],
);

final maintenanceSpec = Spec(
  table: 'maintenance',
  title: 'maintenance_requests',
  one: 'new_request',
  icon: Icons.handyman_rounded,
  listSql: '''SELECT m.*, p.name AS property, u.name AS unit FROM maintenance m
      LEFT JOIN properties p ON p.id=m.property_id LEFT JOIN units u ON u.id=m.unit_id''',
  titleOf: (r) => _s(r['title']),
  subtitleOf: (r) => _join([app.date(parseDbDate(r['date'])), r['property'], r['unit'], if (_n(r['cost']) > 0) app.money(_n(r['cost']))]),
  trailing: (r) => Pill(tr(_s(r['status'])), switch (r['status']) {
    'done' => Colors.green.shade700,
    'in_progress' => Colors.orange.shade800,
    _ => Colors.red.shade700,
  }),
  fields: const [
    Fld('date', 'date', type: F.date, required: true),
    Fld('title', 'request_title', required: true),
    Fld('property_id', 'property', type: F.ref, refSql: _propertiesRef),
    Fld('unit_id', 'unit', type: F.ref, refSql: "SELECT u.id, p.name || ' / ' || u.name AS name FROM units u JOIN properties p ON p.id=u.property_id ORDER BY p.name, u.id"),
    Fld('tenant_id', 'tenant', type: F.ref, refSql: 'SELECT id, name FROM tenants ORDER BY name'),
    Fld('status', 'status', type: F.choice, choices: ['open', 'in_progress', 'done']),
    Fld('cost', 'cost', type: F.number),
    Fld('done_on', 'done_on', type: F.date),
    Fld('details', 'details', type: F.multiline),
  ],
);

final custodiansSpec = Spec(
  table: 'custodians',
  title: 'custodians',
  one: 'new_custodian',
  icon: Icons.account_box_rounded,
  listSql: '''SELECT c.*, (SELECT IFNULL(SUM(CASE kind WHEN 'issue' THEN amount ELSE -amount END),0)
      FROM custody_moves WHERE custodian_id=c.id) AS balance FROM custodians c''',
  titleOf: (r) => _s(r['name']),
  subtitleOf: (r) => _join([r['phone'], '${tr('open_balance')}: ${app.money(_n(r['balance']))}']),
  fields: const [
    Fld('name', 'name', required: true),
    Fld('phone', 'mobile', type: F.phone),
    Fld('note', 'note', type: F.multiline),
  ],
);

final custodyMovesSpec = Spec(
  table: 'custody_moves',
  title: 'custody_moves',
  one: 'new_custody_move',
  icon: Icons.account_balance_wallet_rounded,
  listSql: '''SELECT m.*, c.name AS custodian, p.name AS property FROM custody_moves m
      JOIN custodians c ON c.id=m.custodian_id LEFT JOIN properties p ON p.id=m.property_id''',
  titleOf: (r) => '${r['custodian']}  ·  ${tr(_s(r['kind']))}',
  subtitleOf: (r) => _join([app.date(parseDbDate(r['date'])), r['property'], app.money(_n(r['amount'])), r['note']]),
  fields: const [
    Fld('date', 'date', type: F.date, required: true),
    Fld('custodian_id', 'custodian', type: F.ref, refSql: 'SELECT id, name FROM custodians ORDER BY name', required: true),
    Fld('kind', 'move_kind', type: F.choice, choices: ['issue', 'expense', 'return']),
    Fld('amount', 'amount', type: F.number, required: true),
    Fld('property_id', 'property', type: F.ref, refSql: _propertiesRef),
    Fld('note', 'note', type: F.multiline),
  ],
);

/// Opens a generic list.
void openList(BuildContext context, Spec s, {String? where, List<Object?> args = const [], Rec initial = const {}, String? title}) =>
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => EntityList(s, where: where, args: args, initial: initial, title: title)));
