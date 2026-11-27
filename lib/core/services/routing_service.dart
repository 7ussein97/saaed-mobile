import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../constants/app_constants.dart';

/// Service for getting navigation routes using OSRM (Open Source Routing Machine).
/// This is a free routing service that works with OpenStreetMap.
class RoutingService {
  // Override with a self-hosted OSRM instance:
  //   flutter run --dart-define=ROUTING_BASE_URL=https://osrm.example.com/route/v1/driving
  static const String _baseUrl = String.fromEnvironment(
    'ROUTING_BASE_URL',
    defaultValue: 'https://router.project-osrm.org/route/v1/driving',
  );

  /// The OSRM demo server's usage policy, like the OpenStreetMap tile servers',
  /// expects a User-Agent that identifies the calling application.
  static const Map<String, String> _headers = {
    'User-Agent':
        '${AppConstants.appName}/1.0 (${AppConstants.packageIdentifier})',
  };

  /// A stalled route fetch would leave the map's in-flight guard set forever,
  /// so the polyline and ETA never arrive and nothing retries them.
  static const Duration _timeout = Duration(seconds: 15);

  /// Get route between two points
  /// Returns a list of LatLng points that form the route
  static Future<RouteResult?> getRoute({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) async {
    try {
      // OSRM expects coordinates as lng,lat (not lat,lng)
      final url = '$_baseUrl/$startLng,$startLat;$endLng,$endLat'
          '?overview=full&geometries=geojson&steps=true';

      final response =
          await http.get(Uri.parse(url), headers: _headers).timeout(_timeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        if (data['code'] == 'Ok' && data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final geometry = route['geometry'];
          final coordinates = geometry['coordinates'] as List;
          
          // Convert coordinates to LatLng list
          // OSRM returns [lng, lat], we need LatLng(lat, lng)
          final points = coordinates.map<LatLng>((coord) {
            return LatLng(coord[1].toDouble(), coord[0].toDouble());
          }).toList();

          // Get duration and distance
          final duration = route['duration']?.toDouble() ?? 0; // in seconds
          final distance = route['distance']?.toDouble() ?? 0; // in meters

          return RouteResult(
            points: points,
            durationSeconds: duration,
            distanceMeters: distance,
          );
        }
      }
      
      // Never log the URL or the exception itself — both carry the customer's
      // live coordinates, and debugPrint still runs in a release build.
      if (kDebugMode) {
        debugPrint('Route request failed: HTTP ${response.statusCode}');
      }
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Route request failed: ${e.runtimeType}');
      }
      return null;
    }
  }
}

/// Result of a route calculation
class RouteResult {
  final List<LatLng> points;
  final double durationSeconds;
  final double distanceMeters;

  RouteResult({
    required this.points,
    required this.durationSeconds,
    required this.distanceMeters,
  });

  /// Get duration in minutes
  double get durationMinutes => durationSeconds / 60;

  /// Get distance in kilometers
  double get distanceKm => distanceMeters / 1000;

  /// Get formatted duration string
  String get formattedDuration {
    final minutes = durationMinutes.round();
    if (minutes < 60) {
      return '$minutes min';
    } else {
      final hours = minutes ~/ 60;
      final remainingMinutes = minutes % 60;
      return '$hours h $remainingMinutes min';
    }
  }

  /// Get formatted distance string
  String get formattedDistance {
    if (distanceKm < 1) {
      return '${distanceMeters.round()} m';
    } else {
      return '${distanceKm.toStringAsFixed(1)} km';
    }
  }
}
