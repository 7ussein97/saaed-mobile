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

  // Service Configuration
  static const double defaultServiceRadiusKm = 20.0;
  static const double maxSearchRadiusKm = 50.0;
  static const int searchTimeoutSeconds = 60;

  // Location Simulation
  static const int locationUpdateIntervalMs = 2000;
  static const double simulatedSpeedKmH = 40.0;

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
  static const String cartoDark = 'https://a.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png';
  
  // Stamen tiles (free, artistic styles)
  static const String stamenToner = 'https://stamen-tiles.a.ssl.fastly.net/toner/{z}/{x}/{y}.png';
}
