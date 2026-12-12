import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../app_state.dart';

/// The one A4 template every paper and report is printed with. It is the
/// Quantum POS A4 invoice made general: the office and its logo at the top,
/// the document's title and details opposite, a shaded box for the other
/// party, tables, a totals block, the QR code and a footer with page numbers.

/// Loads font files; tests swap in a loader that reads from disk.
Future<ByteData> Function(String asset) fontLoader = rootBundle.load;

pw.Font? _cairo, _mothanna;

Future<pw.Font> cairoFont() async => _cairo ??= pw.Font.ttf(await fontLoader('assets/fonts/Cairo.ttf'));
Future<pw.Font> mothannaFont() async => _mothanna ??= pw.Font.ttf(await fontLoader('assets/fonts/Mothanna.ttf'));

/// Arabic text in Mothanna; Mothanna has no Latin letters, ASCII digits or
/// most punctuation, so those fall back to Cairo glyph by glyph.
/// Loads both fonts. Call it before building a paper's widgets, because tx()
/// reads Mothanna synchronously.
Future<void> pdfFonts() async {
  await cairoFont();
  await mothannaFont();
}

Future<pw.ThemeData> pdfTheme() async {
  final cairo = await cairoFont();
  final m = await mothannaFont(); // also used for Arabic phrases on English papers, see tx()
  if (!app.rtl) return pw.ThemeData.withFont(base: cairo, bold: cairo);
  return pw.ThemeData.withFont(base: m, bold: m, fontFallback: [cairo]);
}

const accent = PdfColor.fromInt(0xFF1E3A5F);
const lineColor = PdfColor.fromInt(0xFFD5DCE4);
const shade = PdfColor.fromInt(0xFFF3F6F9);
const small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
const normal = pw.TextStyle(fontSize: 10);
const bold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);
// Wider word gaps: Arabic words such as "سعر الوحدة" otherwise run together.
const head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

pw.MemoryImage? _logo() {
  if (app.logo.isEmpty) return null;
  try {
    return pw.MemoryImage(base64.decode(app.logo));
  } catch (_) {
    return null;
  }
}

/// A deduction: "- SAR 1.00" left to right; "-1.00 ر.س" in Arabic, where a
/// separate minus sign ends up on the wrong side of the amount.
String minus(double v) => v.abs() < 0.005 ? app.money(0) : app.rtl ? app.money(-v) : '- ${app.money(v)}';

/// A table of rows built from pw.Rec, since pw.Table does not follow right-to-left.
class A4Table {
  final String? caption;
  final List<String> headers;
  final List<int> flex;
  final Set<int> numeric; // columns aligned to the end
  final List<List<String>> rows;
  final List<String>? total; // a bold last row
  const A4Table({
    this.caption,
    required this.headers,
    required this.flex,
    this.numeric = const {},
    required this.rows,
    this.total,
  });
}

class A4Doc {
  final String title;
  final List<(String, String)> info; // shown under the title: number, date...
  final String? partyLabel;
  final String? partyName;
  final List<String> partyLines;
  final List<pw.Widget> body; // free content before the tables
  final List<A4Table> tables;
  final List<(String, String)> totals; // the last one is drawn strong
  final List<pw.Widget> after; // free content after the totals
  final String? qr;
  final String? note;
  final bool voided;
  const A4Doc({
    required this.title,
    this.info = const [],
    this.partyLabel,
    this.partyName,
    this.partyLines = const [],
    this.body = const [],
    this.tables = const [],
    this.totals = const [],
    this.after = const [],
    this.qr,
    this.note,
    this.voided = false,
  });
}

// One Arabic phrase: Arabic words with the spaces, digits and marks between
// them, and a number right after the last word ("محل 2", "شقة 101").
final _arabicRun = () {
  // Arabic, Arabic Supplement and the two Arabic presentation-form blocks.
  String r(int a, int b) => '${String.fromCharCode(a)}-${String.fromCharCode(b)}';
  final ar = '[${r(0x0600, 0x06FF)}${r(0x0750, 0x077F)}${r(0xFB50, 0xFDFF)}${r(0xFE70, 0xFEFF)}]';
  return RegExp('$ar+(?:[\\s\\d.,/()\\-]*$ar+)*(?:\\s+\\d+(?=[\\s,]|\$))?');
}();

