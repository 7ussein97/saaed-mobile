import 'package:flutter/foundation.dart';
import '../../data/models/models.dart';
import '../../core/services/services.dart';

/// Global application state manager.
/// 
/// Now connects to the real ASP.NET backend API.
class AppState extends ChangeNotifier {
  final RealLocationService _locationService;
  final ApiService _apiService;

  AppState({
    RealLocationService? locationService,
    ApiService? apiService,
  })  : _locationService = locationService ?? RealLocationService(),
        _apiService = apiService ?? ApiService();

  // App mode
  bool _isProviderMode = false;
  bool get isProviderMode => _isProviderMode;

  // Current user location
  LocationModel? _currentLocation;
  LocationModel? get currentLocation => _currentLocation;

  // Loading state
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  // Location error
  String? _locationError;
  String? get locationError => _locationError;

  // API error
  String? _apiError;
  String? get apiError => _apiError;

  // Getters for services
  RealLocationService get locationService => _locationService;
  ApiService get apiService => _apiService;

  /// Initialize app state with real GPS location
  Future<void> initialize() async {
    _isLoading = true;
    _locationError = null;
    _apiError = null;
    notifyListeners();

    try {
      // Request location permission
      final hasPermission = await _locationService.requestPermission();
      
      if (!hasPermission) {
        _locationError = 'Location permission denied. Please enable in settings.';
        debugPrint('Location permission denied');
      }

      // Get current GPS location
      _currentLocation = await _locationService.getCurrentLocation();
      debugPrint('Got location: ${_currentLocation?.latitude}, ${_currentLocation?.longitude}');

      // Test API connection
      try {
        final providers = await _apiService.getAllProviders();
        debugPrint('API connected: ${providers.length} providers found');
      } catch (e) {
        _apiError = 'Cannot connect to backend. Check if server is running.';
        debugPrint('API Error: $e');
      }
      
    } catch (e) {
      debugPrint('Error initializing app state: $e');
      _locationError = 'Failed to get location: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Refresh current location
  Future<void> refreshLocation() async {
    try {
      _currentLocation = await _locationService.getCurrentLocation();
      _locationError = null;
      notifyListeners();
    } catch (e) {
      _locationError = 'Failed to refresh location';
      debugPrint('Error refreshing location: $e');
    }
  }

  /// Switch between user and provider mode
  void setProviderMode(bool isProvider) {
    _isProviderMode = isProvider;
    notifyListeners();
  }

  /// Update current location
  void updateLocation(LocationModel location) {
    _currentLocation = location;
    notifyListeners();
  }

  @override
  void dispose() {
    _locationService.dispose();
    _apiService.dispose();
    super.dispose();
  }
}
