# Quantum Aqar: offline real estate management (plan)

Working notes for the build. Feature reference: Mohamed's screenshots of his online
"Saudi Aqar" system (properties, units, owners, leases, rent status, vouchers,
maintenance, custody, reports, lease contract print).

## Decisions

- **Stack:** Flutter + SQLite, the same as `codejq/quantum-pos-offline`, so its ZATCA
  code and A4 template drop in unchanged. One code base for **Android and Windows**
  (desktop matters for an office; the screenshots are a desktop system). SQLite via
  `sqflite` on Android and `sqflite_common_ffi` on Windows/Linux.
- **Offline:** everything lives in one local SQLite file. Only ZATCA reporting needs
  internet; invoices are signed on the device as they are issued and wait in a queue
  (same behaviour as the POS).
- **Languages:** English and Arabic, full RTL/LTR switch from Settings.
- **Fonts:** Mothanna (from the supplied woff2) for Arabic text in the app and in every
  PDF. Mothanna has Arabic letters only (no Latin, ASCII digits or `:` `/` `(`). A
  per-glyph fallback reverses Latin words and numbers in RTL PDFs, so
  `assets/fonts/Mothanna.ttf` is Mothanna merged with Cairo's non-Arabic glyphs
  (`tool/build_font.py`), with a wider space. English papers use Cairo, and each
  Arabic phrase on them (names, addresses) is set in Mothanna right to left (`tx()` in
  `a4.dart`).
- **Printing:** one A4 engine (`lib/print/a4.dart`) generalised from the POS
  `invoiceA4Pdf`: header with office name, address, CR/VAT and logo, title and document
  info, a shaded party box, Row-based tables (pw.Table ignores RTL), totals block, QR,
  footer with page x / y. Every printed paper and every report uses it.
- **ZATCA:** `lib/zatca/{api,crypto,der,onboard,xml}.dart` copied verbatim from the POS.
  `service.dart` adapted to sign this app's tax invoices (simplified, 388) and credit
  notes (381). Phase 1 QR when Phase 2 is not connected.

- **Web access (like the POS):** Settings > Web access starts a small server inside the
  app (`lib/web/`, port 8080 or the next free one). A computer on the same Wi-Fi opens
  the address in a browser and signs in with a 6-digit PIN shown in the app; a new PIN
  each start, 5 wrong tries lock it for a minute, an HttpOnly session cookie and an
  `X-QA` header on every request. The page (`lib/web/page.dart`, Arabic or English with
  the app's language) covers the main work: properties and units, owners, tenants,
  leases with a live schedule preview, rent status, receipts, payment vouchers, owner
  payments, maintenance, custody, tax invoices, every report, settings, backup, and the
  same A4 PDFs. The screen stays on while it runs.

## Data model (SQLite)

settings, owners, owner_banks, property_types, unit_types, properties, units, tenants,
leases, installments (lease schedule), receipts + receipt_lines (allocation to
installments), invoices + zatca_docs, vouchers (payment vouchers / expenses),
owner_payouts, maintenance, custodians + custody_moves.

## Stages

1. **Core** (now): settings, owners, properties, units, tenants, leases with payment
   schedule, rent status, receipts, payment vouchers, owner payouts, A4 printing (lease
   contract, receipt, payment voucher), Arabic/English.
2. **ZATCA:** tax invoices from receipts on taxable leases, signing, queue, onboarding
   screen, credit note on cancel.
3. **Reports + extras:** tenant/owner statements, income and expense totals,
   overdue rents, vacant/rented units, VAT report, net income per property, maintenance
   requests, cash custody (العهد), backup/restore.

## Notes

- VAT: residential rent is exempt; commercial rent and the office commission carry 15%.
  Each lease has a VAT mode (none, rent, commission, both). Tax invoices are issued in
  the office's name with its VAT number.
- Owner statement: office fee = the owner's commission % of rent collected in the period.
- Tests: `NO_NETWORK=1 flutter test` offline; the live ZATCA sandbox test runs in CI.
- Demo data: `AQAR_DB=/tmp/demo.db AQAR_LANG=ar flutter test tool/seed_demo.dart`, then
  run the desktop app with the same `AQAR_DB`.

## Open items / later

- Standard (B2B, clearance) invoices for tenants with a VAT number: the POS code does
  simplified (B2C reporting) only.
- Hijri dates on contracts.
