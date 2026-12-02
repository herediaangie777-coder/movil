import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';

void main() {
  test('el tema claro respeta fondo, superficies, tipografía y acción', () {
    final theme = AppTheme.light;

    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFFDFBF7));
    expect(theme.cardTheme.color, Colors.white);
    expect(theme.colorScheme.primary, const Color(0xFFD9777F));
    expect(theme.colorScheme.onSurface, const Color(0xFF2D3748));
    expect(theme.textTheme.titleLarge?.color, const Color(0xFF1A2535));
    expect(theme.textTheme.titleLarge?.fontFamily, 'Outfit');
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
    expect(theme.textTheme.bodySmall?.color, const Color(0xFF7A8699));
    expect(theme.textTheme.bodySmall?.fontSize, 13);
    expect(theme.textTheme.bodySmall?.fontWeight, FontWeight.w600);
    expect(
      theme.extensions[AppStatusPalette],
      AppStatusPalette.light,
    );
  });

  test('los tokens de estado, lotes y radios coinciden con el sistema visual',
      () {
    expect(AppTokens.success, const Color(0xFF81B69D));
    expect(AppTokens.successStrong, const Color(0xFF5F9E88));
    expect(AppTokens.error, const Color(0xFFEF4444));
    expect(AppTokens.warning, const Color(0xFFD97706));
    expect(AppStatusPalette.light.lotBackground, const Color(0xFFEBF4F8));
    expect(AppStatusPalette.light.lotText, const Color(0xFF1A5F80));
    expect(AppTokens.radiusStandard, 10);
    expect(AppTokens.radiusLarge, 14);
    expect(AppTokens.radiusLogin, 18);
    expect(AppTokens.radiusBadge, 20);
    expect(AppTokens.radiusAction, 7);
    final enabledBorder = AppTheme.light.inputDecorationTheme.enabledBorder!;
    expect(enabledBorder, isA<OutlineInputBorder>());
    expect(
      (enabledBorder as OutlineInputBorder).borderRadius,
      const BorderRadius.all(Radius.circular(10)),
    );
  });

  test('el tema oscuro respeta fondo, superficies, textos y acción', () {
    final theme = AppTheme.dark;

    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF12181F));
    expect(theme.cardTheme.color, const Color(0xFF1E2630));
    expect(theme.colorScheme.outline, const Color(0xFF34404D));
    expect(theme.colorScheme.primary, const Color(0xFFE57373));
    expect(theme.colorScheme.onSurface, const Color(0xFFDCE3EB));
    expect(theme.textTheme.titleLarge?.color, const Color(0xFFF4F7FA));
    expect(theme.textTheme.bodySmall?.color, const Color(0xFF9AA8B8));
    expect(
      theme.extensions[AppStatusPalette],
      AppStatusPalette.dark,
    );
  });

  test('los botones principales conservan tamaño táctil y texto legible', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final style = theme.filledButtonTheme.style!;

      expect(style.minimumSize!.resolve({}), const Size(0, 48));
      expect(
        style.foregroundColor!.resolve({}),
        Colors.white,
      );
      expect(style.textStyle!.resolve({})?.fontSize, 14);
      expect(style.textStyle!.resolve({})?.fontWeight, FontWeight.w700);
      expect(
        (style.shape!.resolve({}) as RoundedRectangleBorder).borderRadius,
        const BorderRadius.all(Radius.circular(7)),
      );
    }
  });
}
