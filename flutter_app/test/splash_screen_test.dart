import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/screens/splash_screen.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';

void main() {
  testWidgets('presenta la marca y la fresita animada al iniciar',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SplashScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Fresas del Oriente'), findsOneWidget);
    expect(find.text('🍓'), findsOneWidget);
    expect(find.text('Plaza Minorista · Sector 11'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
