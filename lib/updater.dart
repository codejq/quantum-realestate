import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

/// Windows updates from the GitHub releases of the app. Android and iOS are
/// updated through their stores, so this only runs on Windows.
///
/// The release job attaches `quantum-realestate-windows.zip` to every release.
/// Installing downloads it, then a small PowerShell script waits for the app
/// to close, unzips it over the app's folder and opens the app again. The
/// database is not in the zip, so it is kept.
class Updater {
  Updater._();

  static const repo = 'codejq/quantum-realestate';
  static const releasesPage = 'https://github.com/$repo/releases/latest';
  static const _api = 'https://api.github.com/repos/$repo/releases/latest';
  static const zipName = 'quantum-realestate-windows.zip';

  static bool get supported => Platform.isWindows;

  /// True when [latest] (such as `v1.2.0`) is a later version than [current]
  /// (such as `1.1.3`). Build numbers after `+` and labels after `-` are ignored.
  static bool isNewer(String latest, String current) {
    List<int> parts(String v) {
      final core = v.trim().replaceFirst(RegExp('^[vV]'), '').split(RegExp('[+-]')).first;
      return [for (final s in core.split('.')) int.tryParse(s) ?? 0];
    }

    final a = parts(latest), b = parts(current);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// The Windows download in a GitHub `releases/latest` answer, or null when
  /// the release has no Windows zip yet (its build may still be running).
  static Release? parse(Map<String, dynamic> json) {
    final tag = json['tag_name'] as String?;
    if (tag == null || json['draft'] == true || json['prerelease'] == true) return null;
    for (final a in (json['assets'] as List? ?? const [])) {
      if (a is Map && a['name'] == zipName && a['browser_download_url'] is String) {
        return Release(
          version: tag.replaceFirst(RegExp('^[vV]'), ''),
          zipUrl: a['browser_download_url'] as String,
          notes: (json['body'] as String? ?? '').trim(),
          size: (a['size'] as num?)?.toInt() ?? 0,
        );
      }
    }
    return null;
  }

  /// The newest release when it is later than [current], otherwise null.
  /// Throws when GitHub can't be reached.
  static Future<Release?> check(String current, {http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final r = await c.get(Uri.parse(_api), headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'quantum-realestate'
      }).timeout(const Duration(seconds: 15));
      if (r.statusCode == 404) return null; // no release published yet
      if (r.statusCode != 200) throw HttpException('GitHub answered ${r.statusCode}');
      final rel = parse(jsonDecode(r.body) as Map<String, dynamic>);
      return rel != null && isNewer(rel.version, current) ? rel : null;
    } finally {
      if (client == null) c.close();
    }
  }

  /// Whether the app's folder can be written, so the zip can be unpacked over it.
  static bool canWrite(String dir) {
    try {
      final f = File(p.join(dir, '.update-test'));
      f.writeAsStringSync('x');
      f.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The PowerShell script that replaces the app's files and opens it again.
  static String script() => r'''
param([int]$AppPid, [string]$Zip, [string]$Dir, [string]$Exe, [string]$WorkDir)
$ErrorActionPreference = 'Stop'
try { Wait-Process -Id $AppPid -Timeout 60 -ErrorAction SilentlyContinue } catch {}
Start-Sleep -Seconds 1
$tmp = Join-Path $env:TEMP ('quantum-realestate-update-' + [guid]::NewGuid())
try {
  Expand-Archive -LiteralPath $Zip -DestinationPath $tmp -Force
  Copy-Item -Path (Join-Path $tmp '*') -Destination $Dir -Recurse -Force
} finally {
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $Zip -Force -ErrorAction SilentlyContinue
}
Start-Process -FilePath $Exe -WorkingDirectory $WorkDir
''';

  /// Downloads [r]'s zip, starts the script and returns; the caller then
  /// closes the app. [progress] gets a value from 0 to 1 when the size is known.
  static Future<void> install(Release r, {void Function(double)? progress}) async {
    final tmp = await Directory.systemTemp.createTemp('quantum-realestate-');
    final zip = File(p.join(tmp.path, zipName));
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', Uri.parse(r.zipUrl)));
      if (res.statusCode != 200) throw HttpException('Download failed (${res.statusCode})');
      final total = res.contentLength ?? r.size;
      var got = 0;
      final sink = zip.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress?.call(got / total);
      }
      await sink.close();
    } finally {
      client.close();
    }
    final ps1 = File(p.join(tmp.path, 'update.ps1'))..writeAsStringSync(script());
    final exe = Platform.resolvedExecutable;
    await Process.start(
      'powershell.exe',
      [
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ps1.path, //
        '-AppPid', '$pid', '-Zip', zip.path, '-Dir', p.dirname(exe), '-Exe', exe,
        // The database is found from the working folder, so reopen in the same one.
        '-WorkDir', Directory.current.path,
      ],
      mode: ProcessStartMode.detached,
    );
  }
}

class Release {
  const Release({required this.version, required this.zipUrl, this.notes = '', this.size = 0});
  final String version;
  final String zipUrl;
  final String notes;
  final int size;
}
