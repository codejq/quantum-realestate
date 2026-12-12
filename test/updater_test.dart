import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantum_aqar/updater.dart';

Map<String, dynamic> _release(String tag, {List<String> files = const [Updater.zipName], bool draft = false}) => {
      'tag_name': tag,
      'draft': draft,
      'prerelease': false,
      'body': 'Notes',
      'assets': [
        for (final f in files) {'name': f, 'size': 1234, 'browser_download_url': 'https://github.com/x/releases/download/$tag/$f'}
      ],
    };

void main() {
  test('compares versions by number', () {
    expect(Updater.isNewer('v1.0.1', '1.0.0'), isTrue);
    expect(Updater.isNewer('v1.10.0', '1.9.9'), isTrue);
    expect(Updater.isNewer('2.0', '1.9.9+40'), isTrue);
    expect(Updater.isNewer('v1.0.0', '1.0.0'), isFalse);
    expect(Updater.isNewer('v1.0.0', '1.0.1'), isFalse);
    expect(Updater.isNewer('V1.2.0-beta', '1.1.0'), isTrue);
  });

  test('takes the Windows zip from a release', () {
    final r = Updater.parse(_release('v1.2.0', files: ['quantum-realestate.apk', Updater.zipName]))!;
    expect(r.version, '1.2.0');
    expect(r.zipUrl, endsWith('/v1.2.0/${Updater.zipName}'));
    expect(r.size, 1234);
    // Before its build has attached the zip, and drafts, are not offered.
    expect(Updater.parse(_release('v1.2.0', files: ['quantum-realestate.apk'])), isNull);
    expect(Updater.parse(_release('v1.2.0', draft: true)), isNull);
  });

  test('offers only a newer release', () async {
    http.Client client(int code, Object body) => MockClient((req) async {
          expect(req.url.toString(), contains('codejq/quantum-realestate/releases/latest'));
          return http.Response(jsonEncode(body), code);
        });
    expect((await Updater.check('1.0.0', client: client(200, _release('v1.1.0'))))?.version, '1.1.0');
    expect(await Updater.check('1.1.0', client: client(200, _release('v1.1.0'))), isNull);
    expect(await Updater.check('1.0.0', client: client(404, {'message': 'Not Found'})), isNull);
    expect(() => Updater.check('1.0.0', client: client(500, {})), throwsA(anything));
  });

  test('the update script waits, unpacks over the app folder and reopens it', () {
    final s = Updater.script();
    expect(s, contains('Wait-Process -Id \$AppPid'));
    expect(s, contains('Expand-Archive'));
    expect(s, contains('Copy-Item'));
    expect(s, contains('Start-Process -FilePath \$Exe -WorkingDirectory \$WorkDir'));
  });
}
