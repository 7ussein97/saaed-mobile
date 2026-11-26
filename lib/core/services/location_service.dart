import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../data/models/models.dart';

/// Thrown when a GPS fix cannot be obtained. [permissionDenied] distinguishes
/// a denied/disabled permission from a transient GPS failure so the UI can
/// offer "open settings" vs "retry".
class LocationServiceException implements Exception {
  final String message;
  final bool permissionDenied;
  final bool serviceDisabled;

  LocationServiceException(
    this.message, {
    this.permissionDenied = false,
    this.serviceDisabled = false,
  });

  @override
  String toString() => 'LocationServiceException: $message';
}

/// Service for handling location operations via real GPS.
abstract class ILocationService {
  Future<LocationModel> getCurrentLocation();
  Stream<LocationModel> watchLocation();
  Future<bool> requestPermission();
  void dispose();
}

/// Real implementation using GPS via Geolocator package.
class RealLocationService implements ILocationService {
  StreamSubscription<Position>? _positionSubscription;
  final StreamController<LocationModel> _locationController =
      StreamController<LocationModel>.broadcast();

  /// Check if location services are enabled and permissions granted.
  /// Throws [LocationServiceException] when they are not.
  Future<void> _ensurePermissions() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw LocationServiceException(
        'Location services are disabled.',
        serviceDisabled: true,
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw LocationServiceException(
          'Location permission denied.',
          permissionDenied: true,
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw LocationServiceException(
        'Location permission permanently denied.',
        permissionDenied: true,
      );
    }
  }

  /// Get the current GPS fix. Throws [LocationServiceException] when no fix is
  /// available (permission denied, services off, timeout) — callers decide how
  /// to surface it; there is no silent fallback position.
  @override
  Future<LocationModel> getCurrentLocation() async {
    await _ensurePermissions();

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      return LocationModel(
        latitude: position.latitude,
        longitude: position.longitude,
        timestamp: DateTime.now(),
      );
    } on LocationServiceException {
      rethrow;
    } catch (e) {
      debugPrint('Error getting location: $e');
      throw LocationServiceException('Failed to get GPS fix: $e');
    }
  }

  @override
  Stream<LocationModel> watchLocation() {
    _startLocationUpdates();
    return _locationController.stream;
  }

  void _startLocationUpdates() async {
    try {
      await _ensurePermissions();
    } catch (e) {
      debugPrint('No permission for location updates: $e');
      return;
    }

    // Cancel any existing subscription
    await _positionSubscription?.cancel();

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10, // Update every 10 meters
    );

    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) {
        final location = LocationModel(
          latitude: position.latitude,
          longitude: position.longitude,
          timestamp: DateTime.now(),
        );
        _locationController.add(location);
      },
      onError: (error) {
        debugPrint('Location stream error: $error');
      },
    );
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await _ensurePermissions();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _locationController.close();
  }
}
