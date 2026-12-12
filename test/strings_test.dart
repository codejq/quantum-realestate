import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_aqar/strings.dart';

/// Every literal key passed to tr() or trf(), and every field label, has
/// both an English and an Arabic text.
void main() {
  test('every text key exists in English and Arabic', () {
    final keys = <String>{};
    final patterns = [
      RegExp(r"\btrf?\('([a-z0-9_]+)'"),
      RegExp(r"Fld\('[a-z_]+', '([a-z0-9_]+)'"),
      RegExp(r"(?:title|one): '([a-z_]+)'"),
      RegExp(r"\('[a-z_]+', '([a-z][a-z0-9_]*)'\)"), // (setting key, label) pairs
      RegExp(r"_num0\([_a-zA-Z]+, '([a-z0-9_]+)'"),
      RegExp(r"\bt\('([a-z0-9_]+)'\)"), // the web page
    ];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final p in patterns) {
        keys.addAll(p.allMatches(src).map((m) => m.group(1)!));
      }
    }
    final missing = keys.where((k) => !S.has(k)).toList()..sort();
    expect(missing, isEmpty);
    final noArabic = keys.where((k) => S.has(k) && S.t('ar', k) == S.t('en', k) && S.t('en', k).contains(RegExp('[a-z]'))).toList();
    expect(noArabic, isEmpty);
  });
}
