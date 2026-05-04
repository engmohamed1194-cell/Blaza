import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'screens/app_shell.dart';
import 'services/offline_queue_service.dart';
import 'widgets/locale_scope.dart';

/// Binds the Dart Firebase SDK to the **native** default app (`google-services`
/// on Android). Passing [DefaultFirebaseOptions] when they **differ** from
/// native (e.g. placeholders in Dart vs real `google-services.json`) makes
/// `firebase_core` throw `duplicate-app` — not only when the app already exists.
Future<void> _ensureFirebaseInitialized() async {
  try {
    await Firebase.initializeApp();
  } on FirebaseException catch (e) {
    if (e.code == 'duplicate-app') return;
    rethrow;
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await _ensureFirebaseInitialized();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (kReleaseMode) {
      debugPrint('FlutterError: ${details.exceptionAsString()}');
    }
  };

  // Uncaught async errors otherwise kill the isolate → instant “flash” close.
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught async error: $error');
    debugPrintStack(stackTrace: stack);
    return true;
  };

  Object? bootstrapError;
  StackTrace? bootstrapStack;

  try {
    await _ensureFirebaseInitialized();
    if (kReleaseMode) {
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    }
  } catch (e, st) {
    bootstrapError = e;
    bootstrapStack = st;
    debugPrint('Bootstrap failed: $e');
    debugPrintStack(stackTrace: st);
  }

  if (bootstrapError != null) {
    runApp(_BootstrapFailureApp(error: bootstrapError, stackTrace: bootstrapStack));
    return;
  }

  // Hive + secure storage after the first frame avoids startup races on some
  // devices/emulators (engine/splash vs blocking I/O before runApp).
  runApp(const _AppBootstrapShell());
}

/// Shown when startup (Firebase, Hive, secure storage) fails so the APK never
/// stays on an empty native splash with no feedback.
class _BootstrapFailureApp extends StatelessWidget {
  const _BootstrapFailureApp({required this.error, this.stackTrace});

  final Object error;
  final StackTrace? stackTrace;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Unable to start the app',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    error.toString(),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (stackTrace != null && kDebugMode) ...[
                    const SizedBox(height: 16),
                    Text(
                      stackTrace.toString(),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens local storage after [runApp] so the first frame can present quickly.
class _AppBootstrapShell extends StatefulWidget {
  const _AppBootstrapShell();

  @override
  State<_AppBootstrapShell> createState() => _AppBootstrapShellState();
}

class _AppBootstrapShellState extends State<_AppBootstrapShell> {
  Object? _error;
  StackTrace? _stack;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _initLocal();
  }

  Future<void> _initLocal() async {
    try {
      await Hive.initFlutter();
      await OfflineQueueService.initEncryption();
      await OfflineQueueService.openBox();
      await Hive.openBox('app_prefs');
      if (mounted) setState(() => _ready = true);
    } catch (e, st) {
      debugPrint('Local storage bootstrap failed: $e');
      debugPrintStack(stackTrace: st);
      if (mounted) {
        setState(() {
          _error = e;
          _stack = st;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _BootstrapFailureApp(error: _error!, stackTrace: _stack);
    }
    if (!_ready) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    return const BlazaEmployeeApp();
  }
}

class BlazaEmployeeApp extends StatefulWidget {
  const BlazaEmployeeApp({super.key});

  @override
  State<BlazaEmployeeApp> createState() => _BlazaEmployeeAppState();
}

class _BlazaEmployeeAppState extends State<BlazaEmployeeApp> {
  late Locale _locale;

  @override
  void initState() {
    super.initState();
    final saved = Hive.box('app_prefs').get('locale') as String?;
    if (saved == 'ar') {
      _locale = const Locale('ar');
    } else if (saved == 'en') {
      _locale = const Locale('en');
    } else {
      final lc = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      _locale = lc == 'ar' ? const Locale('ar') : const Locale('en');
    }
  }

  void _setLocale(Locale locale) {
    final code = locale.languageCode == 'ar' ? 'ar' : 'en';
    setState(() => _locale = Locale(code));
    Hive.box('app_prefs').put('locale', code);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (ctx) => Localizations.of<AppLocalizations>(ctx, AppLocalizations)?.appTitle ?? 'Blaza Staff',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8B4513)),
        useMaterial3: true,
      ),
      locale: _locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return LocaleScope(
          locale: _locale,
          setLocale: _setLocale,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const AppShell(),
    );
  }
}
