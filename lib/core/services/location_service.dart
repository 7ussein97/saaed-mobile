import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../data/models/models.dart';
import '../../data/mock/mock_providers.dart';

/// Service for handling location operations.
/// 
/// Now uses real GPS location via the geolocator package.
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

  /// Check if location services are enabled and permissions granted
  Future<bool> _checkPermissions() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Check if location services are enabled
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('Location services are disabled.');
      return false;
    }

    // Check permission status
    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('Location permissions are denied');
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      debugPrint('Location permissions are permanently denied');
      return false;
    }

    return true;
  }

  @override
  Future<LocationModel> getCurrentLocation() async {
    try {
      final hasPermission = await _checkPermissions();
      if (!hasPermission) {
        debugPrint('No location permission, using default location');
        return MockProviders.defaultUserLocation;
      }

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
    } catch (e) {
      debugPrint('Error getting location: $e');
      // Fallback to default location
      return MockProviders.defaultUserLocation;
    }
  }

  @override
  Stream<LocationModel> watchLocation() {
    _startLocationUpdates();
    return _locationController.stream;
  }

  void _startLocationUpdates() async {
    final hasPermission = await _checkPermissions();
    if (!hasPermission) {
      debugPrint('No permission for location updates');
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
    return await _checkPermissions();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _locationController.close();
  }
}

/// Mock implementation for testing/development.
class MockLocationService implements ILocationService {
  StreamController<LocationModel>? _locationController;
  Timer? _locationTimer;
  LocationModel _currentLocation = MockProviders.defaultUserLocation;

  @override
  Future<LocationModel> getCurrentLocation() async {
    await Future.delayed(const Duration(milliseconds: 500));
    return _currentLocation;
  }

  @override
  Stream<LocationModel> watchLocation() {
    _locationController?.close();
    _locationController = StreamController<LocationModel>.broadcast();
    
    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _locationController?.add(_currentLocation);
    });

    return _locationController!.stream;
  }

  @override
  Future<bool> requestPermission() async {
    await Future.delayed(const Duration(milliseconds: 300));
    return true;
  }

  void setMockLocation(LocationModel location) {
    _currentLocation = location;
    _locationController?.add(_currentLocation);
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _locationController?.close();
  }
}

/// Service for simulating provider movement toward user.
class ProviderMovementSimulator {
  Timer? _movementTimer;
  final void Function(LocationModel)? onLocationUpdate;
  final void Function()? onArrived;

  ProviderMovementSimulator({
    this.onLocationUpdate,
    this.onArrived,
  });

  /// Start simulating movement from provider location to user location
  void startSimulation({
    required LocationModel providerStart,
    required LocationModel userLocation,
    int updateIntervalMs = 2000,
    double speedKmPerHour = 40.0,
  }) {
    _movementTimer?.cancel();

    final Distance distance = Distance();
    LatLng currentPos = providerStart.toLatLng();
    final LatLng targetPos = userLocation.toLatLng();

    final double distancePerUpdateKm = 
        (speedKmPerHour / 3600) * (updateIntervalMs / 1000);

    _movementTimer = Timer.periodic(
      Duration(milliseconds: updateIntervalMs),
      (timer) {
        final double remainingDistance = distance.as(
          LengthUnit.Kilometer,
          currentPos,
          targetPos,
        );

        if (remainingDistance < 0.1) {
          timer.cancel();
          onLocationUpdate?.call(userLocation);
          onArrived?.call();
          return;
        }

        final double bearing = distance.bearing(currentPos, targetPos);
        currentPos = distance.offset(
          currentPos,
          distancePerUpdateKm * 1000,
          bearing,
        );

        final random = Random();
        final jitteredPos = LatLng(
          currentPos.latitude + (random.nextDouble() - 0.5) * 0.0002,
          currentPos.longitude + (random.nextDouble() - 0.5) * 0.0002,
        );

        final newLocation = LocationModel(
          latitude: jitteredPos.latitude,
          longitude: jitteredPos.longitude,
          timestamp: DateTime.now(),
        );

        currentPos = jitteredPos;
        onLocationUpdate?.call(newLocation);
      },
    );
  }

  void stopSimulation() {
    _movementTimer?.cancel();
  }

  void dispose() {
    stopSimulation();
  }
}
