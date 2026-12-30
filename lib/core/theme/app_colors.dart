import 'package:material_ui/material_ui.dart';

/// Brand tokens from pocket-logo.png (navy / orange / teal).
abstract final class AppColors {
  static const navy = Color(0xFF212943);
  static const orange = Color(0xFFF26522);
  /// Deeper orange for gradients (logo orange → navy blend).
  static const orangeDeep = Color(0xFFC24E1A);
  static const teal = Color(0xFF209494);
  static const bg = Color(0xFFFFFFFF);
  static const card = Color(0xFFFFFFFF);
  static const muted = Color(0xFF6B7280);
  static const danger = Color(0xFFEF4444);
  static const border = Color(0xFFE5E7EB);
  static const onOrange = Color(0xFFFFFFFF);
  static const onNavy = Color(0xFFF8FAFC);
  static const peach = Color(0xFFFFF1EA);
  static const peachSoft = Color(0xFFFFF8F4);
  static const canvasGrey = Color(0xFFF3F4F6);
  static const restFill = Color(0xFFE8EAF0);
  static const calendarPartly = Color(0xFFE0A100);
  static const calendarRest = Color(0xFFD1D5DB);
  static const calendarReturn = Color(0xFF7C6CF0);
  static const legendPrimary = Color(0xFFF4A6A0);
  static const legendSecondary = Color(0xFFC9B6F2);
  static const legendTertiary = Color(0xFF8EC8F0);
  static const bodyGrey = Color(0xFFD5D8E0);
  static const ringTrack = Color(0xFFFFE4D6);
  static const whiteMuted = Color(0xB3FFFFFF);
  static const overlay = Color(0x8A000000);
  static const transparent = Color(0x00000000);

  /// Hero cards: deep navy into a warm dark corner.
  static const heroTop = Color(0xFF1B2236);
  static const heroWarm = Color(0xFF3A2419);
  /// Orange buttons: lighter top into brand orange.
  static const orangeLight = Color(0xFFFF8A4A);
  static const cardLine = Color(0xFFEDEFF3);
  static const track = Color(0xFFF1F2F5);
  static const chipGrey = Color(0xFFF3F4F6);
}

/// Shared gradients and soft shadows for the mockup look.
abstract final class PocketDecor {
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.heroTop, AppColors.navy, AppColors.heroWarm],
    stops: [0, 0.55, 1],
  );

  static const orangeGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.orangeLight, AppColors.orange],
  );

  static const cardShadow = [
    BoxShadow(
      color: Color(0x0F111827),
      blurRadius: 18,
      offset: Offset(0, 6),
    ),
  ];

  static const heroShadow = [
    BoxShadow(
      color: Color(0x33111929),
      blurRadius: 24,
      offset: Offset(0, 10),
    ),
  ];

  static const orangeShadow = [
    BoxShadow(
      color: Color(0x40F26522),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];
}

/// Shared layout constants for brand-consistent screens.
abstract final class PocketSpacing {
  static const page = EdgeInsets.fromLTRB(20, 16, 20, 24);
  static const pageAll = EdgeInsets.all(20);
  static const radius = 18.0;
}
