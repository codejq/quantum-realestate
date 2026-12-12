import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'lease_logic.dart';

/// The app's header gradient (top-start to bottom-end): deep teal to green.
const blueGradient = LinearGradient(
  begin: AlignmentDirectional.topStart,
  end: AlignmentDirectional.bottomEnd,
  colors: [Color(0xFF1F4E5F), Color(0xFF14707A), Color(0xFF1B8A5A)],
);

/// An [AppBar] painted with [blueGradient].
class BlueBar extends AppBar {
  BlueBar({super.key, super.title, super.actions, super.bottom})
      : super(
          foregroundColor: Colors.white,
          backgroundColor: Colors.transparent,
          // SizedBox.expand: a DecoratedBox without a child would be zero-sized.
          flexibleSpace: const SizedBox.expand(
              child: DecoratedBox(decoration: BoxDecoration(gradient: blueGradient))),
        );
}

/// A rounded, softly tinted square with an icon: used for tiles and stats.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, this.color, {super.key, this.size = 48});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color, Color.lerp(color, Colors.white, 0.35)!],
          ),
          borderRadius: BorderRadius.circular(size * 0.3),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.55),
      );
}

double? parseNum(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var t = s.trim();
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i');
  }
  t = t.replaceAll('٫', '.').replaceAll(',', '.');
  return double.tryParse(t);
}

String numText(num v) => v == 0 ? '' : app.number(v);

class NumField extends StatelessWidget {
  const NumField({
    super.key,
    required this.controller,
    required this.label,
    this.required = false,
    this.onChanged,
    this.autofocus = false,
  });
  final TextEditingController controller;
  final String label;
  final bool required;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      decoration: InputDecoration(labelText: label),
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.,٫\-]'))],
      onChanged: onChanged,
      validator: (v) {
        if ((v ?? '').trim().isEmpty) return required ? tr('required') : null;
        return parseNum(v!) == null ? tr('invalid') : null;
      },
    );
  }
}

Future<bool> confirm(BuildContext context, String message) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('ok'))),
      ],
    ),
  );
  return r ?? false;
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

class Empty extends StatelessWidget {
  const Empty({super.key, this.icon = Icons.inbox_rounded, this.message});
  final IconData icon;

  /// Shown instead of "Nothing here".
  final String? message;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.outline;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 64, color: c),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(message ?? tr('nothing'), textAlign: TextAlign.center, style: TextStyle(color: c)),
        ),
      ]),
    );
  }
}

/// A date range: [from] inclusive, [to] exclusive.
class Period {
  final DateTime from, to;
  final String label;
  const Period(this.from, this.to, this.label);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static Period today() {
    final f = _day(DateTime.now());
    return Period(f, f.add(const Duration(days: 1)), 'today');
  }

  static Period week() {
    final t = _day(DateTime.now());
    // Week starts on Saturday in Arabic locales, Monday otherwise.
    final startDay = app.rtl ? DateTime.saturday : DateTime.monday;
    final back = (t.weekday - startDay + 7) % 7;
    return Period(t.subtract(Duration(days: back)), t.add(const Duration(days: 1)), 'this_week');
  }

  static Period month() {
    final n = DateTime.now();
    return Period(DateTime(n.year, n.month), DateTime(n.year, n.month + 1), 'this_month');
  }

  static Period year() {
    final n = DateTime.now();
    return Period(DateTime(n.year), DateTime(n.year + 1), 'this_year');
  }
}

/// Chips to choose a period, with a custom date-range picker.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.value, required this.onChanged});
  final Period value;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final presets = [Period.today(), Period.week(), Period.month(), Period.year()];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(children: [
        for (final p in presets)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text(tr(p.label)),
              selected: value.label == p.label,
              onSelected: (_) => onChanged(p),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ChoiceChip(
            label: Text(value.label == 'custom'
                ? '${app.date(value.from)} - ${app.date(value.to.subtract(const Duration(days: 1)))}'
                : tr('custom')),
            selected: value.label == 'custom',
            onSelected: (_) async {
              final r = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365)),
                initialDateRange: DateTimeRange(start: value.from, end: value.to.subtract(const Duration(days: 1))),
              );
              if (r != null) onChanged(Period(r.start, r.end.add(const Duration(days: 1)), 'custom'));
            },
          ),
        ),
      ]),
    );
  }
}

class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key, this.bold = false, this.color});
  final String k, v;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final st = TextStyle(fontWeight: bold ? FontWeight.bold : null, color: color, fontSize: bold ? 16 : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(k, style: st)), Text(v, style: st)]),
    );
  }
}

/// A bar chart of sales: one bar a day, or a month when [monthly].

/// Previews a PDF built by [make], with print and share buttons.
class PdfScreen extends StatelessWidget {
  const PdfScreen({super.key, required this.title, required this.make, this.fileName = 'document'});
  final String title;
  final String fileName;
  final Future<Uint8List> Function() make;

  static Future<void> open(BuildContext context, String title, Future<Uint8List> Function() make,
          {String fileName = 'document'}) =>
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => PdfScreen(title: title, make: make, fileName: fileName)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: BlueBar(title: Text(title)),
        body: PdfPreview(
          build: (_) => make(),
          pdfFileName: '$fileName.pdf',
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          initialPageFormat: PdfPageFormat.a4,
        ),
      );
}

/// A coloured count with a caption, as on the property page (units, rented, vacant).
class StatBox extends StatelessWidget {
  const StatBox(this.label, this.value, this.color, {super.key});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 110),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: Column(children: [
          Text(value, maxLines: 1, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          Text(label, maxLines: 1, style: TextStyle(fontSize: 12, color: color), textAlign: TextAlign.center),
        ]),
      );
}

/// A small rounded status label.
class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

/// A titled card, like the form sections of the reference system.
class Section extends StatelessWidget {
  const Section({super.key, required this.title, required this.children, this.icon, this.trailing});
  final String title;
  final IconData? icon;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            decoration: const BoxDecoration(gradient: blueGradient),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              if (icon != null) Icon(icon, color: Colors.white, size: 18),
              if (icon != null) const SizedBox(width: 8),
              Expanded(
                  child: Text(title,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15))),
              if (trailing != null) trailing!,
            ]),
          ),
          Padding(padding: const EdgeInsets.all(12), child: Column(children: children)),
        ]),
      );
}

/// Lays [children] out in as many columns as the width allows.
class FieldGrid extends StatelessWidget {
  const FieldGrid({super.key, required this.children, this.maxColumns = 3});
  final List<Widget> children;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = (c.maxWidth ~/ 260).clamp(1, maxColumns);
        final w = (c.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final ch in children) SizedBox(width: w, child: ch),
        ]);
      });
}

/// A date field that opens a date picker.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.required = false});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool required;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: value ?? DateTime.now(),
            firstDate: DateTime(1990),
            lastDate: DateTime(2100),
          );
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: required ? '$label *' : label,
            suffixIcon: const Icon(Icons.calendar_month_rounded, size: 18),
          ),
          child: Text(value == null ? '' : app.date(value!)),
        ),
      );
}

Color dueColor(DueState s) => switch (s) {
      DueState.overdue => Colors.red.shade700,
      DueState.soon => Colors.orange.shade800,
      DueState.later => Colors.blueGrey.shade700,
      DueState.paid => Colors.green.shade700,
    };
