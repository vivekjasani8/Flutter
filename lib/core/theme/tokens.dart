import 'package:flutter/material.dart';

/// The game's colours, in a light and a dark set (docs/PLAN.md → Screens
/// and UI design). Widgets read the current set with `context.colors`; the
/// board gets it from the play screen. Bead colours are the same in both.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.ink,
    required this.inkSoft,
    required this.accent,
    required this.accentSoft,
    required this.ribbon,
    required this.primary,
    required this.primaryEdge,
    required this.coinPill,
    required this.coinPillBorder,
    required this.badge,
    required this.slotLine,
    required this.cellLine,
    required this.cellTintBase,
    required this.cellTintAmount,
    required this.locked,
    required this.danger,
    required this.dangerText,
    required this.shadow,
    required this.sky,
    required this.hills,
    required this.cloud,
  });

  final Brightness brightness;

  /// Behind everything.
  final Color background;

  /// Cards, popups, the board panel, the storage tray, the tab bar.
  final Color surface;

  /// Insets on a surface: progress tracks, the Expand area, chips.
  final Color surfaceAlt;

  /// Outlines of cards and panels.
  final Color border;

  /// Text, and the softer text for notes and labels.
  final Color ink, inkSoft;

  /// The brand purple: titles, icons, the selected tab, text buttons.
  final Color accent;

  /// A soft purple fill: round buttons, quieter buttons, selected chips.
  final Color accentSoft;

  /// Popup title bars, messages and toasts (white text on it).
  final Color ribbon;

  /// The green "go" button (Play, Next level, Use).
  final Color primary, primaryEdge;

  /// The coin balance pill.
  final Color coinPill, coinPillBorder;

  /// The dark count chip over a lifted group, and the hint ring.
  final Color badge;

  /// Storage slot outlines and the Expand area's dashes.
  final Color slotLine;

  /// Hairlines between the board's cells.
  final Color cellLine;

  /// A cell shows its target colour mixed [cellTintAmount] of the way
  /// towards [cellTintBase] (white in light mode, the night in dark mode).
  final Color cellTintBase;
  final double cellTintAmount;

  /// Locked Journey stops and empty stars.
  final Color locked;

  /// Actions that can't be undone (Delete account), and their text.
  final Color danger, dangerText;

  /// Soft drop shadows under cards and buttons.
  final Color shadow;

  /// The Journey's backdrop: sky (top to bottom), hills (back to front)
  /// and clouds.
  final List<Color> sky, hills;
  final Color cloud;

  bool get isDark => brightness == Brightness.dark;

  /// The cell colour for a bead colour [target].
  Color cellTint(Color target) =>
      Color.lerp(target, cellTintBase, cellTintAmount)!;

  /// A card's soft shadow.
  List<BoxShadow> get cardShadow => [
    BoxShadow(color: shadow, blurRadius: 14, offset: const Offset(0, 4)),
  ];

  static const light = AppPalette(
    brightness: Brightness.light,
    background: Color(0xFFF4EDFB), // lilac
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF3ECFA),
    border: Color(0xFFE6DAF4),
    ink: Color(0xFF2F2244),
    inkSoft: Color(0xFF6F5F86),
    accent: Color(0xFF5A32A3),
    accentSoft: Color(0xFFE9DEFA),
    ribbon: Color(0xFF4B2A7B),
    primary: Color(0xFF2E9E6B),
    primaryEdge: Color(0xFF217552),
    coinPill: Color(0xFFFFF5DA),
    coinPillBorder: Color(0xFFEED493),
    badge: Color(0xFF26215C),
    slotLine: Color(0xFFD5C5EA),
    cellLine: Color(0x403A2A55),
    cellTintBase: Color(0xFFFFFFFF),
    cellTintAmount: 0.55,
    locked: Color(0xFFDCD3E8),
    danger: Color(0xFFC0392B),
    dangerText: Color(0xFFB83A2E),
    shadow: Color(0x1A4B2A7B),
    sky: [Color(0xFFE9DDFB), Color(0xFFF4EDFB), Color(0xFFFDF1E4)],
    hills: [Color(0xFFDCEFD3), Color(0xFFCDE8C2), Color(0xFFBFE0B2)],
    cloud: Color(0xB3FFFFFF),
  );

  static const dark = AppPalette(
    brightness: Brightness.dark,
    background: Color(0xFF15101E),
    surface: Color(0xFF221A2F),
    surfaceAlt: Color(0xFF2D2440),
    border: Color(0xFF3A2E50),
    ink: Color(0xFFF2ECFA),
    inkSoft: Color(0xFFB4A6C8),
    accent: Color(0xFFC1A6F5),
    accentSoft: Color(0xFF362A4E),
    ribbon: Color(0xFF4A2D80),
    primary: Color(0xFF2FA772),
    primaryEdge: Color(0xFF1E7A51),
    coinPill: Color(0xFF30271A),
    coinPillBorder: Color(0xFF6E5624),
    badge: Color(0xFF6F4FCF),
    slotLine: Color(0xFF4B3D64),
    cellLine: Color(0x26FFFFFF),
    cellTintBase: Color(0xFF1B1426),
    cellTintAmount: 0.58,
    locked: Color(0xFF3A3150),
    danger: Color(0xFFC6463A),
    dangerText: Color(0xFFFF8E80),
    shadow: Color(0x59000000),
    sky: [Color(0xFF1D1533), Color(0xFF17112A), Color(0xFF1C1424)],
    hills: [Color(0xFF1F2E27), Color(0xFF1B2A22), Color(0xFF16241C)],
    cloud: Color(0x14FFFFFF),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) {
    // The ends are the sets themselves, so the board's caches keep them.
    if (other == null || t <= 0) return this;
    if (t >= 1) return other;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> l(List<Color> a, List<Color> b) => [
      for (var i = 0; i < a.length; i++) c(a[i], b[i]),
    ];
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: c(background, other.background),
      surface: c(surface, other.surface),
      surfaceAlt: c(surfaceAlt, other.surfaceAlt),
      border: c(border, other.border),
      ink: c(ink, other.ink),
      inkSoft: c(inkSoft, other.inkSoft),
      accent: c(accent, other.accent),
      accentSoft: c(accentSoft, other.accentSoft),
      ribbon: c(ribbon, other.ribbon),
      primary: c(primary, other.primary),
      primaryEdge: c(primaryEdge, other.primaryEdge),
      coinPill: c(coinPill, other.coinPill),
      coinPillBorder: c(coinPillBorder, other.coinPillBorder),
      badge: c(badge, other.badge),
      slotLine: c(slotLine, other.slotLine),
      cellLine: c(cellLine, other.cellLine),
      cellTintBase: c(cellTintBase, other.cellTintBase),
      cellTintAmount:
          cellTintAmount + (other.cellTintAmount - cellTintAmount) * t,
      locked: c(locked, other.locked),
      danger: c(danger, other.danger),
      dangerText: c(dangerText, other.dangerText),
      shadow: c(shadow, other.shadow),
      sky: l(sky, other.sky),
      hills: l(hills, other.hills),
      cloud: c(cloud, other.cloud),
    );
  }
}

