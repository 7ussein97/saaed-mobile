import 'location_model.dart';

/// Types of towing/recovery vehicles available
enum VehicleType {
  flatbed,
  towTruck,
  crane,
  recovery;

  String get displayName {
    switch (this) {
      case VehicleType.flatbed:
        return 'Flatbed';
      case VehicleType.towTruck:
        return 'Tow Truck';
      case VehicleType.crane:
        return 'Crane';
      case VehicleType.recovery:
        return 'Recovery';
    }
  }

  String get icon {
    switch (this) {
      case VehicleType.flatbed:
        return '🚛';
      case VehicleType.towTruck:
        return '🚗';
      case VehicleType.crane:
        return '🏗️';
      case VehicleType.recovery:
        return '🔧';
    }
  }
}

/// Represents a service provider (tow truck operator).
/// 
/// Designed for easy migration to backend:
/// TODO: Add Firebase/Supabase integration methods
/// TODO: Add authentication fields (userId, authToken)
/// TODO: Add rating/review fields
class ServiceProviderModel {
  final String id;
  final String name;
  final String phoneNumber;
  final VehicleType vehicleType;
  final String vehiclePlate;
  final LocationModel currentLocation;
  final bool isAvailable;
  final double serviceRadiusKm;
  final double rating;
  final int completedJobs;

  const ServiceProviderModel({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.vehicleType,
    required this.vehiclePlate,
    required this.currentLocation,
    this.isAvailable = false,
    this.serviceRadiusKm = 20.0,
    this.rating = 5.0,
    this.completedJobs = 0,
  });

  /// Check if provider can service a location
  bool canServiceLocation(LocationModel userLocation) {
    if (!isAvailable) return false;
    final distance = currentLocation.distanceTo(userLocation);
    return distance <= serviceRadiusKm;
  }

  /// Get distance to a location
  double distanceToUser(LocationModel userLocation) {
    return currentLocation.distanceTo(userLocation);
  }

  ServiceProviderModel copyWith({
    String? id,
    String? name,
    String? phoneNumber,
    VehicleType? vehicleType,
    String? vehiclePlate,
    LocationModel? currentLocation,
    bool? isAvailable,
    double? serviceRadiusKm,
    double? rating,
    int? completedJobs,
  }) {
    return ServiceProviderModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      vehicleType: vehicleType ?? this.vehicleType,
      vehiclePlate: vehiclePlate ?? this.vehiclePlate,
      currentLocation: currentLocation ?? this.currentLocation,
      isAvailable: isAvailable ?? this.isAvailable,
      serviceRadiusKm: serviceRadiusKm ?? this.serviceRadiusKm,
      rating: rating ?? this.rating,
      completedJobs: completedJobs ?? this.completedJobs,
    );
  }

  // TODO: Implement when connecting to backend
  // Map<String, dynamic> toJson() => {...};
  // factory ServiceProviderModel.fromJson(Map<String, dynamic> json) => ...;
}
