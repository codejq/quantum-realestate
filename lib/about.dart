import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'updater.dart';
import 'widgets.dart';

/// Quantum Billing, the bigger system from the same team, in the app's language.
String get billingUrl =>
    app.lang == 'ar' ? 'https://www.quantum-billing.com/ar/' : 'https://www.quantum-billing.com/en';
const sourceUrl = 'https://github.com/${Updater.repo}';

Future<void> openUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
Future<void> openBilling() => openUrl(billingUrl);

/// Lets the start-up update check show its dialog over whatever screen is open.
final navKey = GlobalKey<NavigatorState>();

/// The installed version, such as 1.0.0.
Future<String> appVersion() async {
  try {
    return (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    return '';
  }
}

/// The About dialog: version, offline note, source code, the bigger system,
/// and on Windows the update check.
Future<void> showAbout(BuildContext context) => showDialog(
      context: context,
      builder: (c) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset('assets/icon/icon.png', width: 84, height: 84),
            ),
            const SizedBox(height: 12),
            Text(tr('app'), style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            FutureBuilder<String>(
              future: appVersion(),
              builder: (_, s) =>
                  Text(trf('version', {'v': s.data ?? ''}), style: TextStyle(color: Theme.of(c).hintColor)),
            ),
            const SizedBox(height: 8),
            Text(tr('about_offline'), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.open_in_new_rounded),
              title: Text(tr('more_need')),
              subtitle: Text(tr('more_from_us')),
              onTap: openBilling,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.code_rounded),
              title: Text(tr('source_code')),
              subtitle: const Text('github.com/${Updater.repo}', textDirection: TextDirection.ltr),
              onTap: () => openUrl(sourceUrl),
            ),
            if (Updater.supported)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.system_update_rounded),
                title: Text(tr('check_updates')),
                onTap: () => checkForUpdates(c),
              ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('ok')))],
      ),
    );

/// Looks for a newer Windows release. With [quiet] (the start-up check) it
/// says nothing when there is no update, GitHub can't be reached, or the user
/// skipped that version.
Future<void> checkForUpdates(BuildContext context, {bool quiet = false}) async {
  if (!Updater.supported) return;
  final current = await appVersion();
  Release? r;
  try {
    r = await Updater.check(current);
  } catch (_) {
    if (!quiet && context.mounted) toast(context, tr('update_offline'));
    return;
  }
  if (!context.mounted) return;
  if (r == null) {
    if (!quiet) toast(context, tr('up_to_date'));
    return;
  }
  if (quiet && app.get('skip_update') == r.version) return;
  final rel = r;
  final go = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(trf('update_available', {'v': rel.version})),
      content: Text(tr('update_hint')),
      actions: [
        if (quiet) TextButton(onPressed: () => Navigator.pop(c, 'skip'), child: Text(tr('update_skip'))),
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('update_later'))),
        FilledButton(onPressed: () => Navigator.pop(c, 'go'), child: Text(tr('update_now'))),
      ],
    ),
  );
  if (go == 'skip') await app.set('skip_update', rel.version);
  if (go != 'go' || !context.mounted) return;
  if (!Updater.canWrite(File(Platform.resolvedExecutable).parent.path)) {
    toast(context, tr('update_no_write'));
    await openUrl(Updater.releasesPage);
    return;
  }
  final progress = ValueNotifier<double?>(null);
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('updating')),
        const SizedBox(height: 16),
        ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, v, __) => LinearProgressIndicator(value: v),
        ),
      ]),
    ),
  );
  try {
    await Updater.install(rel, progress: (v) => progress.value = v);
    exit(0);
  } catch (_) {
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    toast(context, tr('update_failed'));
  }
}

/// The quiet check a few seconds after a Windows start.
void startupUpdateCheck() {
  if (!Updater.supported) return;
  Future.delayed(const Duration(seconds: 4), () {
    final c = navKey.currentContext;
    if (c != null && c.mounted) checkForUpdates(c, quiet: true);
  });
}
