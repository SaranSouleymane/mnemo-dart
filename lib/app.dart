import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'services/fenetre.dart' if (dart.library.io) 'services/fenetre_io.dart';
import 'state/app_state.dart';
import 'ui/auth_screen.dart';
import 'ui/shell.dart';
import 'ui/widgets/barre_titre.dart';
import 'ui/widgets/common.dart';

class MnemoApp extends StatefulWidget {
  const MnemoApp({super.key});

  @override
  State<MnemoApp> createState() => _MnemoAppState();
}

class _MnemoAppState extends State<MnemoApp> with WidgetsBindingObserver {
  late Brightness _platformBrightness;
  final GlobalKey<NavigatorState> _navigatorCle = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _platformBrightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.watch<AppState>().settings.themeMode;
    final brightness = switch (mode) {
      'dark' => Brightness.dark,
      'light' => Brightness.light,
      _ => _platformBrightness,
    };
    return MaterialApp(
      title: 'Memora Prime',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorCle,
      theme: buildMnemoTheme(brightness),
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final contenu = child ?? const SizedBox.shrink();
        return fenetrePersonnalisee
            ? CadreFenetre(navigatorCle: _navigatorCle, child: contenu)
            : contenu;
      },
      home: const RootGate(),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.ready) return const _SplashScreen();
    if (app.fatalError != null) return _FatalScreen(message: app.fatalError!);
    if (app.locked) return const AuthScreen();
    return const AppShell();
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MnemoMark(size: 64),
            SizedBox(height: 22),
            Text(
              'Memora Prime',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.9),
            ),
            SizedBox(height: 18),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _FatalScreen extends StatelessWidget {
  const _FatalScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded, size: 42, color: MnemoColors.danger),
                const SizedBox(height: 16),
                Text('L\'application n\'a pas pu démarrer', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
