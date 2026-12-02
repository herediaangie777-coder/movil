import 'package:flutter/material.dart';

class AppTokens {
  const AppTokens._();

  static const brandName = 'Fresas del Oriente – Comercializadora';
  static const locationName = 'Plaza Minorista José María Villa';
  static const locationDetails = 'Sector 11 · Módulos 315 y 366';

  static const brandPink = Color(0xFFD9777F);
  static const brandHover = Color(0xFFC05A62);
  static const brandDarkAction = Color(0xFFE57373);
  static const brandSoft = Color(0xFFFCEEF0);
  static const loginDarkStart = Color(0xFF261D25);
  static const loginDarkEnd = Color(0xFF182720);

  static const lightBackground = Color(0xFFFDFBF7);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSecondarySurface = Color(0xFFFBF8F4);
  static const lightBorder = Color(0xFFEAE4DC);
  static const lightDivider = Color(0xFFF2EDE7);
  static const lightTitle = Color(0xFF1A2535);
  static const lightBody = Color(0xFF2D3748);
  static const lightSecondaryText = Color(0xFF7A8699);
  static const lightMinorText = Color(0xFFA8B2C1);
  static const pastel = Color(0xFFE8A0BF);

  static const darkBackground = Color(0xFF12181F);
  static const darkSurface = Color(0xFF1E2630);
  static const darkSecondarySurface = Color(0xFF242E39);
  static const darkSelectedSurface = Color(0xFF3D242A);
  static const darkSelectedBorder = Color(0xFF63343C);
  static const darkBorder = Color(0xFF34404D);
  static const darkDivider = Color(0xFF2A3541);
  static const darkTitle = Color(0xFFF4F7FA);
  static const darkBody = Color(0xFFDCE3EB);
  static const darkSecondaryText = Color(0xFF9AA8B8);

  static const success = Color(0xFF81B69D);
  static const successStrong = Color(0xFF5F9E88);
  static const successLightBackground = Color(0xFFEBF5EF);
  static const successLightText = Color(0xFF2D7A55);
  static const successDarkBackground = Color(0xFF203A32);
  static const successDarkText = Color(0xFF9BD7BC);
  static const error = Color(0xFFEF4444);
  static const errorLightBackground = Color(0xFFFDE8E9);
  static const errorLightText = Color(0xFFA8393F);
  static const errorDarkBackground = Color(0xFF42272B);
  static const errorDarkText = Color(0xFFF2A6AA);
  static const warning = Color(0xFFD97706);
  static const warningLightBackground = Color(0xFFFEF3C7);
  static const warningLightText = Color(0xFF92400E);
  static const warningDarkBackground = Color(0xFF44371D);
  static const warningDarkText = Color(0xFFFCD34D);
  static const lotBackground = Color(0xFFEBF4F8);
  static const lotText = Color(0xFF1A5F80);
  static const detailBlue = Color(0xFF3B82F6);
  static const editAmber = Color(0xFFF59E0B);
  static const actionGreen = Color(0xFF059669);

  static const radiusStandard = 10.0;
  static const radiusLarge = 14.0;
  static const radiusLogin = 18.0;
  static const radiusBadge = 20.0;
  static const radiusAction = 7.0;
}

@immutable
class AppStatusPalette extends ThemeExtension<AppStatusPalette> {
  const AppStatusPalette({
    required this.successBackground,
    required this.successText,
    required this.errorBackground,
    required this.errorText,
    required this.warningBackground,
    required this.warningText,
    required this.lotBackground,
    required this.lotText,
  });

  final Color successBackground;
  final Color successText;
  final Color errorBackground;
  final Color errorText;
  final Color warningBackground;
  final Color warningText;
  final Color lotBackground;
  final Color lotText;

  static const light = AppStatusPalette(
    successBackground: AppTokens.successLightBackground,
    successText: AppTokens.successLightText,
    errorBackground: AppTokens.errorLightBackground,
    errorText: AppTokens.errorLightText,
    warningBackground: AppTokens.warningLightBackground,
    warningText: AppTokens.warningLightText,
    lotBackground: AppTokens.lotBackground,
    lotText: AppTokens.lotText,
  );

  static const dark = AppStatusPalette(
    successBackground: AppTokens.successDarkBackground,
    successText: AppTokens.successDarkText,
    errorBackground: AppTokens.errorDarkBackground,
    errorText: AppTokens.errorDarkText,
    warningBackground: AppTokens.warningDarkBackground,
    warningText: AppTokens.warningDarkText,
    lotBackground: AppTokens.lotBackground,
    lotText: AppTokens.lotText,
  );

  @override
  AppStatusPalette copyWith({
    Color? successBackground,
    Color? successText,
    Color? errorBackground,
    Color? errorText,
    Color? warningBackground,
    Color? warningText,
    Color? lotBackground,
    Color? lotText,
  }) {
    return AppStatusPalette(
      successBackground: successBackground ?? this.successBackground,
      successText: successText ?? this.successText,
      errorBackground: errorBackground ?? this.errorBackground,
      errorText: errorText ?? this.errorText,
      warningBackground: warningBackground ?? this.warningBackground,
      warningText: warningText ?? this.warningText,
      lotBackground: lotBackground ?? this.lotBackground,
      lotText: lotText ?? this.lotText,
    );
  }

