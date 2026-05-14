import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/models/models.dart';
import '../../core/services/services.dart';

/// State manager for service providers (tow truck operators).
/// 
/// Now connects to the real ASP.NET backend API.
class ProviderState extends ChangeNotifier {
  final ApiService _apiService;

  ProviderState({
    required ApiService apiService,
  }) : _apiService = apiService;

  // Current provider profile
  ServiceProviderModel? _currentProvider;
  ServiceProviderModel? get currentProvider => _currentProvider;

  // Provider ID (int for API)
  int? _currentProviderId;

  // Availability status
  bool _isAvailable = false;
  bool get isAvailable => _isAvailable;

  // Incoming requests
  List<TowRequestModel> _incomingRequests = [];
  List<TowRequestModel> get incomingRequests => _incomingRequests;

  // Active job
  TowRequestModel? _activeJob;
  TowRequestModel? get activeJob => _activeJob;

  // Active job ID
  int? _activeJobId;

  // Loading state
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  // Cancellation notification
  bool _jobWasCancelled = false;
  bool get jobWasCancelled => _jobWasCancelled;
  String? _cancellationMessage;
  String? get cancellationMessage => _cancellationMessage;

  Timer? _requestPollingTimer;
  Timer? _activeJobPollingTimer;

  /// Initialize with a provider profile from API
  /// If providerId is given, load that specific provider
  /// Otherwise, get all providers and let user select one
  Future<void> initialize({int? providerId}) async {
    _isLoading = true;
    notifyListeners();

    try {
      if (providerId != null) {
        // Load specific provider by ID
        final provider = await _apiService.getProviderById(providerId);
        if (provider != null) {
          _currentProvider = provider;
          _currentProviderId = providerId;
          _isAvailable = provider.isAvailable;
        }
      } else {
        // Get all providers - for selection
        final providers = await _apiService.getAllProviders();
        if (providers.isNotEmpty) {
          // Use the last one (most recently registered) for demo purposes
          _currentProvider = providers.last;
          _currentProviderId = int.tryParse(_currentProvider!.id);
          _isAvailable = _currentProvider!.isAvailable;
        }
      }
    } catch (e) {
      debugPrint('Error initializing provider state: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Toggle availability status via API
  Future<void> toggleAvailability() async {
    if (_currentProviderId == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      _isAvailable = !_isAvailable;
      
      _currentProvider = await _apiService.updateProviderAvailability(
        _currentProviderId!,
        _isAvailable,
      );

      if (_isAvailable) {
        _startListeningForRequests();
      } else {
        _stopListeningForRequests();
      }
    } catch (e) {
      debugPrint('Error toggling availability: $e');
      _isAvailable = !_isAvailable; // Revert
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Start polling for incoming requests
  void _startListeningForRequests() {
    _requestPollingTimer?.cancel();
    _requestPollingTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _checkForRequests(),
    );
    // Check immediately
    _checkForRequests();
  }

  void _stopListeningForRequests() {
    _requestPollingTimer?.cancel();
    _incomingRequests = [];
    notifyListeners();
  }

  Future<void> _checkForRequests() async {
    if (_currentProvider == null || !_isAvailable) return;

    try {
      _incomingRequests = await _apiService.getPendingRequests();
      notifyListeners();
    } catch (e) {
      debugPrint('Error checking for requests: $e');
    }
  }

  /// Manually refresh the requests list
  Future<void> refreshRequests() async {
    try {
      _incomingRequests = await _apiService.getPendingRequests();
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing requests: $e');
    }
  }

  /// Accept an incoming request
  Future<bool> acceptRequest(TowRequestModel request) async {
    if (_currentProviderId == null) return false;

    _isLoading = true;
    notifyListeners();

    try {
      final requestId = int.tryParse(request.id);
      if (requestId == null) return false;

      debugPrint('Accepting request $requestId as provider $_currentProviderId');
      
      _activeJob = await _apiService.assignProvider(requestId, _currentProviderId!);
      _activeJobId = requestId;

      debugPrint('Request accepted successfully. Status: ${_activeJob?.status}');

      // Remove from incoming requests
      _incomingRequests.removeWhere((r) => r.id == request.id);
      
      // Stop listening for new requests while on a job
      _stopListeningForRequests();

      // Update provider availability to busy
      await _apiService.updateProviderAvailability(_currentProviderId!, false);
      _isAvailable = false;

      // Start polling to detect if customer cancels
      _startActiveJobPolling();

      return true;

    } catch (e) {
      debugPrint('Error accepting request: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Start polling for active job updates (to detect cancellation)
  void _startActiveJobPolling() {
    _activeJobPollingTimer?.cancel();
    // Poll every 3 seconds for faster cancellation detection
    _activeJobPollingTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _checkActiveJobStatus(),
    );
    // Check immediately
    _checkActiveJobStatus();
  }

  void _stopActiveJobPolling() {
    _activeJobPollingTimer?.cancel();
  }

  /// Check if the active job was cancelled by customer
  Future<void> _checkActiveJobStatus() async {
    if (_activeJobId == null) return;

    try {
      final updated = await _apiService.getRequestById(_activeJobId!);
      if (updated != null) {
        // Check if customer cancelled
        if (updated.status == RequestStatus.cancelled) {
          _jobWasCancelled = true;
          _cancellationMessage = 'Customer cancelled the request';
          _activeJob = updated;
          _stopActiveJobPolling();
          notifyListeners();
        } else {
          _activeJob = updated;
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Error checking active job status: $e');
    }
  }

  /// Clear cancellation notification
  void clearCancellation() {
    _jobWasCancelled = false;
    _cancellationMessage = null;
    notifyListeners();
  }


  /// Mark arrival at user location
  Future<void> markArrived() async {
    if (_activeJobId == null) return;

    try {
      _activeJob = await _apiService.updateRequestStatus(_activeJobId!, 'Arrived');
      notifyListeners();
    } catch (e) {
      debugPrint('Error marking arrived: $e');
    }
  }

  /// Start the towing job
  Future<void> startJob() async {
    if (_activeJobId == null) return;

    try {
      _activeJob = await _apiService.updateRequestStatus(_activeJobId!, 'InProgress');
      notifyListeners();
    } catch (e) {
      debugPrint('Error starting job: $e');
    }
  }

  /// Complete the job
  Future<void> completeJob() async {
    if (_activeJobId == null) return;

    try {
      _activeJob = await _apiService.updateRequestStatus(_activeJobId!, 'Completed');
      _stopActiveJobPolling();
      notifyListeners();
    } catch (e) {
      debugPrint('Error completing job: $e');
    }
  }

  /// Reset after job completion and update provider's location
  Future<void> resetJob({double? newLatitude, double? newLongitude}) async {
    _stopActiveJobPolling();
    _activeJob = null;
    _activeJobId = null;
    _jobWasCancelled = false;
    _cancellationMessage = null;
    notifyListeners();

    // Make provider available again
    if (_currentProviderId != null) {
      try {
        // Update location if new coordinates provided
        if (newLatitude != null && newLongitude != null) {
          await _apiService.updateProviderLocation(_currentProviderId!, newLatitude, newLongitude);
          // Update local provider model with new location
          if (_currentProvider != null) {
            _currentProvider = _currentProvider!.copyWith(
              currentLocation: LocationModel(
                latitude: newLatitude,
                longitude: newLongitude,
                timestamp: DateTime.now(),
              ),
            );
          }
        }

        await _apiService.updateProviderAvailability(_currentProviderId!, true);
        _isAvailable = true;
        _startListeningForRequests();
      } catch (e) {
        debugPrint('Error resetting job: $e');
      }
    }

    notifyListeners();
  }

  /// Handle when customer cancels while provider is on the way
  Future<void> handleCancelledJob() async {
    _stopActiveJobPolling();
    _activeJob = null;
    _activeJobId = null;
    _jobWasCancelled = false;
    _cancellationMessage = null;
    
    // Make provider available again
    if (_currentProviderId != null) {
      try {
        await _apiService.updateProviderAvailability(_currentProviderId!, true);
        _isAvailable = true;
        _startListeningForRequests();
      } catch (e) {
        debugPrint('Error handling cancelled job: $e');
      }
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _requestPollingTimer?.cancel();
    super.dispose();
  }
}
