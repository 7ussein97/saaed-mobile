import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/models/models.dart';
import '../../core/services/services.dart';

/// State manager for service requester (user needing towing).
/// 
/// Now connects to the real ASP.NET backend API.
class RequesterState extends ChangeNotifier {
  final ApiService _apiService;
  final RealLocationService locationService;

  RequesterState({
    required ApiService apiService,
    required this.locationService,
  }) : _apiService = apiService;

  // Current request
  TowRequestModel? _currentRequest;
  TowRequestModel? get currentRequest => _currentRequest;

  // Available providers
  List<ServiceProviderModel> _nearbyProviders = [];
  List<ServiceProviderModel> get nearbyProviders => _nearbyProviders;

  // Loading/searching state
  bool _isSearching = false;
  bool get isSearching => _isSearching;

  // Error state
  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  // Provider movement simulation
  ProviderMovementSimulator? _movementSimulator;

  // User location
  LocationModel? _userLocation;
  LocationModel? get userLocation => _userLocation;

  // Request ID (int for API)
  int? _currentRequestId;

  // Polling timer for request updates
  Timer? _pollingTimer;

  /// Start a new towing request
  Future<void> requestTowing({
    required LocationModel userLocation,
    String? vehicleDescription,
    String? problemDescription,
  }) async {
    _isSearching = true;
    _errorMessage = null;
    _userLocation = userLocation;
    notifyListeners();

    try {
      // Create request via API
      _currentRequest = await _apiService.createRequest(
        userLatitude: userLocation.latitude,
        userLongitude: userLocation.longitude,
        userAddress: userLocation.address,
        vehicleDescription: vehicleDescription,
        problemDescription: problemDescription,
      );
      
      _currentRequestId = int.tryParse(_currentRequest!.id);
      notifyListeners();

      // Search for nearby providers
      await _searchForProviders(userLocation);

    } catch (e) {
      _errorMessage = 'Failed to create request: $e';
      _isSearching = false;
      notifyListeners();
    }
  }

  /// Search for nearby available providers
  Future<void> _searchForProviders(LocationModel userLocation) async {
    try {
      _nearbyProviders = await _apiService.findNearbyProviders(
        latitude: userLocation.latitude,
        longitude: userLocation.longitude,
        radiusKm: 50.0,
      );

      // Even if no providers available right now, the request is created
      // and providers will see it when they come online
      if (_nearbyProviders.isEmpty) {
        debugPrint('No providers available right now, but request is created');
      }

      // Request is now pending - waiting for a provider to accept
      _currentRequest = _currentRequest?.copyWith(status: RequestStatus.pending);
      _isSearching = false;
      notifyListeners();

      // Start polling for updates - when provider accepts, status will change
      _startPolling();

    } catch (e) {
      _errorMessage = 'Error searching for providers: $e';
      _isSearching = false;
      notifyListeners();
    }
  }

  /// Assign provider to request via API
  Future<void> _acceptRequest(ServiceProviderModel provider) async {
    if (_currentRequestId == null) return;

    try {
      final providerId = int.tryParse(provider.id);
      if (providerId == null) return;

      _currentRequest = await _apiService.assignProvider(
        _currentRequestId!,
        providerId,
      );
      
      _isSearching = false;
      notifyListeners();

      // Start simulating provider movement
      _startProviderMovementSimulation(provider);

      // Start polling for updates
      _startPolling();

    } catch (e) {
      _errorMessage = 'Failed to assign provider: $e';
      _isSearching = false;
      notifyListeners();
    }
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      await _refreshRequest();
    });
    // Also refresh immediately
    _refreshRequest();
  }

  /// Ensure polling is running (called from tracking screen)
  void ensurePolling() {
    if (_pollingTimer == null || !_pollingTimer!.isActive) {
      if (_currentRequestId != null) {
        debugPrint('Starting polling for request $_currentRequestId');
        _startPolling();
      }
    }
  }

  /// Manual refresh triggered by user
  Future<void> manualRefresh() async {
    debugPrint('Manual refresh triggered for request $_currentRequestId');
    await _refreshRequest();
  }

  Future<void> _refreshRequest() async {
    if (_currentRequestId == null) return;

    try {
      final updated = await _apiService.getRequestById(_currentRequestId!);
      if (updated != null) {
        final wasSearchingOrPending = _currentRequest?.status == RequestStatus.searching ||
            _currentRequest?.status == RequestStatus.pending;
        final isNowAccepted = updated.status == RequestStatus.accepted;

        _currentRequest = updated;
        notifyListeners();

        // Provider just accepted - start tracking their movement
        if (wasSearchingOrPending && isNowAccepted && updated.assignedProvider != null) {
          _startProviderMovementSimulation(updated.assignedProvider!);
        }

        // Stop polling if request is completed or cancelled
        if (updated.status == RequestStatus.completed || 
            updated.status == RequestStatus.cancelled) {
          _pollingTimer?.cancel();
          _movementSimulator?.dispose();
        }
      }
    } catch (e) {
      debugPrint('Error refreshing request: $e');
    }
  }

  /// Start simulating provider moving toward user
  void _startProviderMovementSimulation(ServiceProviderModel provider) {
    if (_userLocation == null) return;

    _movementSimulator?.dispose();
    _movementSimulator = ProviderMovementSimulator(
      onLocationUpdate: (newLocation) async {
        // Update provider location via API
        if (_currentRequestId != null) {
          try {
            _currentRequest = await _apiService.updateProviderLocationInRequest(
              _currentRequestId!,
              newLocation.latitude,
              newLocation.longitude,
            );
            notifyListeners();
          } catch (e) {
            debugPrint('Error updating provider location: $e');
          }
        }
      },
      onArrived: () async {
        if (_currentRequestId != null) {
          try {
            _currentRequest = await _apiService.updateRequestStatus(
              _currentRequestId!,
              'Arrived',
            );
            notifyListeners();
          } catch (e) {
            debugPrint('Error updating status to arrived: $e');
          }
        }
      },
    );

    _movementSimulator!.startSimulation(
      providerStart: provider.currentLocation,
      userLocation: _userLocation!,
      updateIntervalMs: 3000,
      speedKmPerHour: 60.0,
    );
  }

  /// Cancel the current request
  Future<void> cancelRequest() async {
    if (_currentRequestId == null) return;

    _movementSimulator?.dispose();
    _pollingTimer?.cancel();

    try {
      _currentRequest = await _apiService.cancelRequest(_currentRequestId!);
      notifyListeners();
    } catch (e) {
      debugPrint('Error cancelling request: $e');
    }
  }

  /// Mark request as completed
  Future<void> completeRequest() async {
    if (_currentRequestId == null) return;

    _movementSimulator?.dispose();
    _pollingTimer?.cancel();

    try {
      _currentRequest = await _apiService.updateRequestStatus(
        _currentRequestId!,
        'Completed',
      );
      notifyListeners();
    } catch (e) {
      debugPrint('Error completing request: $e');
    }
  }

  /// Reset state for new request
  void reset() {
    _movementSimulator?.dispose();
    _pollingTimer?.cancel();
    _currentRequest = null;
    _currentRequestId = null;
    _nearbyProviders = [];
    _isSearching = false;
    _errorMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _movementSimulator?.dispose();
    _pollingTimer?.cancel();
    super.dispose();
  }
}