  @override
  AppStatusPalette lerp(
    covariant ThemeExtension<AppStatusPalette>? other,
    double t,
  ) {
    if (other is! AppStatusPalette) return this;
    return AppStatusPalette(
      successBackground:
          Color.lerp(successBackground, other.successBackground, t)!,
      successText: Color.lerp(successText, other.successText, t)!,
      errorBackground: Color.lerp(errorBackground, other.errorBackground, t)!,
      errorText: Color.lerp(errorText, other.errorText, t)!,
      warningBackground:
          Color.lerp(warningBackground, other.warningBackground, t)!,
      warningText: Color.lerp(warningText, other.warningText, t)!,
      lotBackground: Color.lerp(lotBackground, other.lotBackground, t)!,
      lotText: Color.lerp(lotText, other.lotText, t)!,
    );
  }
}

class AppTheme {
  static const Color lightAction = AppTokens.brandPink;
  static const Color darkAction = AppTokens.brandDarkAction;

  static ThemeData get light => _buildTheme(
        brightness: Brightness.light,
        action: lightAction,
        background: AppTokens.lightBackground,
        surface: AppTokens.lightSurface,
        secondarySurface: AppTokens.lightSecondarySurface,
        selectedSurface: AppTokens.brandSoft,
        border: AppTokens.lightBorder,
        divider: AppTokens.lightDivider,
        title: AppTokens.lightTitle,
        body: AppTokens.lightBody,
        secondaryText: AppTokens.lightSecondaryText,
        status: AppStatusPalette.light,
      );

  static ThemeData get dark => _buildTheme(
        brightness: Brightness.dark,
        action: darkAction,
        background: AppTokens.darkBackground,
        surface: AppTokens.darkSurface,
        secondarySurface: AppTokens.darkSecondarySurface,
        selectedSurface: AppTokens.darkSelectedSurface,
        border: AppTokens.darkBorder,
        divider: AppTokens.darkDivider,
        title: AppTokens.darkTitle,
        body: AppTokens.darkBody,
        secondaryText: AppTokens.darkSecondaryText,
        status: AppStatusPalette.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color action,
    required Color background,
    required Color surface,
    required Color secondarySurface,
    required Color selectedSurface,
    required Color border,
    required Color divider,
    required Color title,
    required Color body,
    required Color secondaryText,
    required AppStatusPalette status,
  }) {
    final isLight = brightness == Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: action,
      brightness: brightness,
      surface: surface,
    ).copyWith(
      primary: action,
      onPrimary: Colors.white,
      secondary: isLight ? const Color(0xFFC05A62) : const Color(0xFFF08A8A),
      surface: surface,
      surfaceContainerLowest: surface,
      surfaceContainerLow: secondarySurface,
      surfaceContainer: secondarySurface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      onSurface: body,
      onSurfaceVariant: secondaryText,
      outline: border,
      outlineVariant: divider,
      secondaryContainer: selectedSurface,
      onSecondaryContainer: title,
      error: isLight ? const Color(0xFFA8393F) : const Color(0xFFF2A6AA),
      onError: isLight ? Colors.white : const Color(0xFF42272B),
    );

    final borderSide = BorderSide(color: border, width: 1);
    final textTheme = TextTheme(
      headlineSmall: TextStyle(
        fontFamily: 'Outfit',
        color: title,
        fontWeight: FontWeight.w800,
        fontVariations: const [FontVariation('wght', 800)],
      ),
      titleLarge: TextStyle(
        fontFamily: 'Outfit',
        color: title,
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation('wght', 700)],
      ),
      titleMedium: TextStyle(
        fontFamily: 'Outfit',
        color: title,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Inter',
        color: body,
        fontWeight: FontWeight.w500,
        fontVariations: const [FontVariation('wght', 500)],
      ),
      bodySmall: TextStyle(
        fontFamily: 'Inter',
        color: secondaryText,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
      ),
      labelLarge: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w700,
        fontVariations: [FontVariation('wght', 700)],
      ),
      labelMedium: TextStyle(
        fontFamily: 'Inter',
        color: secondaryText,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
      ),
      labelSmall: TextStyle(
        fontFamily: 'Inter',
        color: isLight ? AppTokens.lightMinorText : secondaryText,
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      extensions: <ThemeExtension<dynamic>>[status],
      fontFamily: 'Inter',
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: title,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(
          color: secondaryText,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          color: secondaryText,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusStandard),
          borderSide: borderSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusStandard),
          borderSide: borderSide,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusStandard),
          borderSide: BorderSide(
            color: action,
            width: 1,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
          side: borderSide,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: selectedSurface,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color:
                states.contains(WidgetState.selected) ? title : secondaryText,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 50),
          backgroundColor: action,
          foregroundColor: Colors.white,
          disabledBackgroundColor: divider,
          disabledForegroundColor: secondaryText,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusAction)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: action,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusAction)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: action,
          side: BorderSide(color: border),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusAction)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: action,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusAction),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: divider, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        titleTextStyle: TextStyle(
          color: title,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(color: body, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
          side: borderSide,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isLight ? const Color(0xFF2D3748) : const Color(0xFF34404D),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: secondarySurface,
        selectedColor: selectedSurface,
        side: BorderSide(color: border),
        labelStyle: TextStyle(
          color: body,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

extension AppThemeContext on BuildContext {
  AppStatusPalette get appStatus =>
      Theme.of(this).extension<AppStatusPalette>()!;
}