/// Colours that are the same in light and dark mode.
abstract final class AppColors {
  static const gold = Color(0xFFF6C443);
  static const goldEdge = Color(0xFFC98F1C);

  /// Text and icons on gold.
  static const onGold = Color(0xFF3D2A0E);

  /// The red dot and the red count badge.
  static const alert = Color(0xFFE0443E);
  static const dangerEdge = Color(0xFF85281F);
}

extension AppPaletteOf on BuildContext {
  /// The current colour set (light or dark).
  AppPalette get colors =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}

/// The app's Material theme for [p]: Material widgets (switches, text
/// buttons, chips, snack bars) pick up the game's colours from it.
ThemeData appTheme(AppPalette p) {
  final onAccent = p.isDark ? const Color(0xFF1E1233) : Colors.white;
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.accent,
    onPrimary: onAccent,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.ink,
    secondary: p.primary,
    onSecondary: Colors.white,
    secondaryContainer: p.accentSoft,
    onSecondaryContainer: p.ink,
    tertiary: AppColors.gold,
    onTertiary: AppColors.onGold,
    error: p.danger,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.ink,
    onSurfaceVariant: p.inkSoft,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.surfaceAlt,
    outline: p.border,
    outlineVariant: p.border,
    inverseSurface: p.ribbon,
    onInverseSurface: Colors.white,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final base = ThemeData(
    colorScheme: scheme,
    brightness: p.brightness,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.background,
  );
  final text = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink);
  final label = text.labelLarge!;
  return base.copyWith(
    extensions: [p],
    textTheme: text,
    iconTheme: IconThemeData(color: p.ink),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1),
    // Popups keep a phone-like width on tablets.
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      constraints: const BoxConstraints(
        minWidth: 280,
        maxWidth: AppLayout.dialogWidth,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.popup),
      ),
      titleTextStyle: text.titleLarge!.copyWith(
        color: p.ink,
        fontSize: AppText.popupTitle,
        fontWeight: FontWeight.w800,
      ),
      contentTextStyle: text.bodyLarge!.copyWith(
        color: p.ink,
        fontSize: AppText.body,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        textStyle: label.copyWith(
          fontSize: AppText.body,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : p.inkSoft,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.primary : p.surfaceAlt,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.primary : p.border,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accent : p.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onAccent : p.ink,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onAccent : p.inkSoft,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: p.border)),
        textStyle: WidgetStatePropertyAll(
          label.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ribbon,
      contentTextStyle: text.bodyMedium!.copyWith(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.primary,
      linearTrackColor: p.surfaceAlt,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.accent,
      textColor: p.ink,
      subtitleTextStyle: text.bodyMedium!.copyWith(
        color: p.inkSoft,
        fontSize: AppText.label,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface),
  );
}

