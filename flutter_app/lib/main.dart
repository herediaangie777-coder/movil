import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'state/pos_controller.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const FresasApp());
}

class FresasApp extends StatefulWidget {
  const FresasApp({super.key});

  @override
  State<FresasApp> createState() => _FresasAppState();
}

class _FresasAppState extends State<FresasApp> {
  late final PosController _controller;
  ThemeMode _themeMode = ThemeMode.light;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _controller = PosController();
    _restoreSession();
    _finishSplash();
  }

  Future<void> _restoreSession() => _controller.restoreSession();

  Future<void> _finishSplash() async {
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (mounted) setState(() => _showSplash = false);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppTokens.brandName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 750),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: _showSplash
            ? const SplashScreen(key: ValueKey('splash'))
            : LoginScreen(
                key: const ValueKey('login'),
                controller: _controller,
                onDarkModeChanged: (enabled) => setState(
                  () => _themeMode = enabled ? ThemeMode.dark : ThemeMode.light,
                ),
                darkModeEnabled: _themeMode == ThemeMode.dark,
              ),
      ),
    );
  }
}