/// A text that keeps Arabic readable on English papers. The pdf package only
/// joins Arabic letters and orders them right to left inside right-to-left
/// text, so on an English paper each Arabic run is drawn as its own
/// right-to-left piece next to the English around it (names, addresses,
/// "Name: مكتب كوانتم"). Arabic papers are already right to left.
pw.Widget tx(String s, {pw.TextStyle? style, pw.TextAlign? textAlign, pw.TextDirection? textDirection}) {
  if (textDirection != null || app.rtl || !_arabicRun.hasMatch(s)) {
    return pw.Text(s, style: style, textAlign: textAlign, textDirection: textDirection);
  }
  // Arabic is always set in Mothanna, as on Arabic papers.
  final ar = (style ?? const pw.TextStyle()).copyWith(font: _mothanna, fontNormal: _mothanna, fontBold: _mothanna, fontWeight: pw.FontWeight.normal, fontFallback: [if (_cairo != null) _cairo!]);
  final right = textAlign == pw.TextAlign.end || textAlign == pw.TextAlign.right;
  final runs = <(String, bool)>[];
  var at = 0;
  for (final m in _arabicRun.allMatches(s)) {
    if (m.start > at) runs.add((s.substring(at, m.start), false));
    runs.add((m.group(0)!, true));
    at = m.end;
  }
  if (at < s.length) runs.add((s.substring(at), false));
  final parts = [for (final r in runs) if (r.$1.trim().isNotEmpty) r];
  if (parts.length == 1) {
    // Aligned from outside: textAlign inside right-to-left text can make the
    // last word overlap the one before it.
    return pw.Align(
      alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
      child: pw.Text(parts.first.$1.trim(), style: parts.first.$2 ? ar : style, textDirection: pw.TextDirection.rtl),
    );
  }
  return pw.Wrap(
    spacing: 3,
    alignment: right ? pw.WrapAlignment.end : pw.WrapAlignment.start,
    children: [
      for (final r in parts)
        pw.Text(r.$1.trim(), style: r.$2 ? ar : style, textDirection: r.$2 ? pw.TextDirection.rtl : pw.TextDirection.ltr),
    ],
  );
}

pw.Widget _cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
      flex: flex,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: tx(text, style: style ?? normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
      ),
    );

pw.Widget tableRow(A4Table t, List<String> c, {pw.TextStyle? style, PdfColor? color}) => pw.Container(
      decoration: pw.BoxDecoration(
        color: color,
        border: const pw.Border(bottom: pw.BorderSide(color: lineColor, width: 0.5)),
      ),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (var k = 0; k < c.length; k++) _cell(c[k], flex: t.flex[k], style: style, num: t.numeric.contains(k)),
      ]),
    );

List<pw.Widget> tableWidgets(A4Table t) => [
      if (t.caption != null)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6, bottom: 4),
          child: tx(t.caption!, style: bold.copyWith(fontSize: 11, color: accent)),
        ),
      tableRow(t, t.headers, style: head, color: accent),
      for (var i = 0; i < t.rows.length; i++) tableRow(t, t.rows[i], color: i.isOdd ? shade : null),
      if (t.total != null) tableRow(t, t.total!, style: bold, color: const PdfColor.fromInt(0xFFE3EAF2)),
      pw.SizedBox(height: 12),
    ];

pw.Widget totalLine(String k, String v, {bool strong = false}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
      color: strong ? accent : null,
      child: pw.Row(children: [
        pw.Expanded(child: tx(k, style: strong ? head.copyWith(fontSize: 11, wordSpacing: 1) : normal)),
        tx(v, style: strong ? head.copyWith(fontSize: 11, wordSpacing: 1) : normal),
      ]),
    );

pw.Widget infoLine(String k, String v) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
        tx('$k: ', style: small),
        tx(v, style: bold),
      ]),
    );

/// A grid of label/value pairs, two pairs to a line (as on a lease contract).
pw.Widget factsGrid(List<(String, String)> facts) {
  pw.Widget pair((String, String)? f) => pw.Expanded(
        child: f == null
            ? pw.SizedBox()
            : pw.Row(children: [
                pw.Container(
                  width: 95,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                  color: shade,
                  child: tx(f.$1, style: small),
                ),
                pw.Expanded(
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                    child: tx(f.$2, style: bold),
                  ),
                ),
              ]),
      );
  return pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border.all(color: lineColor, width: 0.5)),
    child: pw.Column(children: [
      for (var i = 0; i < facts.length; i += 2)
        pw.Container(
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: lineColor, width: 0.5))),
          child: pw.Row(children: [pair(facts[i]), pair(i + 1 < facts.length ? facts[i + 1] : null)]),
        ),
    ]),
  );
}

