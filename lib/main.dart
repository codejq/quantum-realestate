import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'about.dart';
import 'app_state.dart';
import 'db.dart';
import 'screens/home.dart';
import 'strings.dart';
import 'windows_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Windows and Linux keep the database through sqflite's FFI build.
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Lets a desktop install use a chosen database file, e.g. on a shared drive.
    final path = Platform.environment['AQAR_DB'];
    if (path != null && path.isNotEmpty) {
      Db.overridePath = path;
    } else if (Platform.isWindows) {
      // %APPDATA%\QuantumRealEstate, which installs and updates never touch.
      Db.overridePath = WindowsData.prepare(WindowsData.dir(Platform.environment), WindowsData.oldDirs());
    }
  }
  await app.load();
  runApp(const AqarApp());
  // Windows looks for a newer release on GitHub; phones update from their stores.
  startupUpdateCheck();
}

const brand = Color(0xFF14707A);

class AqarApp extends StatelessWidget {
  const AqarApp({super.key, this.home});

  /// The first screen; tests open others directly.
  final Widget? home;

  ThemeData _theme(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b);
    final arabic = app.lang == 'ar';
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Arabic text uses Mothanna. It has no Latin letters, Western digits or
      // punctuation, so those fall back to Cairo glyph by glyph.
      fontFamily: arabic ? 'Mothanna' : 'Cairo',
      fontFamilyFallback: const ['Cairo'],
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
      appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, foregroundColor: Colors.white),
      cardTheme: CardThemeData(
        elevation: 0,
        color: b == Brightness.light ? Colors.white : scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      scaffoldBackgroundColor: b == Brightness.light ? const Color(0xFFF3F6FB) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => MaterialApp(
        title: tr('app'),
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        locale: app.locale,
        supportedLocales: [for (final l in S.langs) Locale(l)],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home ?? const HomeScreen(),
      ),
    );
  }
}
