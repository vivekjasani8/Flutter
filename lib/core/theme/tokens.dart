import 'package:flutter/painting.dart';

/// Design tokens from docs/PLAN.md → Screens and UI design.
abstract final class AppColors {
  static const background = Color(0xFFF1E6FB); // lilac
  static const popup = Color(0xFFF1E6FB);
  static const panel = Color(0xFFFFF6E4); // cream
  static const panelBorder = Color(0xFFE2C08A); // tan
  static const panelInset = Color(0xFFF6E7C8);
  static const slotDash = Color(0xFFC9A86A);
  static const ink = Color(0xFF4A3520); // text on cream
  static const inkSoft = Color(0xFF7A5A2A);

  static const primary = Color(0xFF2E9E6B);
  static const primaryEdge = Color(0xFF217552);
  static const secondary = Color(0xFFD9C8F5);
  static const secondaryText = Color(0xFF4B2A7B);
  static const gold = Color(0xFFF6C443);
  static const goldEdge = Color(0xFFC98F1C);
  static const badge = Color(0xFF26215C);
  static const cellLine = Color(0x4D462D14); // hairline, 30% brown

  /// Actions that can't be undone (Delete account).
  static const danger = Color(0xFFB83A2E);
  static const dangerEdge = Color(0xFF85281F);
}

abstract final class AppRadius {
  static const double card = 12;
  static const double popup = 20;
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