/// Signature boxes side by side: each a title, a name and a line to sign on.
pw.Widget signatures(List<(String, String)> who) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 18),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (final w in who)
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                tx(w.$1, style: bold.copyWith(color: accent)),
                pw.SizedBox(height: 4),
                tx('${tr('name')}: ${w.$2}', style: normal),
                pw.SizedBox(height: 18),
                tx(tr('signature'), style: small),
                pw.Container(height: 0.6, color: PdfColors.grey600, margin: const pw.EdgeInsets.only(top: 14)),
              ]),
            ),
          ),
      ]),
    );

/// Builds the PDF for [d].
Future<Uint8List> a4Pdf(A4Doc d) async {
  final title = await pdfTheme();
  final cairo = await cairoFont();
  final logo = _logo();
  final office = app.officeName.isEmpty ? tr('app') : app.officeName;
  final doc = pw.Document(theme: title, title: d.title);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
    textDirection: app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: lineColor, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: tx(app.footer, style: small)),
        // Word and numbers apart: mixed in one Arabic text, the spaces collapse.
        tx(tr('page'), style: small),
        pw.SizedBox(width: 4),
        tx('${ctx.pageNumber} / ${ctx.pagesCount}', style: small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            tx(office, style: const pw.TextStyle(fontSize: 20, color: accent)),
            if (app.officeSlogan.isNotEmpty) tx(app.officeSlogan, style: small),
            if (app.officeAddress.isNotEmpty) tx(app.officeAddress, style: small),
            if (app.officePhone.isNotEmpty) tx(app.officePhone, style: small),
            if (app.officeCr.isNotEmpty) tx('${tr('cr_number')}: ${app.officeCr}', style: small),
            if (app.taxNumber.isNotEmpty) tx('${tr('tax_number')}: ${app.taxNumber}', style: small),
          ]),
        ),
        if (logo != null)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12),
            child: pw.Image(logo, height: 80, width: 140, fit: pw.BoxFit.contain),
          )
        else
          pw.SizedBox(width: 20),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            tx(d.title, style: const pw.TextStyle(fontSize: 20, color: accent)),
            pw.SizedBox(height: 6),
            for (final i in d.info) infoLine(i.$1, i.$2),
            if (d.voided)
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 6),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.red, width: 1.5)),
                child: tx(tr('voided'), style: const pw.TextStyle(fontSize: 14, color: PdfColors.red)),
              ),
          ]),
        ),
      ]),
      pw.SizedBox(height: 14),
      pw.Container(height: 2, color: accent),
      pw.SizedBox(height: 12),
      if (d.partyName != null) ...[
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: shade, borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (d.partyLabel != null) tx(d.partyLabel!, style: small),
            tx(d.partyName!, style: bold.copyWith(fontSize: 12)),
            for (final l in d.partyLines) tx(l, style: normal),
          ]),
        ),
        pw.SizedBox(height: 14),
      ],
      ...d.body,
      for (final t in d.tables) ...tableWidgets(t),
      if (d.totals.isNotEmpty || d.qr != null || (d.note ?? '').isNotEmpty)
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              if ((d.note ?? '').isNotEmpty) ...[
                tx(tr('note'), style: small),
                tx(d.note!, style: normal),
                pw.SizedBox(height: 10),
              ],
              if (d.qr != null) pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(), data: d.qr!, width: 120, height: 120, textStyle: pw.TextStyle(font: cairo)),
            ]),
          ),
          pw.SizedBox(width: 20),
          if (d.totals.isNotEmpty)
            pw.SizedBox(
              width: 230,
              child: pw.Column(children: [
                for (var i = 0; i < d.totals.length; i++) ...[
                  if (i == d.totals.length - 1) pw.SizedBox(height: 4),
                  totalLine(d.totals[i].$1, d.totals[i].$2, strong: i == d.totals.length - 1),
                ],
              ]),
            ),
        ]),
      ...d.after,
    ],
  ));
  return doc.save();
}
