import 'package:latlong2/latlong.dart';

/// Represents a geographic location with coordinates and optional metadata.
/// 
/// This model is designed to be easily serializable for future backend integration.
/// TODO: Add toJson/fromJson methods when integrating with real backend
class LocationModel {
  final double latitude;
  final double longitude;
  final String? address;
  final DateTime timestamp;

  const LocationModel({
    required this.latitude,
    required this.longitude,
    this.address,
    required this.timestamp,
  });

  /// Converts to LatLng for use with flutter_map
  LatLng toLatLng() => LatLng(latitude, longitude);

  /// Creates from LatLng
  factory LocationModel.fromLatLng(LatLng latLng, {String? address}) {
    return LocationModel(
      latitude: latLng.latitude,
      longitude: latLng.longitude,
      address: address,
      timestamp: DateTime.now(),
    );
  }

  /// Calculate distance to another location in kilometers
  double distanceTo(LocationModel other) {
    const Distance distance = Distance();
    return distance.as(
      LengthUnit.Kilometer,
      toLatLng(),
      other.toLatLng(),
    );
  }

  LocationModel copyWith({
    double? latitude,
    double? longitude,
    String? address,
    DateTime? timestamp,
  }) {
    return LocationModel(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  // TODO: Implement when connecting to backend
  // Map<String, dynamic> toJson() => {...};
  // factory LocationModel.fromJson(Map<String, dynamic> json) => ...;
}
