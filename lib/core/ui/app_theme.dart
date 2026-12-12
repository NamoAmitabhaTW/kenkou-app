import 'package:flutter/material.dart';

const kPageBackground = Color(0xFFFFFDF8);

const kSurface = Color(0xFFFFFFFF);

const kSurfaceMuted = Color(0xFFF7F3EC);

const kBorder = Color(0xFFECE5D8);

const kBorderStrong = Color(0xFF9C9486);

const kInk = Color(0xFF1E2320);

const kInkSoft = Color(0xFF4A524D);

const kInkMuted = Color(0xFF5E6560);

const kBrandGreen = Color(0xFF0B5D4A);

const kBrandGreenDeep = Color(0xFF07463A);

const kBrandGreenSoft = Color(0xFFE7F3EC);

const kBrandGreenLight = Color(0xFF2E8A6E);

const kApricot = Color(0xFFFFE9D6);

const kApricotSoft = Color(0xFFFFF5EC);

const kRust = Color(0xFF8A3B12);

const kPersimmon = Color(0xFFE9853F);

const kGold = Color(0xFFF6C453);

const kGoldDeep = Color(0xFFC8962A);

const kRose = Color(0xFFFCEAE5);

const kRoseInk = Color(0xFF8C3527);

const kAccentGreen = Color(0xFF17734F);

const kCameraAccent = Color(0xFF6FD8AE);

const kVoiceHighlight = Color(0xFFFFE45C);

const kSuccessGreen = Color(0xFF236E50);

const kWrongRed = Color(0xFFB3261E);

const kAlertRed = Color(0xFFC62828);

const kCautionAmber = Color(0xFFFFC857);

const kCautionInk = Color(0xFF8A5A00);

const kCautionSoft = Color(0xFFFFF1C9);

const kCameraCard = Color(0xE6FFFFFF);

const kSurfaceDark = Color(0xFF1C1C1E);
const kSurfaceDarkRaised = Color(0xFF2C2C2E);

BoxDecoration panelDecoration({double radius = 16, Color color = kSurface}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: kBorder, width: 1.5),
      boxShadow: kSoftShadow,
    );

const kSoftShadow = [
  BoxShadow(color: Color(0x0F503C19), blurRadius: 3, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x12503C19), blurRadius: 16, offset: Offset(0, 6)),
];

final ButtonStyle kBigButtonStyle = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(56),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);

const kSheetBottomGap = 36.0;

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kBrandGreen,
    brightness: Brightness.light,
  ).copyWith(
    primary: kBrandGreen,
    onPrimary: Colors.white,
    primaryContainer: kBrandGreenSoft,
    onPrimaryContainer: kInk,
    secondaryContainer: kBrandGreenSoft,
    onSecondaryContainer: kInk,
    surface: kSurface,
    onSurface: kInk,
    onSurfaceVariant: kInkSoft,
    surfaceContainerLowest: kSurface,
    surfaceContainerLow: const Color(0xFFFCFAF6),
    surfaceContainer: const Color(0xFFF7F3EC),
    surfaceContainerHigh: const Color(0xFFF3EEE5),
    surfaceContainerHighest: const Color(0xFFEDE7DC),
    outline: kInkMuted,
    outlineVariant: kBorder,
    error: kWrongRed,
    onError: Colors.white,
    surfaceTint: Colors.transparent,
  );

  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: kPageBackground,
    appBarTheme: const AppBarTheme(
      backgroundColor: kPageBackground,
      foregroundColor: kInk,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kBrandGreenSoft,
      height: 78,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 16,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? kInk : kInkSoft,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
            size: 28, color: selected ? kBrandGreen : kInkSoft);
      }),
    ),
    dividerTheme: const DividerThemeData(color: kBorder),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kInk,
        side: const BorderSide(color: kBorderStrong, width: 1.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: kBrandGreen),
    ),
  );
}
