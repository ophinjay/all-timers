import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Layouts switch from phone to desktop at this width.
const wideLayoutWidth = 800.0;

/// From this width a page has room for its list beside its main part.
const sideBySideWidth = 1120.0;

/// The Blocks palette from the design canvas.
abstract final class BlocksColors {
  static const ink = Color(0xFF15140F);
  static const inkMuted = Color(0xFF3A3833);
  static const textMuted = Color(0xFF55534C);
  static const ground = Color(0xFFFBFBFA);
  static const surface = Color(0xFFFFFFFF);
  static const track = Color(0xFFECEBE6);
  static const alert = Color(0xFFFFE3D9);

  /// Each timer's colour, which identifies it whether running or paused, and
  /// a pale tint for decoration.
  static const timerColors = <TimerColor>[
    TimerColor(
      '#FF8A66',
      Color(0xFFFF8A66),
      Color(0xFFFFE3D9),
      Color(0xFF3B2BD9),
    ),
    TimerColor(
      '#8EC5FF',
      Color(0xFF8EC5FF),
      Color(0xFFDDEEFF),
      Color(0xFFD81B60),
    ),
    TimerColor(
      '#FFD84D',
      Color(0xFFFFD84D),
      Color(0xFFFFF3C4),
      Color(0xFF6A2BE0),
    ),
    TimerColor(
      '#7FE0AE',
      Color(0xFF7FE0AE),
      Color(0xFFD8F6E6),
      Color(0xFFC2185B),
    ),
  ];

  /// The palette entry for a stored colour, or the first if it's unknown.
  static TimerColor forHex(String hex) => timerColors.firstWhere(
    (color) => color.hex.toLowerCase() == hex.toLowerCase(),
    orElse: () => timerColors.first,
  );
}

class TimerColor {
  const TimerColor(this.hex, this.bright, this.pale, this.accent);

  final String hex;
  final Color bright;
  final Color pale;

  /// A strong colour that stands out against [bright], for badges with white
  /// text.
  final Color accent;
}

abstract final class BlocksType {
  /// Tests turn this off, because they can't download fonts.
  static bool useGoogleFonts = true;

  static TextStyle _font(String family, TextStyle style) =>
      useGoogleFonts ? GoogleFonts.getFont(family, textStyle: style) : style;

  /// Bricolage Grotesque, for headings and timer names.
  static TextStyle display(
    double size,
    double height, {
    FontWeight weight = FontWeight.w800,
    Color color = BlocksColors.ink,
  }) => _font(
    'Bricolage Grotesque',
    TextStyle(
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      letterSpacing: weight == FontWeight.w800 ? -0.02 * size : 0,
      color: color,
    ),
  );

  /// Manrope, for body text.
  static TextStyle body(
    double size,
    double height, {
    FontWeight weight = FontWeight.w500,
    Color color = BlocksColors.ink,
  }) => _font(
    'Manrope',
    TextStyle(
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      color: color,
    ),
  );

  /// Manrope with evenly spaced digits, so running clocks don't jitter.
  static TextStyle clock(
    double size,
    double height, {
    FontWeight weight = FontWeight.w800,
    Color color = BlocksColors.ink,
    double spacing = 0,
  }) => _font(
    'Manrope',
    TextStyle(
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      letterSpacing: spacing,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  /// Roboto, as Google's sign-in button guidelines ask for.
  static TextStyle googleButton() => _font(
    'Roboto',
    const TextStyle(
      fontSize: 16,
      height: 1.25,
      fontWeight: FontWeight.w500,
      color: Color(0xFF1F1F1F),
    ),
  );
}

ThemeData buildBlocksTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: BlocksColors.ground,
    colorScheme: ColorScheme.fromSeed(
      seedColor: BlocksColors.ink,
      primary: BlocksColors.ink,
      onPrimary: BlocksColors.surface,
      surface: BlocksColors.ground,
      onSurface: BlocksColors.ink,
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: BlocksColors.surface,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: BlocksColors.surface,
      dialBackgroundColor: BlocksColors.track,
      hourMinuteColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BlocksColors.ink
            : BlocksColors.track,
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BlocksColors.surface
            : BlocksColors.ink,
      ),
      dayPeriodColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BlocksColors.ink
            : BlocksColors.surface,
      ),
      dayPeriodTextColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BlocksColors.surface
            : BlocksColors.ink,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
