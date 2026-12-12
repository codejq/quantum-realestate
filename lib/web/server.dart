import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_state.dart';
import '../db.dart';
import 'api.dart';
import 'page.dart';

/// Web access: a small HTTP server in the app so a computer on the same
/// network can run the office from a browser: the same records, leases,
/// receipts, reports and printouts as the app, on the same database.
///
/// Every request except the page and sign-in needs the session cookie,
/// which is given only for the PIN shown on the phone. Posts also need an
/// X-QA header, which other web sites cannot send without our consent.
class WebServer {
  WebServer._();
  static HttpServer? _server;
  static String pin = '';
  static final _tokens = <String>{};
  static int _fails = 0;
  static DateTime _lockedUntil = DateTime(2000);

  static final running = ValueNotifier<bool>(false);
  static int get port => _server?.port ?? 0;

  static const _cookie = 'qa_session';
  static const _maxUpload = 20 * 1024 * 1024;

  static String _random(int bytes) {
    final r = Random.secure();
    return [for (var i = 0; i < bytes; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  static Future<void> start() async {
    if (_server != null) return;
    pin = (Random.secure().nextInt(900000) + 100000).toString();
    _tokens.clear();
    _fails = 0;
    HttpServer s;
    try {
      s = await HttpServer.bind(InternetAddress.anyIPv4, 8080);
    } on SocketException {
      s = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _server = s;
    s.listen((r) => _handle(r).catchError((Object _) {}), onError: (Object _) {});
    running.value = true;
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  static Future<void> stop() async {
    final s = _server;
    _server = null;
    _tokens.clear();
    running.value = false;
    await s?.close(force: true);
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  /// The addresses to type on the computer, Wi-Fi first.
  static Future<List<String>> urls() async {
    if (_server == null) return [];
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
    list.sort((a, b) => _rank(a.name).compareTo(_rank(b.name)));
    return [
      for (final i in list)
        for (final a in i.addresses)
          if (!a.isLoopback && !a.address.startsWith('169.254.')) 'http://${a.address}:$port',
    ];
  }

  static int _rank(String name) => name.startsWith('wlan')
      ? 0
      : name.startsWith('ap') || name.startsWith('swlan')
          ? 1
          : name.startsWith('eth')
              ? 2
              : 3;

  // ---------------------------------------------------------------- requests

  static Future<void> _handle(HttpRequest q) async {
    final res = q.response;
    res.headers
      ..set('Cache-Control', 'no-store')
      ..set('X-Frame-Options', 'DENY')
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('Referrer-Policy', 'no-referrer');
    try {
      final path = q.uri.path;
      final post = q.method == 'POST';
      if (q.method == 'GET' && path == '/') return await _page(q);
      if (q.method == 'GET' && path == '/favicon.ico') return await _send(q, 404, const [], 'text/plain');
      if (post && q.headers.value('X-QA') != '1') return await _json(q, 403, {'error': 'forbidden'});
      if (post && path == '/api/login') return await _login(q);
      if (!_signedIn(q)) return await _json(q, 401, {'error': 'sign_in'});
      switch ((q.method, path)) {
        case ('POST', '/api/logout'):
          _tokens.remove(_token(q));
          return await _json(q, 200, {'ok': true});
        case ('GET', '/api/backup'):
          return await _backup(q);
      }
      return await _api(q);
    } catch (e) {
      try {
        await _json(q, 500, {'error': '$e'});
      } catch (_) {}
    }
  }

  static String? _token(HttpRequest q) {
    for (final c in q.cookies) {
      if (c.name == _cookie) return c.value;
    }
    return null;
  }

  static bool _signedIn(HttpRequest q) => _tokens.contains(_token(q));

  static String _stamp() => DateTime.now().toIso8601String().substring(0, 16).replaceAll(RegExp(r'[:T]'), '-');

  static Future<void> _send(HttpRequest q, int code, List<int> body, String type, {String? file}) async {
    final res = q.response
      ..statusCode = code
      ..headers.contentType = ContentType.parse(type)
      ..headers.contentLength = body.length;
    // PDFs open in the browser tab, ready to print or save; other files download.
    if (file != null) {
      res.headers.set('Content-Disposition', '${type == 'application/pdf' ? 'inline' : 'attachment'}; filename="$file"');
    }
    res.add(body);
    await res.close();
  }

  static Future<void> _json(HttpRequest q, int code, Object body) =>
      _send(q, code, utf8.encode(jsonEncode(body)), 'application/json; charset=utf-8');

  static Future<Uint8List> _body(HttpRequest q) async {
    final b = BytesBuilder(copy: false);
    await for (final chunk in q) {
      b.add(chunk);
      if (b.length > _maxUpload) throw const HttpException('too large');
    }
    return b.takeBytes();
  }

  static Future<void> _page(HttpRequest q) {
    // The strings and office settings go into the page so even sign-in is translated.
    // "<" is escaped so no office name can close the script element.
    final meta = jsonEncode(Api.meta()).replaceAll('<', '\\u003c');
    final html = webPage
        .replaceAll('__LANG__', app.lang)
        .replaceAll('__DIR__', app.rtl ? 'rtl' : 'ltr')
        .replaceAll('__TITLE__', const HtmlEscape().convert('${app.officeName} • ${tr('app')}'))
        .replaceAll('__META__', meta);
    return _send(q, 200, utf8.encode(html), 'text/html; charset=utf-8');
  }

  static Future<void> _login(HttpRequest q) async {
    if (DateTime.now().isBefore(_lockedUntil)) return _json(q, 429, {'error': 'web_locked'});
    Map<String, dynamic> body;
    try {
      body = jsonDecode(utf8.decode(await _body(q))) as Map<String, dynamic>;
    } catch (_) {
      body = const {};
    }
    if ('${body['pin'] ?? ''}'.trim() != pin) {
      if (++_fails >= 5) {
        _fails = 0;
        _lockedUntil = DateTime.now().add(const Duration(minutes: 1));
        return _json(q, 429, {'error': 'web_locked'});
      }
      return _json(q, 403, {'error': 'web_bad_pin'});
    }
    _fails = 0;
    final token = _random(32);
    _tokens.add(token);
    q.response.headers.add('Set-Cookie', '$_cookie=$token; Path=/; HttpOnly; SameSite=Strict');
    return _json(q, 200, {'ok': true});
  }

  /// Everything else: the app's actions as JSON (see [Api]).
  static Future<void> _api(HttpRequest q) async {
    Map<String, dynamic> body = const {};
    if (q.method == 'POST') {
      try {
        body = Api.decode(await _body(q));
      } catch (_) {
        return _json(q, 400, {'error': tr('invalid')});
      }
    }
    final Object? result;
    try {
      result = await Api.handle(q.method, q.uri.path, q.uri.queryParameters, body);
    } on ApiError catch (e) {
      return _json(q, e.code, {'error': e.message});
    }
    if (result == null) return _json(q, 404, {'error': 'not_found'});
    if (result is ApiFile) return _send(q, 200, result.bytes, result.type, file: result.name);
    return _json(q, 200, result);
  }

  static Future<void> _backup(HttpRequest q) async {
    final d = await Db.db;
    await d.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final bytes = await File(await Db.path()).readAsBytes();
    return _send(q, 200, bytes, 'application/octet-stream', file: 'quantum-aqar-${_stamp()}.db');
  }
}
