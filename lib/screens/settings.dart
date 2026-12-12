import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../about.dart';
import '../app_state.dart';
import '../db.dart';
import '../strings.dart';
import '../updater.dart';
import '../widgets.dart';
import 'home.dart';
import '../web/server.dart';
import 'web.dart';
import 'zatca.dart';

/// The office's details printed on every paper, language, VAT, lease terms,
/// ZATCA and backups.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _office = [
    ('office_name', 'office_name'),
    ('office_slogan', 'office_slogan'),
    ('office_phone', 'office_phone'),
    ('office_address', 'office_address'),
    ('office_cr', 'office_cr'),
    ('tax_number', 'vat_number'),
  ];

  late final _c = {
    for (final f in [..._office.map((e) => e.$1), 'vat_rate', 'currency', 'lease_terms', 'footer'])
      f: TextEditingController(text: switch (f) {
        'vat_rate' => app.number(app.vatRate),
        'currency' => app.get('currency'),
        _ => app.get(f),
      })
  };

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(String key, String v) async {
    await app.set(key, v.trim());
    if (mounted) setState(() {});
  }

  Future<void> _backup() async {
    final d = await Db.db;
    await d.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final stamp = DateTime.now().toIso8601String().substring(0, 16).replaceAll(RegExp(r'[:T]'), '-');
    final out = File(p.join((await getTemporaryDirectory()).path, 'quantum-aqar-$stamp.db'));
    await File(await Db.path()).copy(out.path);
    if (Platform.isAndroid || Platform.isIOS) {
      await SharePlus.instance.share(ShareParams(files: [XFile(out.path)], subject: p.basename(out.path)));
      return;
    }
    // Desktop: let the user choose where to keep the backup.
    final target = await FilePicker.saveFile(fileName: p.basename(out.path), bytes: await out.readAsBytes());
    if (target == null) return;
    if (mounted) toast(context, tr('backup_saved'));
  }

  Future<void> _restore() async {
    final r = await FilePicker.pickFiles();
    final path = r.firstOrNull?.path;
    if (path == null || !mounted) return;
    if (!await confirm(context, tr('restore_confirm'))) return;
    final ok = await Db.restore(File(path));
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('bad_backup'));
      return;
    }
    await app.load();
    if (!mounted) return;
    toast(context, tr('restored'));
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
  }

  /// The logo is kept in the settings table, so backups include it.
  Future<void> _pickLogo() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    final path = r.firstOrNull?.path;
    if (path == null) return;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    if (bytes.length > 512 * 1024) {
      toast(context, tr('logo_too_big'));
      return;
    }
    await _save('logo', base64.encode(bytes));
  }

  Widget _field(String key, String label, {int lines = 1, TextInputType? type}) => TextField(
        controller: _c[key],
        minLines: lines,
        maxLines: lines == 1 ? 1 : 12,
        keyboardType: type,
        decoration: InputDecoration(
          labelText: tr(label),
          alignLabelWithHint: lines > 1,
          // An empty currency falls back to SAR, so show that instead of a blank box.
          hintText: key == 'currency' ? app.currency : null,
          floatingLabelBehavior: key == 'currency' ? FloatingLabelBehavior.always : null,
        ),
        onChanged: (v) => _save(key, v),
      );

  @override
  Widget build(BuildContext context) {
    final vatOk = app.zatcaEnabled;
    return Scaffold(
      appBar: BlueBar(title: Text(tr('settings'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Section(title: tr('language'), icon: Icons.translate_rounded, children: [
          SegmentedButton<String>(
            segments: [for (final l in S.langs) ButtonSegment(value: l, label: Text(S.t(l, 'lang_name')))],
            selected: {app.lang},
            onSelectionChanged: (s) => _save('lang', s.first),
          ),
        ]),
        Section(title: tr('office_info'), icon: Icons.business_rounded, children: [
          FieldGrid(children: [
            for (final f in _office) _field(f.$1, f.$2, type: f.$1 == 'tax_number' ? TextInputType.number : null),
            _field('vat_rate', 'vat_rate', type: const TextInputType.numberWithOptions(decimal: true)),
            _field('currency', 'currency'),
          ]),
          if (app.taxNumber.isNotEmpty && !vatOk)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('zatca_bad_vat'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 8),
          Row(children: [
            if (app.logo.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Image.memory(base64.decode(app.logo), height: 48),
              ),
            OutlinedButton.icon(onPressed: _pickLogo, icon: const Icon(Icons.image_rounded), label: Text(tr('logo'))),
            if (app.logo.isNotEmpty)
              TextButton(onPressed: () => _save('logo', ''), child: Text(tr('remove'))),
          ]),
        ]),
        Section(title: tr('printing'), icon: Icons.print_rounded, children: [
          _field('lease_terms', 'lease_terms', lines: 5),
          const SizedBox(height: 12),
          _field('footer', 'footer', lines: 2),
        ]),
        Section(title: tr('zatca_phase2'), icon: Icons.verified_rounded, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(app.zatcaPhase2 ? Icons.verified_rounded : Icons.qr_code_2_rounded,
                color: app.zatcaPhase2 ? Colors.green : null),
            title: Text(app.zatcaPhase2 ? tr('zatca_connected') : (vatOk ? tr('zatca_phase1_on') : tr('zatca_off'))),
            subtitle: Text(tr('zatca_settings_hint')),
            trailing: const Icon(Icons.chevron_right_rounded),
            enabled: vatOk,
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const ZatcaScreen()));
              if (mounted) setState(() {});
            },
          ),
        ]),
        Section(title: tr('web'), icon: Icons.language_rounded, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(WebServer.running.value ? Icons.wifi_tethering_rounded : Icons.wifi_tethering_off_rounded,
                color: WebServer.running.value ? Colors.green : null),
            title: Text(tr(WebServer.running.value ? 'web_on' : 'web_off')),
            subtitle: Text(tr('web_hint')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const WebScreen()));
              if (mounted) setState(() {});
            },
          ),
        ]),
        Section(title: tr('backup'), icon: Icons.backup_rounded, children: [
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.backup_rounded), title: Text(tr('backup')), onTap: _backup),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.settings_backup_restore_rounded),
              title: Text(tr('restore')),
              onTap: _restore),
        ]),
        Section(title: tr('about'), icon: Icons.info_outline_rounded, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline_rounded),
            title: FutureBuilder<String>(
              future: appVersion(),
              builder: (_, v) => Text('${tr('app')} ${v.data ?? ''}'.trim()),
            ),
            subtitle: Text(tr('about_offline')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showAbout(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.open_in_new_rounded),
            title: Text(tr('more_need')),
            subtitle: Text(tr('more_from_us')),
            onTap: openBilling,
          ),
          if (Updater.supported)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.system_update_rounded),
              title: Text(tr('check_updates')),
              onTap: () => checkForUpdates(context),
            ),
        ]),
        const SizedBox(height: 24),
      ]),
    );
  }
}
