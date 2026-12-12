import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'lease_logic.dart';
import 'widgets.dart';

/// Field kinds of the generic forms.
enum F { text, multiline, number, integer, date, choice, ref, phone, email, check }

/// One field of a record: its column, label (a string key), kind and section.
class Fld {
  final String key;
  final String label;
  final F type;
  final bool required;
  final List<String> choices; // stored values; shown as tr(value)
  final String? refSql; // SELECT id, name ... for F.ref
  final String? choicesTable; // a lookup table of names that replaces [choices]
  final Object? initial;
  final String section;
  const Fld(
    this.key,
    this.label, {
    this.type = F.text,
    this.required = false,
    this.choices = const [],
    this.refSql,
    this.choicesTable,
    this.initial,
    this.section = 'details',
  });
}

/// How a kind of record is listed, edited and printed.
class Spec {
  final String table;
  final String title; // list title key
  final String one; // "new ..." key
  final IconData icon;
  final List<Fld> fields;
  final String listSql; // must return id and the columns used below
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final Widget? Function(Rec)? trailing;
  final Future<Uint8List> Function(Rec)? printDoc; // row from listSql
  final Future<void> Function(BuildContext, Rec)? onOpen; // instead of the edit form
  final bool canDelete;
  const Spec({
    required this.table,
    required this.title,
    required this.one,
    required this.icon,
    required this.fields,
    required this.listSql,
    required this.titleOf,
    required this.subtitleOf,
    this.trailing,
    this.printDoc,
    this.onOpen,
    this.canDelete = true,
  });

  /// The same spec, opening each record with [open] instead of the edit form.
  Spec withOpen(Future<void> Function(BuildContext, Rec) open) => Spec(
        table: table,
        title: title,
        one: one,
        icon: icon,
        fields: fields,
        listSql: listSql,
        titleOf: titleOf,
        subtitleOf: subtitleOf,
        trailing: trailing,
        printDoc: printDoc,
        onOpen: open,
        canDelete: canDelete,
      );
}

/// A searchable list of records with an add button.
class EntityList extends StatefulWidget {
  const EntityList(this.spec, {super.key, this.where, this.args = const [], this.initial = const {}, this.title, this.bar = true});
  final Spec spec;
  final String? where; // extra SQL condition on the list
  final List<Object?> args;
  final Rec initial; // preset values for new records
  final String? title;
  final bool bar; // false inside a tab

  @override
  State<EntityList> createState() => _EntityListState();
}

class _EntityListState extends State<EntityList> {
  List<Rec> _rows = [];
  String _q = '';
  bool _loading = true;

  Spec get s => widget.spec;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var sql = 'SELECT * FROM (${s.listSql})';
    if (widget.where != null) sql += ' WHERE ${widget.where}';
    sql += ' ORDER BY id DESC';
    final r = await Db.rows(sql, widget.args);
    if (!mounted) return;
    setState(() {
      _rows = r;
      _loading = false;
    });
  }

  Future<void> _open(Rec r) async {
    if (s.onOpen != null) {
      await s.onOpen!(context, r);
      _load();
      return;
    }
    await _edit(r);
  }

  Future<void> _edit(Rec? r) async {
    final full = r == null ? null : await Db.row(s.table, r['id'] as int);
    if (!mounted) return;
    final changed = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => EntityForm(s, row: full, initial: widget.initial)));
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = q.isEmpty
        ? _rows
        : _rows.where((r) => '${s.titleOf(r)} ${s.subtitleOf(r)}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: widget.bar ? BlueBar(title: Text(widget.title ?? tr(s.title))) : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(s.one)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search')),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : rows.isEmpty
                  ? Empty(icon: s.icon)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          return Card(
                            child: ListTile(
                              leading: IconBadge(s.icon, Theme.of(context).colorScheme.primary, size: 40),
                              title: Text(s.titleOf(r), style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(s.subtitleOf(r)),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                if (s.trailing != null) s.trailing!(r) ?? const SizedBox(),
                                if (s.printDoc != null)
                                  IconButton(
                                    tooltip: tr('print'),
                                    icon: const Icon(Icons.print_rounded),
                                    onPressed: () => PdfScreen.open(context, s.titleOf(r), () => s.printDoc!(r),
                                        fileName: '${s.table}-${r['id']}'),
                                  ),
                              ]),
                              onTap: () => _open(r),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}

/// Adds or edits one record, its fields grouped in titled sections.
class EntityForm extends StatefulWidget {
  const EntityForm(this.spec, {super.key, this.row, this.initial = const {}});
  final Spec spec;
  final Rec? row;
  final Rec initial;

