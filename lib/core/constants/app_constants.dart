import '../../data/models/location_model.dart';

/// Application-wide constants
class AppConstants {
  AppConstants._();

  // App Info
  static const String appName = 'Saaed';
  static const String appTagline = 'Emergency Towing Service';

  /// Android application id. Sent to the OpenStreetMap tile servers as the
  /// identifying part of the User-Agent, which their usage policy requires.
  static const String packageIdentifier = 'om.frontech.saaed';

  // Map Configuration
  static const double defaultZoom = 14.0;

  /// Deepest zoom the standard OpenStreetMap raster tiles are rendered at.
  static const double maxZoom = 19.0;
  static const double minZoom = 5.0;

  /// Fallback map center (Muscat) — used ONLY as a map-center default when no
  /// GPS fix is available, never as a fake user position.
  static LocationModel get defaultLocation => LocationModel(
        latitude: 23.5859,
        longitude: 58.4059,
        address: 'Muscat, Oman',
        timestamp: DateTime.now(),
      );

  /// OpenStreetMap licence page, opened from the map attribution.
  static const String osmCopyrightUrl =
      'https://www.openstreetmap.org/copyright';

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

/// Tile server URLs.
///
/// Only the standard OpenStreetMap raster tiles are used: free, no account and
/// no API key. There is no official OSM dark tile server, so the dark theme
/// renders these same tiles through a colour filter — see `OsmTileLayer`.
class MapTileUrls {
  MapTileUrls._();

  static const String osmStandard =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
}
