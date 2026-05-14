import 'package:flutter/material.dart';

/// Application color palette
/// 
/// Designed for emergency service context:
/// - High contrast for readability in any lighting
/// - Clear status colors for different states
/// - Professional, trustworthy appearance
class AppColors {
  AppColors._();

  // Primary - Deep Navy (Trust, Reliability)
  static const Color primary = Color(0xFF1A2B4A);
  static const Color primaryLight = Color(0xFF2D4263);
  static const Color primaryDark = Color(0xFF0F1A2E);

  // Accent - Vibrant Orange (Emergency, Action)
  static const Color accent = Color(0xFFFF6B35);
  static const Color accentLight = Color(0xFFFF8A5C);
  static const Color accentDark = Color(0xFFE54E1B);

  // Status Colors
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFFBBF24);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Neutral
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF1F5F9);
  static const Color border = Color(0xFFE2E8F0);
  
  // Text
  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textTertiary = Color(0xFF94A3B8);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnAccent = Color(0xFFFFFFFF);

  // Provider Status
  static const Color available = Color(0xFF22C55E);
  static const Color unavailable = Color(0xFF94A3B8);
  static const Color busy = Color(0xFFFBBF24);

  // Map Markers
  static const Color userMarker = Color(0xFF3B82F6);
  static const Color providerMarker = Color(0xFFFF6B35);
  static const Color destinationMarker = Color(0xFF22C55E);
}