abstract final class AppRadius {
  static const double card = 16;
  static const double popup = 24;
  static const double button = 16;
}

abstract final class AppText {
  static const double title = 28;
  static const double popupTitle = 20;
  static const double body = 16;
  static const double label = 13;
}

/// Game feel numbers (docs/PLAN.md → Animation and feel).
abstract final class Motion {
  static const double flightSeconds = 0.22;
  static const double staggerSeconds = 0.02;

  /// A whole group never takes longer than this to leave (stagger shrinks).
  static const double maxGroupSpread = 0.3;
  static const double liftSeconds = 0.12;
  static const double liftRise = 6;
  static const double liftScale = 1.1;
  static const double squashSeconds = 0.14;
  static const double compactSeconds = 0.12;

  /// After a move lands, before stored beads start dropping home.
  static const double settlePause = 0.04;
  static const double hintSeconds = 2;

  /// Win: the finished picture grows to fill the screen (tray fades out).
  static const double showcaseSeconds = 0.8;

  /// Win: each bead's ripple bump, and how long the ripple takes to cross
  /// the picture from the centre to the far corners.
  static const double popSeconds = 0.36;
  static const double rippleSeconds = 0.6;

  /// A finished colour: its beads bump and light up in a wave from where
  /// the last one landed, [waveStep] seconds per cell, crossing the board
  /// in at most [waveSeconds].
  static const double waveStep = 0.035;
  static const double waveSeconds = 0.4;
}

/// Widths for small phones and tablets (docs/PLAN.md → Phase 7).
abstract final class AppLayout {
  /// Lists, cards, the calendar and the Journey path stop growing here: on
  /// a tablet they sit in a centred column instead of stretching edge to
  /// edge. A phone is narrower, so nothing changes there.
  static const double contentWidth = 560;

  /// Popups are at most this wide.
  static const double dialogWidth = 440;

  /// Side padding for a list on a screen [screenWidth] wide: [min] on
  /// phones, more on tablets so the content stays [contentWidth] wide.
  static double side(double screenWidth, {double min = 16}) {
    final extra = (screenWidth - contentWidth) / 2;
    return extra > min ? extra : min;
  }
}
