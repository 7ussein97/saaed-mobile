import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../data/models/models.dart';
import '../../core/services/services.dart';

/// Global application state manager.
///
/// Connects to the real ASP.NET backend API and owns the user's GPS fix.
class AppState extends ChangeNotifier {
  final RealLocationService _locationService;
  final ApiService _apiService;

  AppState({
    RealLocationService? locationService,
    ApiService? apiService,
  })  : _locationService = locationService ?? RealLocationService(),
        _apiService = apiService ?? ApiService();

  // Current user location — null until a real GPS fix is obtained. Use
  // AppConstants.defaultLocation only as a map-center default, never as a
  // fake user position.
  LocationModel? _currentLocation;
  LocationModel? get currentLocation => _currentLocation;

  // Loading state
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  // Location errors — surfaced so the UI can offer "open settings" / "retry".
  bool _locationPermissionDenied = false;
  bool get locationPermissionDenied => _locationPermissionDenied;

  String? _lastLocationError;
  String? get lastLocationError => _lastLocationError;

  // API error
  String? _apiError;
  String? get apiError => _apiError;

  // Getters for services
  RealLocationService get locationService => _locationService;
  ApiService get apiService => _apiService;

  /// Initialize app state: get a real GPS fix and check backend health.
  Future<void> initialize() async {
    _isLoading = true;
    _lastLocationError = null;
    _apiError = null;
    notifyListeners();

    try {
      await _fetchLocation();

      final healthy = await _apiService.health();
      if (!healthy) {
        _apiError = 'Cannot connect to backend. Check if server is running.';
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _fetchLocation() async {
    try {
      _currentLocation = await _locationService.getCurrentLocation();
      _locationPermissionDenied = false;
      _lastLocationError = null;
      debugPrint(
          'Got location: ${_currentLocation?.latitude}, ${_currentLocation?.longitude}');
    } on LocationServiceException catch (e) {
      _locationPermissionDenied = e.permissionDenied || e.serviceDisabled;
      _lastLocationError = e.message;
      debugPrint('Location unavailable: ${e.message}');
    } catch (e) {
      _lastLocationError = 'Failed to get location: $e';
      debugPrint('Error getting location: $e');
    }
  }

  /// Re-attempt getting a GPS fix (e.g. after the user granted permission).
  Future<void> retryLocation() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _fetchLocation();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Refresh current location
  Future<void> refreshLocation() async {
    await _fetchLocation();
    notifyListeners();
  }

  /// Open the OS settings so the user can enable location services or grant
  /// the app permission.
  Future<void> openLocationSettings() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        await Geolocator.openLocationSettings();
      } else {
        await Geolocator.openAppSettings();
      }
    } catch (e) {
      debugPrint('openLocationSettings error: $e');
    }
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
