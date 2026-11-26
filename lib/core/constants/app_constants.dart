import '../../data/models/location_model.dart';

/// Application-wide constants
class AppConstants {
  AppConstants._();

  // App Info
  static const String appName = 'Saaed';
  static const String appTagline = 'Emergency Towing Service';

  // Map Configuration
  static const double defaultZoom = 14.0;
  static const double maxZoom = 18.0;
  static const double minZoom = 5.0;

  /// Fallback map center (Muscat) — used ONLY as a map-center default when no
  /// GPS fix is available, never as a fake user position.
  static LocationModel get defaultLocation => LocationModel(
        latitude: 23.5859,
        longitude: 58.4059,
        address: 'Muscat, Oman',
        timestamp: DateTime.now(),
      );

  /// Dark-mode map tiles (Carto), used when the theme brightness is dark.
  static const String cartoDarkTileUrl =
      'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';

  // Service Configuration
  static const double defaultServiceRadiusKm = 20.0;
  static const double maxSearchRadiusKm = 50.0;
  static const Duration searchTimeout = Duration(seconds: 180);

  // Polling — SignalR is the primary channel; these are safety-net fallbacks.
  static const Duration fallbackPollInterval = Duration(seconds: 30);

  // UI
  static const double borderRadius = 16.0;
  static const double largeBorderRadius = 24.0;
  static const double buttonHeight = 56.0;
  static const double iconSize = 28.0;

  // Animation
  static const Duration animationDuration = Duration(milliseconds: 300);
  static const Duration mapAnimationDuration = Duration(milliseconds: 500);
}

/// OpenStreetMap tile server URLs
class MapTileUrls {
  MapTileUrls._();

  // Standard OSM tiles (free, no API key required)
  static const String osmStandard = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  // CartoDB tiles (free, nicer styling)
  static const String cartoLight = 'https://a.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';
  static const String cartoDark = AppConstants.cartoDarkTileUrl;
}