  @override
  State<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends State<EntityForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, Object?> _v = {
    for (final f in widget.spec.fields) f.key: widget.row?[f.key] ?? widget.initial[f.key] ?? _default(f),
  };
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.spec.fields)
      if (const {F.text, F.multiline, F.number, F.integer, F.phone, F.email}.contains(f.type))
        f.key: TextEditingController(text: _text(f, _v[f.key])),
  };
  final Map<String, List<(int, String)>> _refs = {};
  final Map<String, List<String>> _choices = {};

  Object? _default(Fld f) {
    if (f.initial != null) return f.initial;
    if (f.type == F.date) return dbDate(DateTime.now());
    if (f.type == F.choice && f.choices.isNotEmpty) return f.choices.first;
    if (f.type == F.check) return 0;
    return null;
  }

  String _text(Fld f, Object? v) {
    if (v == null) return '';
    if (v is num) return v == 0 && f.type != F.integer ? '' : app.number(v);
    return '$v';
  }

  @override
  void initState() {
    super.initState();
    _loadRefs();
  }

  Future<void> _loadRefs() async {
    for (final f in widget.spec.fields.where((f) => f.type == F.ref)) {
      final r = await Db.rows(f.refSql!);
      _refs[f.key] = [for (final x in r) (x['id'] as int, '${x['name']}')];
    }
    for (final f in widget.spec.fields.where((f) => f.choicesTable != null)) {
      _choices[f.key] = await Db.names(f.choicesTable!);
    }
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    for (final f in widget.spec.fields) {
      if (f.required && (f.type == F.ref || f.type == F.date) && _v[f.key] == null) {
        toast(context, '${tr(f.label)}: ${tr('required')}');
        return;
      }
    }
    final row = <String, Object?>{if (widget.row != null) 'id': widget.row!['id']};
    for (final f in widget.spec.fields) {
      final c = _c[f.key];
      row[f.key] = switch (f.type) {
        F.number => parseNum(c!.text) ?? 0,
        F.integer => (parseNum(c!.text) ?? 0).round(),
        F.text || F.multiline || F.phone || F.email => c!.text.trim().isEmpty ? null : c.text.trim(),
        _ => _v[f.key],
      };
    }
    await Db.save(widget.spec.table, row);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('delete_confirm'))) return;
    final ok = await Db.delete(widget.spec.table, widget.row!['id'] as int);
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('in_use'));
      return;
    }
    Navigator.pop(context, true);
  }

  Widget _field(Fld f) {
    final label = f.required ? '${tr(f.label)} *' : tr(f.label);
    switch (f.type) {
      case F.number:
        return NumField(controller: _c[f.key]!, label: label, required: f.required);
      case F.integer:
        return NumField(controller: _c[f.key]!, label: label, required: f.required);
      case F.date:
        return DateField(
          label: tr(f.label),
          required: f.required,
          value: parseDbDate(_v[f.key]),
          onChanged: (d) => setState(() => _v[f.key] = d == null ? null : dbDate(d)),
        );
      case F.choice:
        final choices = [..._choices[f.key] ?? f.choices];
        if (_v[f.key] is String && !choices.contains(_v[f.key])) choices.add(_v[f.key] as String);
        return DropdownButtonFormField<String>(
          key: ValueKey('${f.key}${choices.length}'),
          initialValue: choices.contains(_v[f.key]) ? _v[f.key] as String : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [for (final c in choices) DropdownMenuItem(value: c, child: Text(tr(c)))],
          onChanged: (v) => setState(() => _v[f.key] = v),
        );
      case F.ref:
        final opts = _refs[f.key] ?? const [];
        return DropdownButtonFormField<int>(
          key: ValueKey('${f.key}${opts.length}'),
          initialValue: opts.any((o) => o.$1 == _v[f.key]) ? _v[f.key] as int : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            if (!f.required) DropdownMenuItem<int>(value: null, child: Text('-', style: TextStyle(color: Theme.of(context).hintColor))),
            for (final o in opts) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _v[f.key] = v),
        );
      case F.check:
        return CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr(f.label)),
          value: _v[f.key] == 1,
          onChanged: (v) => setState(() => _v[f.key] = v == true ? 1 : 0),
        );
      case F.multiline:
        return TextFormField(
          controller: _c[f.key],
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(labelText: label),
          validator: (v) => f.required && (v ?? '').trim().isEmpty ? tr('required') : null,
        );
      default:
        return TextFormField(
          controller: _c[f.key],
          keyboardType: switch (f.type) {
            F.phone => TextInputType.phone,
            F.email => TextInputType.emailAddress,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(labelText: label),
          validator: (v) => f.required && (v ?? '').trim().isEmpty ? tr('required') : null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = <String, List<Fld>>{};
    for (final f in widget.spec.fields) {
      sections.putIfAbsent(f.section, () => []).add(f);
    }
    return Scaffold(
      appBar: BlueBar(
        title: Text(widget.row == null ? tr(widget.spec.one) : widget.spec.titleOf(widget.row!)),
        actions: [
          if (widget.row != null && widget.spec.canDelete)
            IconButton(tooltip: tr('delete'), icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          for (final e in sections.entries)
            Section(title: tr(e.key), children: [
              FieldGrid(children: [
                for (final f in e.value.where((f) => f.type != F.multiline)) _field(f),
              ]),
              for (final f in e.value.where((f) => f.type == F.multiline))
                Padding(padding: const EdgeInsets.only(top: 12), child: _field(f)),
            ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(tr('save')),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
              label: Text(tr('cancel')),
            ),
          ]),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}
