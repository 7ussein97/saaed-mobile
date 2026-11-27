import 'package:flutter/material.dart';

/// Application color palette — "SwiftTow / RapidRescue" Stitch design system.
///
/// High-utility functionalism for a roadside-assistance context:
/// - **Safety Orange** is the brand colour, reserved for primary calls to
///   action and active tracking markers so they are the first thing a user
///   sees, even in bright sunlight.
/// - **Deep Navy** grounds structural icons and the user's own map marker.
/// - A warm **cream surface** minimises glare while staying clean.
///
/// Apart from the dark section at the bottom these are the LIGHT tones, and
/// they belong in the theme definitions and in fills, borders and tints. Brand
/// TEXT and icons on a themed surface come from
/// `Theme.of(context).colorScheme.primary` instead — the deep tone on cream,
/// the bright tone on navy. [primary] used directly as a foreground carries
/// about 2.2:1 against a dark surface.
///
/// The constant *names* are preserved from the previous (navy/grey) palette so
/// the rest of the app keeps compiling — only the values changed.
class AppColors {
  AppColors._();

  // Primary — Safety Orange (brand, CTAs). Deep tone for filled buttons.
  static const Color primary = Color(0xFF904D00); // surface-tint / primary
  static const Color primaryLight = Color(0xFFB36A1F);
  static const Color primaryDark = Color(0xFF6E3900); // on-primary-fixed-variant
  static const Color onPrimaryContainer = Color(0xFF623200);

  // Accent — the one bright Safety Orange: highlights, chips, markers, sliders
  // and the light scheme's primary container.
  static const Color accent = Color(0xFFFF8C00);
  static const Color accentLight = Color(0xFFFFB77D); // inverse-primary
  static const Color accentDark = Color(0xFFC46E00);

  /// The light scheme's container tone — the same brand accent under the name
  /// Material expects. Reach for [accent].
  static const Color primaryContainer = accent;

  // Secondary — Deep Navy (structure, user marker, secondary text).
  static const Color navy = Color(0xFF4F6073);
  static const Color navyContainer = Color(0xFFD2E4FB);

  // Status Colors
  static const Color success = Color(0xFF1E8E3E);
  static const Color warning = Color(0xFFB36A1F);
  static const Color error = Color(0xFFBA1A1A);
  static const Color info = Color(0xFF00658F); // tertiary (teal-blue)

  // Neutral — warm cream surfaces
  static const Color background = Color(0xFFFFF8F5); // surface
  static const Color surface = Color(0xFFFFFFFF); // surface-container-lowest (cards)
  static const Color surfaceVariant = Color(0xFFFFEADD); // surface-container (warm tint)
  static const Color surfaceContainerHigh = Color(0xFFF9E4D7);
  static const Color border = Color(0xFFDDC1AE); // outline-variant (warm)

  // Text
  static const Color textPrimary = Color(0xFF241912); // on-surface
  static const Color textSecondary = Color(0xFF564334); // on-surface-variant
  static const Color textTertiary = Color(0xFF897362); // outline
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnAccent = Color(0xFFFFFFFF);

  // Provider Status
  static const Color available = success;
  static const Color unavailable = Color(0xFF897362);
  static const Color busy = warning;

  // Map Markers — Navy dot for the user, Safety Orange for the service vehicle.
  static const Color userMarker = Color(0xFF4F6073);
  static const Color providerMarker = Color(0xFFFF8C00);
  static const Color destinationMarker = success;

  // ==================== DARK PALETTE ====================
  // Deep navy surfaces with the same Safety Orange brand colour. Bright orange
  // becomes the primary so CTAs keep their punch on dark backgrounds.

  static const Color darkPrimary = Color(0xFFFF8C00);
  static const Color darkOnPrimary = Color(0xFF2B1700);
  static const Color darkPrimaryContainer = Color(0xFF6E3900);
  static const Color darkOnPrimaryContainer = Color(0xFFFFDCC2);

  static const Color darkNavy = Color(0xFFB7C7DB);
  static const Color darkNavyContainer = Color(0xFF374B61);

  static const Color darkBackground = Color(0xFF10151C);
  static const Color darkSurface = Color(0xFF1A212C);
  static const Color darkSurfaceVariant = Color(0xFF232C3A);
  static const Color darkSurfaceContainerHigh = Color(0xFF2A3444);
  static const Color darkBorder = Color(0xFF3D4A5C);

  static const Color darkTextPrimary = Color(0xFFECEFF4);
  static const Color darkTextSecondary = Color(0xFFB3BDC9);
  static const Color darkTextTertiary = Color(0xFF7F8B9A);

  static const Color darkSuccess = Color(0xFF5DBB7A);
  static const Color darkWarning = Color(0xFFE8A33E);
  static const Color darkError = Color(0xFFFFB4AB);
  static const Color darkInfo = Color(0xFF7CC8F0);
}
