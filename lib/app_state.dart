import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'db.dart';
import 'strings.dart';

double r2(num v) => (v * 100).roundToDouble() / 100;

/// App-wide settings, kept in the database and exposed as a [ChangeNotifier].
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState i = AppState._();

  Map<String, String> _s = {};

  String get lang => _s['lang'] ?? 'ar';
  Locale get locale => Locale(lang);
  bool get rtl => S.rtl.contains(lang);
  String get currency => _s['currency'] ?? (lang == 'ar' ? 'ر.س' : 'SAR');
  int get decimals => int.tryParse(_s['decimals'] ?? '') ?? 2;

  /// VAT percent used on taxable leases and commissions (Saudi Arabia: 15).
  double get vatRate => double.tryParse(_s['vat_rate'] ?? '') ?? 15;

  /// The office (or company) that manages the properties: printed on every paper.
  String get officeName => _s['office_name'] ?? '';
  String get officeSlogan => _s['office_slogan'] ?? '';
  String get officePhone => _s['office_phone'] ?? '';
  String get officeAddress => _s['office_address'] ?? '';
  String get officeCr => _s['office_cr'] ?? '';
  String get taxNumber => _s['tax_number'] ?? '';
  String get footer => _s['footer'] ?? '';
  String get logo => _s['logo'] ?? '';
  bool get onboarded => _s['onboarded'] == '1';

  /// Default lease terms printed on contracts (editable in Settings).
  String get leaseTerms => _s['lease_terms'] ?? '';

  /// Saudi offices with a VAT number print the ZATCA QR code on tax invoices.
  bool get zatcaEnabled => RegExp(r'^3\d{13}3$').hasMatch(taxNumber);

  /// ZATCA Phase 2: set once the device is onboarded with Fatoora.
  bool get zatcaPhase2 => (_s['zatca_env'] ?? '').isNotEmpty;
  String get zatcaEnv => _s['zatca_env'] ?? '';
  bool get zatcaAutoSend => _s['zatca_auto'] == '1';

  Future<void> load() async {
    _s = await Db.settings();
    if (!_s.containsKey('lang')) {
      final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      if (S.langs.contains(device)) _s['lang'] = device;
    }
    Intl.defaultLocale = lang;
    notifyListeners();
  }

  /// For tests: settings without a database.
  void debugSet(Map<String, String> s) {
    _s = s;
    Intl.defaultLocale = lang;
  }

  Future<void> set(String key, String value) async {
    await Db.setSetting(key, value);
    _s[key] = value;
    if (key == 'lang') Intl.defaultLocale = value;
    notifyListeners();
  }

  String get(String key, [String fallback = '']) => _s[key] ?? fallback;

  String t(String key) => S.t(lang, key);

  String money(num v) {
    final f = NumberFormat.decimalPatternDigits(locale: 'en', decimalDigits: decimals);
    final n = f.format(v);
    return rtl ? '$n $currency' : '$currency $n';
  }

  /// A plain amount with thousands separators and no currency.
  // `+ 0.0` turns -0.0 into 0.0, so a zero deduction never prints as "-0.00".
  String amount(num v) => NumberFormat.decimalPatternDigits(locale: 'en', decimalDigits: decimals).format(v + 0.0);

  String number(num v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return NumberFormat('0.###', 'en').format(v);
  }

  String date(DateTime? d) => d == null ? '' : DateFormat('yyyy/MM/dd', 'en').format(d);
  String dateTime(DateTime d) => DateFormat('yyyy/MM/dd  HH:mm', 'en').format(d);
}

final app = AppState.i;
String tr(String key) => app.t(key);

/// [key] with {name} placeholders filled in.
String trf(String key, Map<String, Object> args) {
  var s = tr(key);
  args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
  return s;
}
