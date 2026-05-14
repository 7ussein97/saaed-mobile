import 'package:uuid/uuid.dart';
import '../models/models.dart';

/// Repository for managing tow requests.
/// 
/// Handles the lifecycle of towing service requests from creation
/// through completion or cancellation.
/// 
/// TODO: Implement real-time sync with Firebase/Supabase
/// TODO: Add push notification triggers for request state changes
abstract class IRequestRepository {
  Future<TowRequestModel> createRequest(TowRequestModel request);
  Future<TowRequestModel?> getRequestById(String id);
  Future<List<TowRequestModel>> getPendingRequestsForProvider(String providerId);
  Future<void> updateRequestStatus(String id, RequestStatus status);
  Future<void> assignProvider(String requestId, ServiceProviderModel provider);
  Future<void> cancelRequest(String id);
  Stream<TowRequestModel?> watchRequest(String id);
}

/// Mock implementation using in-memory storage.
class MockRequestRepository implements IRequestRepository {
  final Map<String, TowRequestModel> _requests = {};
  final _uuid = const Uuid();
  
  // Simulated stream controllers for real-time updates
  final Map<String, List<void Function(TowRequestModel?)>> _watchers = {};

  @override
  Future<TowRequestModel> createRequest(TowRequestModel request) async {
    await Future.delayed(const Duration(milliseconds: 300));
    
    final newRequest = request.copyWith(
      id: _uuid.v4(),
      createdAt: DateTime.now(),
    );
    
    _requests[newRequest.id] = newRequest;
    _notifyWatchers(newRequest.id);
    
    // TODO: In real backend:
    // - Create document in Firestore/Supabase
    // - Send push notification to nearby providers
    // - Start real-time location sharing
    
    return newRequest;
  }

  @override
  Future<TowRequestModel?> getRequestById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    return _requests[id];
  }

  @override
  Future<List<TowRequestModel>> getPendingRequestsForProvider(String providerId) async {
    await Future.delayed(const Duration(milliseconds: 200));
    
    // In a real app, this would filter by provider's service area
    return _requests.values
        .where((r) => r.status == RequestStatus.pending || r.status == RequestStatus.searching)
        .toList();
  }

  @override
  Future<void> updateRequestStatus(String id, RequestStatus status) async {
    await Future.delayed(const Duration(milliseconds: 100));
    
    final request = _requests[id];
    if (request != null) {
      _requests[id] = request.copyWith(
        status: status,
        completedAt: status == RequestStatus.completed ? DateTime.now() : null,
      );
      _notifyWatchers(id);
    }
    
    // TODO: In real backend:
    // - Update document status
    // - Send push notification to user
    // - If completed, trigger rating prompt
  }

  @override
  Future<void> assignProvider(String requestId, ServiceProviderModel provider) async {
    await Future.delayed(const Duration(milliseconds: 200));
    
    final request = _requests[requestId];
    if (request != null) {
      // Calculate estimated arrival time based on distance
      final distance = provider.distanceToUser(request.pickupLocation);
      final estimatedMinutes = (distance / 40) * 60; // Assuming 40 km/h average speed
      
      _requests[requestId] = request.copyWith(
        status: RequestStatus.accepted,
        assignedProvider: provider,
        acceptedAt: DateTime.now(),
        estimatedArrivalMinutes: estimatedMinutes,
      );
      _notifyWatchers(requestId);
    }
    
    // TODO: In real backend:
    // - Mark provider as busy
    // - Start sharing provider's live location with user
    // - Send confirmation notification to both parties
  }

  @override
  Future<void> cancelRequest(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    
    final request = _requests[id];
    if (request != null && request.canBeCancelled) {
      _requests[id] = request.copyWith(status: RequestStatus.cancelled);
      _notifyWatchers(id);
    }
    
    // TODO: In real backend:
    // - Free up the provider if assigned
    // - Log cancellation for analytics
    // - Potentially apply cancellation policy
  }

  @override
  Stream<TowRequestModel?> watchRequest(String id) {
    // Simplified stream implementation
    // In real app, use Firestore/Supabase real-time listeners
    return Stream.periodic(
      const Duration(seconds: 1),
      (_) => _requests[id],
    );
  }

  void _notifyWatchers(String id) {
    final watchers = _watchers[id];
    if (watchers != null) {
      final request = _requests[id];
      for (final callback in watchers) {
        callback(request);
      }
    }
  }

  /// Update provider location in an active request (for live tracking)
  Future<void> updateProviderLocationInRequest(
    String requestId,
    LocationModel newLocation,
  ) async {
    final request = _requests[requestId];
    if (request != null && request.assignedProvider != null) {
      final updatedProvider = request.assignedProvider!.copyWith(
        currentLocation: newLocation,
      );
      
      final distance = updatedProvider.distanceToUser(request.pickupLocation);
      final estimatedMinutes = (distance / 40) * 60;
      
      _requests[requestId] = request.copyWith(
        assignedProvider: updatedProvider,
        estimatedArrivalMinutes: estimatedMinutes,
        status: distance < 0.1 ? RequestStatus.arrived : request.status,
      );
      _notifyWatchers(requestId);
    }
  }
}
