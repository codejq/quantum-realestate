# Quantum Real Estate: project context

Offline real estate office app (Arabic and English) for Android and Windows, by
Quantum Billing. In the app it is called **Quantum Aqar / كوانتم عقار**; the repo,
release files and website say **Quantum Real Estate**. Sister project:
[quantum-pos-offline](https://github.com/codejq/quantum-pos-offline), where the ZATCA
code, web access, About text and website come from. When the POS already does
something, copy its approach.

## Stack

- Flutter (stable) + SQLite: `sqflite` on Android, `sqflite_common_ffi` on Windows,
  Linux and in tests. Package `quantum_aqar`, Android id `com.quantumbilling.aqar`,
  Windows exe `quantum_aqar.exe`.
- No platform folders in git. CI runs `flutter create --org com.quantumbilling
  --project-name quantum_aqar --platforms ...` and then `dart run
  flutter_launcher_icons` (Windows uses `-f tool/icons_windows.yaml`). Only `android/app/build.gradle.kts` (signing) and the
  Android `strings.xml` app names are kept.
- Version is in `pubspec.yaml` (`1.0.0+1`). The release tag (`v1.0.1`) must match the
  pubspec version, because the Windows updater compares the two.

## Layout

- `lib/main.dart`: start-up, theme (brand `0xFF14707A`), `navigatorKey`, Windows update check.
- `lib/db.dart`: schema and queries. One file `quantum_aqar.db`; `AQAR_DB` overrides
  its path on desktop.
- `lib/windows_data.dart`: on Windows the database is in `%APPDATA%\QuantumRealEstate`.
  Early builds kept it under the working folder (`.dart_tool\sqflite_common_ffi\databases`);
  it is copied from there once, never over an existing file.
- `installer/quantum-realestate.iss`: Inno Setup, per-user install (no admin) to
  `%LOCALAPPDATA%\Programs\Quantum Real Estate`. Fixed AppId (never change it). Never
  ships, replaces or deletes the data folder; uninstall asks before deleting it and a
  silent uninstall keeps it. `/RELAUNCH` reopens the app after a silent update.
- `lib/app_state.dart`: settings, language, money and date formats, `tr()` / `trf()`.
- `lib/strings.dart`: every UI text as `'key': ['English', 'Arabic']`.
  `test/strings_test.dart` fails when a key used in code is missing or has no Arabic.
- `lib/specs.dart`, `lib/entity.dart`: generic list and form screens for owners,
  tenants, properties, units and the like.
- `lib/lease_logic.dart`: payment schedules, increases, VAT, receipts allocation.
- `lib/screens/`: home, leases, rent status, receipts, invoices, reports, settings, web, zatca.
- `lib/print/a4.dart` + `docs.dart`: the one A4 template used for every paper and
  report. `lib/reports_data.dart` builds the ten reports.
- `lib/zatca/` + `lib/zatca.dart` + `lib/invoicing.dart`: ZATCA Phase 1 QR and Phase 2
  (simplified invoices and credit notes, signed on the device), copied from the POS.
- `lib/web/`: local web access (HttpServer on port 8080, 6-digit PIN, cookie
  `qa_session`, header `X-QA`), like the POS.
- `lib/about.dart`: About dialog, Quantum Billing link (`billingUrl`, same URLs as the
  POS), update dialogs.
- `lib/updater.dart`: Windows updates from GitHub `releases/latest`: an installed copy
  (has `unins000.exe`) runs the new setup silently, an unzipped copy gets the zip.
- `assets/icon/`: app icon (`icon.png`, adaptive `icon_bg.png` / `icon_fg.png`),
  colours from the app header gradient `1F4E5F → 14707A → 1B8A5A`.
- `assets/fonts/`: Mothanna for Arabic (merged with Cairo's Latin glyphs by
  `tool/build_font.py`), Cairo for English.
- `docs/`: GitHub Pages website https://codejq.github.io/quantum-realestate/ (`index.html`, `privacy.html`), `PLAN.md`, screenshots
  (`screenshots/` desktop, `screenshots/mobile/` phone, `small/` JPG copies for the site).

## Conventions

- Every text in both languages; Arabic is right-to-left.
- Arabic is always set in Mothanna, in the app and on paper. On English papers use
  `tx()` from `a4.dart` instead of `pw.Text`: it splits out Arabic runs and draws them
  right-to-left in Mothanna (the pdf package only shapes Arabic in RTL text). Call
  `await pdfFonts()` before building a document.
- Every printout and report uses the A4 template in `lib/print`.
- Nothing leaves the device unless the user starts it (ZATCA, sharing, backup, web
  access, Windows update check).
- Money is rounded through `app.amount()`; never print `-0.00`.

## Commands

```
NO_NETWORK=1 flutter test           # all tests offline (skips the live ZATCA sandbox test)
flutter analyze
AQAR_DB=/tmp/demo.db AQAR_LANG=ar flutter test tool/seed_demo.dart   # demo data
AQAR_DB=/tmp/demo.db flutter run -d windows                          # run on that data
python3 tool/build_font.py          # rebuild the merged Mothanna font
```

## CI and releases

- `.github/workflows/tests.yml`: analyze and tests, including the live ZATCA sandbox.
- `.github/workflows/build.yml`: Android APK + AAB, the zipped Windows app and the
  installer as artifacts on every push to main. The Windows job also installs a 0.9.0
  build, lets the app make its database, upgrades and uninstalls, and fails if the
  data changed. A `v*` tag or a release published on GitHub also
  attaches `quantum-realestate.apk`, `quantum-realestate.aab` and
  `quantum-realestate-windows.zip` and `quantum-realestate-setup.exe` to the release, so
  `releases/latest/download/<file>` links stay the same.
- To release: bump `version:` in `pubspec.yaml`, push, then publish a release on GitHub
  with the tag `v<version>`. Windows apps update themselves from it; Android and iOS go
  through the stores.
- Google Play: app `com.quantumbilling.aqar`, listed as **Quantum Real Estate** (Arabic
  كوانتم عقار). A `v*` tag (or a manual Build run with `publish`) uploads the AAB to the
  production track (`GOOGLE_PLAY_JSON_KEY` secret); release notes are in
  `distribution/whatsnew/`. The upload key is kept outside the repo.
- Android is signed with the upload key when the `ANDROID_KEYSTORE_*` secrets exist,
  otherwise with debug keys. CI adds the `INTERNET` permission to the release manifest.
- No iOS build yet (needs a Mac runner and an Apple developer account).

## Open items

- Confirm the Mothanna font may be published in this public repo.
- B2B standard tax invoices, Hijri dates.
