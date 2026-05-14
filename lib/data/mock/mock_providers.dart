import '../models/models.dart';

/// Static mock data for service providers.
/// 
/// This simulates a database of available towing service providers.
/// In a real app, this would be fetched from Firebase/Supabase.
/// 
/// Location is set around Dubai, UAE as an example.
/// TODO: Replace with real backend API calls
class MockProviders {
  static final List<ServiceProviderModel> providers = [
    ServiceProviderModel(
      id: 'provider_001',
      name: 'Ahmed Al Rashid',
      phoneNumber: '+971501234567',
      vehicleType: VehicleType.flatbed,
      vehiclePlate: 'Dubai A 12345',
      currentLocation: LocationModel(
        latitude: 25.2048,
        longitude: 55.2708,
        address: 'Al Barsha, Dubai',
        timestamp: DateTime.now(),
      ),
      isAvailable: true,
      serviceRadiusKm: 25.0,
      rating: 4.8,
      completedJobs: 156,
    ),
    ServiceProviderModel(
      id: 'provider_002',
      name: 'Mohammed Hassan',
      phoneNumber: '+971502345678',
      vehicleType: VehicleType.towTruck,
      vehiclePlate: 'Dubai B 54321',
      currentLocation: LocationModel(
        latitude: 25.1972,
        longitude: 55.2744,
        address: 'Al Quoz, Dubai',
        timestamp: DateTime.now(),
      ),
      isAvailable: true,
      serviceRadiusKm: 20.0,
      rating: 4.9,
      completedJobs: 243,
    ),
    ServiceProviderModel(
      id: 'provider_003',
      name: 'Khalid Omar',
      phoneNumber: '+971503456789',
      vehicleType: VehicleType.crane,
      vehiclePlate: 'Dubai C 67890',
      currentLocation: LocationModel(
        latitude: 25.2285,
        longitude: 55.2866,
        address: 'Business Bay, Dubai',
        timestamp: DateTime.now(),
      ),
      isAvailable: false, // Currently unavailable
      serviceRadiusKm: 30.0,
      rating: 4.7,
      completedJobs: 89,
    ),
    ServiceProviderModel(
      id: 'provider_004',
      name: 'Saeed Abdullah',
      phoneNumber: '+971504567890',
      vehicleType: VehicleType.recovery,
      vehiclePlate: 'Dubai D 11111',
      currentLocation: LocationModel(
        latitude: 25.2532,
        longitude: 55.3657,
        address: 'Deira, Dubai',
        timestamp: DateTime.now(),
      ),
      isAvailable: true,
      serviceRadiusKm: 15.0,
      rating: 4.6,
      completedJobs: 78,
    ),
    ServiceProviderModel(
      id: 'provider_005',
      name: 'Yousef Ali',
      phoneNumber: '+971505678901',
      vehicleType: VehicleType.flatbed,
      vehiclePlate: 'Dubai E 22222',
      currentLocation: LocationModel(
        latitude: 25.0657,
        longitude: 55.1713,
        address: 'Marina, Dubai',
        timestamp: DateTime.now(),
      ),
      isAvailable: true,
      serviceRadiusKm: 20.0,
      rating: 4.5,
      completedJobs: 112,
    ),
  ];

  /// Default user location (Dubai Mall area)
  static LocationModel get defaultUserLocation => LocationModel(
    latitude: 25.1972,
    longitude: 55.2796,
    address: 'Dubai Mall, Dubai',
    timestamp: DateTime.now(),
  );

  /// Get all available providers
  static List<ServiceProviderModel> getAvailableProviders() {
    return providers.where((p) => p.isAvailable).toList();
  }

  /// Find providers within range of a location
  static List<ServiceProviderModel> findNearbyProviders(
    LocationModel userLocation, {
    double maxDistanceKm = 50.0,
  }) {
    return providers
        .where((p) => p.isAvailable && p.canServiceLocation(userLocation))
        .toList()
      ..sort((a, b) => a.distanceToUser(userLocation)
          .compareTo(b.distanceToUser(userLocation)));
  }

  /// Get provider by ID
  static ServiceProviderModel? getProviderById(String id) {
    try {
      return providers.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }
}
