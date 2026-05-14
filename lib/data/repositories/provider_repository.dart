import '../models/models.dart';
import '../mock/mock_providers.dart';

/// Repository for managing service providers.
/// 
/// This abstraction layer separates data access from business logic,
/// making it easy to swap mock data for real backend.
/// 
/// TODO: Implement FirebaseProviderRepository or SupabaseProviderRepository
/// that extends this interface when integrating with a real backend.
abstract class IProviderRepository {
  Future<List<ServiceProviderModel>> getAllProviders();
  Future<List<ServiceProviderModel>> getAvailableProviders();
  Future<List<ServiceProviderModel>> findNearbyProviders(
    LocationModel userLocation, {
    double maxDistanceKm,
  });
  Future<ServiceProviderModel?> getProviderById(String id);
  Future<void> updateProviderLocation(String id, LocationModel location);
  Future<void> updateProviderAvailability(String id, bool isAvailable);
}

/// Mock implementation using in-memory static data.
/// 
/// This implementation stores providers in memory and simulates
/// async operations that would occur with a real backend.
class MockProviderRepository implements IProviderRepository {
  // In-memory cache of providers (simulates database)
  final List<ServiceProviderModel> _providers = List.from(MockProviders.providers);

  @override
  Future<List<ServiceProviderModel>> getAllProviders() async {
    // Simulate network delay
    await Future.delayed(const Duration(milliseconds: 300));
    return List.from(_providers);
  }

  @override
  Future<List<ServiceProviderModel>> getAvailableProviders() async {
    await Future.delayed(const Duration(milliseconds: 200));
    return _providers.where((p) => p.isAvailable).toList();
  }

  @override
  Future<List<ServiceProviderModel>> findNearbyProviders(
    LocationModel userLocation, {
    double maxDistanceKm = 50.0,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));
    
    final nearby = _providers
        .where((p) => p.isAvailable && p.canServiceLocation(userLocation))
        .toList()
      ..sort((a, b) => a.distanceToUser(userLocation)
          .compareTo(b.distanceToUser(userLocation)));
    
    return nearby;
  }

  @override
  Future<ServiceProviderModel?> getProviderById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    try {
      return _providers.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> updateProviderLocation(String id, LocationModel location) async {
    await Future.delayed(const Duration(milliseconds: 100));
    
    final index = _providers.indexWhere((p) => p.id == id);
    if (index != -1) {
      _providers[index] = _providers[index].copyWith(currentLocation: location);
    }
    
    // TODO: In real backend, this would:
    // - Update Firestore/Supabase document
    // - Trigger real-time listeners for connected clients
  }

  @override
  Future<void> updateProviderAvailability(String id, bool isAvailable) async {
    await Future.delayed(const Duration(milliseconds: 100));
    
    final index = _providers.indexWhere((p) => p.id == id);
    if (index != -1) {
      _providers[index] = _providers[index].copyWith(isAvailable: isAvailable);
    }
    
    // TODO: In real backend, broadcast availability change
  }
}
