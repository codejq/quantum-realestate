# Quantum Real Estate

An offline real estate office app in Arabic and English, for Android and Windows.
Everything is kept in one SQLite file on the device; only ZATCA reporting needs the
internet.

Website: https://codejq.github.io/quantum-realestate/

## Download

- **Android:** [quantum-realestate.apk](https://github.com/codejq/quantum-realestate/releases/latest/download/quantum-realestate.apk)
- **Windows installer:** [quantum-realestate-setup.exe](https://github.com/codejq/quantum-realestate/releases/latest/download/quantum-realestate-setup.exe).
  Run it again with a newer version to update: it replaces the program files only.
- **Windows, no install:** [quantum-realestate-windows.zip](https://github.com/codejq/quantum-realestate/releases/latest/download/quantum-realestate-windows.zip) (unzip and run `quantum_aqar.exe`)

On Windows the data is kept in `%APPDATA%\QuantumRealEstate`, outside the program folder.
Installing, updating and uninstalling never change it; the uninstaller only deletes it
if you say yes when it asks.
- **Google Play bundle:** [quantum-realestate.aab](https://github.com/codejq/quantum-realestate/releases/latest/download/quantum-realestate.aab)

All versions are on the [releases page](https://github.com/codejq/quantum-realestate/releases).
The Windows app checks this page when it starts (and from Settings > About) and offers
to update itself, with the installer if it was installed, or the zip if it was unzipped. Android and iOS will be updated through their stores.
Publishing a release with a new tag such as `v1.0.1` (or pushing the tag) builds the files and attaches them to it.

![Home](docs/screenshots/ar-01-home.png)

## What it does

- Properties, units, owners and tenants.
- Lease contracts with a payment schedule (monthly, quarterly, yearly), yearly increase,
  deposit, office commission, water and services, and VAT on commercial leases.
- Rent status: overdue, due in 30 days and regular installments, with receipt in one tap.
- Receipt vouchers, payment vouchers (expenses), owner payments, maintenance requests and
  cash custody.
- ZATCA e-invoicing: Phase 1 QR, or Phase 2 simplified tax invoices and credit notes
  signed on the device and reported when online (code from
  [quantum-pos-offline](https://github.com/codejq/quantum-pos-offline)).
- Ten reports: tenant and owner statements, income and expenses, net per property,
  overdue rents, rented and vacant units, leases ending soon, VAT, custody, maintenance.
- One A4 template for every printed paper and report, with the office header, logo and
  footer. Arabic is set in the Mothanna font.
- Web access like the POS: turn it on in Settings, then open the address on a computer
  on the same Wi-Fi and sign in with the PIN shown in the app.
- Backup and restore.
- About in Settings, with a link to [Quantum Billing](https://www.quantum-billing.com/en),
  the bigger system from the same team, for offices that need branches, accounting or
  more users.

## Screenshots

| | |
|---|---|
| ![Units](docs/screenshots/ar-03-property-units.png) | ![Lease](docs/screenshots/ar-09-lease.png) |
| ![Rent status](docs/screenshots/en-05-rent-status.png) | ![Tenant statement](docs/screenshots/en-07-report.png) |
| ![Lease contract](docs/screenshots/print-ar-lease.png) | ![Tax invoice](docs/screenshots/print-en-invoice.png) |

| ![Phone home](docs/screenshots/mobile/en-01-home.png) | ![Phone rent status](docs/screenshots/mobile/ar-04-rent-status.png) |

More in [docs/screenshots](docs/screenshots) and on the [website](https://codejq.github.io/quantum-realestate/).

## Build

Flutter stable. The platform folders are generated, as in the CI workflow:

```
flutter create --org com.quantumbilling --project-name quantum_aqar --platforms android,windows .
rm -f test/widget_test.dart
flutter pub get
dart run flutter_launcher_icons
flutter run
```

Tests run offline with `NO_NETWORK=1 flutter test`. The live ZATCA sandbox test runs in
GitHub Actions (`.github/workflows/tests.yml`), and `build.yml` builds the Android APK and
AAB and the Windows app.

Demo data: `AQAR_DB=/tmp/demo.db AQAR_LANG=ar flutter test tool/seed_demo.dart`, then run
the desktop app with the same `AQAR_DB`.

Design notes and decisions are in [docs/PLAN.md](docs/PLAN.md).

## Fonts

`assets/fonts/Mothanna.ttf` is the Mothanna Arabic font merged with Cairo's Latin glyphs
(`tool/build_font.py`). Cairo is under the SIL Open Font License
(`assets/fonts/Cairo-OFL.txt`).
