import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../../data/models/models.dart';

/// Service for communicating with the ASP.NET backend API.
class ApiService {
  final http.Client _client;
  
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  // ==================== SERVICE PROVIDERS ====================

  /// Get all service providers
  Future<List<ServiceProviderModel>> getAllProviders() async {
    try {
      final response = await _client.get(Uri.parse(ApiConstants.providers));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => _providerFromJson(json)).toList();
      } else {
        throw ApiException('Failed to load providers: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get available service providers
  Future<List<ServiceProviderModel>> getAvailableProviders() async {
    try {
      final response = await _client.get(Uri.parse(ApiConstants.providersAvailable));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => _providerFromJson(json)).toList();
      } else {
        throw ApiException('Failed to load available providers');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Find providers near a location
  Future<List<ServiceProviderModel>> findNearbyProviders({
    required double latitude,
    required double longitude,
    double radiusKm = 50.0,
  }) async {
    try {
      final uri = Uri.parse(ApiConstants.providersNearby).replace(
        queryParameters: {
          'lat': latitude.toString(),
          'lng': longitude.toString(),
          'radiusKm': radiusKm.toString(),
        },
      );
      
      final response = await _client.get(uri);
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => _providerFromJson(json)).toList();
      } else {
        throw ApiException('Failed to find nearby providers');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get provider by ID
  Future<ServiceProviderModel?> getProviderById(int id) async {
    try {
      final response = await _client.get(Uri.parse(ApiConstants.providerById(id)));
      
      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw ApiException('Failed to get provider');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get provider by phone number (for login)
  Future<ServiceProviderModel?> getProviderByPhone(String phoneNumber) async {
    try {
      final encodedPhone = Uri.encodeComponent(phoneNumber);
      final response = await _client.get(
        Uri.parse(ApiConstants.providerByPhone(encodedPhone)),
      );
      
      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw ApiException('Failed to find provider');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Update provider availability
  Future<ServiceProviderModel> updateProviderAvailability(int id, bool isAvailable) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.providerAvailability(id)),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'isAvailable': isAvailable}),
      );
      
      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to update availability');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Update provider location
  Future<void> updateProviderLocation(int id, double lat, double lng) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.providerLocation(id)),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'latitude': lat, 'longitude': lng}),
      );
      
      if (response.statusCode != 200) {
        throw ApiException('Failed to update location');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Register a new service provider
  Future<ServiceProviderModel> createProvider({
    required String name,
    required String phoneNumber,
    required String vehicleType,
    required String vehiclePlate,
    required double latitude,
    required double longitude,
    double serviceRadiusKm = 20.0,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.providers),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'phoneNumber': phoneNumber,
          'vehicleType': vehicleType,
          'vehiclePlate': vehiclePlate,
          'latitude': latitude,
          'longitude': longitude,
          'serviceRadiusKm': serviceRadiusKm,
          'isAvailable': false,
          'rating': 5.0,
          'completedJobs': 0,
        }),
      );
      
      if (response.statusCode == 201) {
        return _providerFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to register provider: ${response.body}');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  // ==================== SERVICE REQUESTS ====================

  /// Create a new towing request
  Future<TowRequestModel> createRequest({
    required double userLatitude,
    required double userLongitude,
    String? userAddress,
    String? vehicleDescription,
    String? problemDescription,
    String? requestedVehicleType,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requests),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userLatitude': userLatitude,
          'userLongitude': userLongitude,
          'userAddress': userAddress,
          'vehicleDescription': vehicleDescription,
          'problemDescription': problemDescription,
          'requestedVehicleType': requestedVehicleType,
        }),
      );
      
      if (response.statusCode == 201) {
        return _requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to create request: ${response.body}');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get request by ID
  Future<TowRequestModel?> getRequestById(int id) async {
    try {
      final response = await _client.get(Uri.parse(ApiConstants.requestById(id)));
      
      if (response.statusCode == 200) {
        return _requestFromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw ApiException('Failed to get request');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get pending requests for providers
  Future<List<TowRequestModel>> getPendingRequests() async {
    try {
      final response = await _client.get(Uri.parse(ApiConstants.requestsPending));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => _requestFromJson(json)).toList();
      } else {
        throw ApiException('Failed to get pending requests');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Assign a provider to a request
  Future<TowRequestModel> assignProvider(int requestId, int providerId) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestAssign(requestId, providerId)),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        return _requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to assign provider: ${response.body}');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Update request status
  Future<TowRequestModel> updateRequestStatus(int id, String status) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.requestStatus(id)),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'status': status}),
      );
      
      if (response.statusCode == 200) {
        return _requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to update status');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Cancel a request
  Future<TowRequestModel> cancelRequest(int id) async {
    try {
      final response = await _client.delete(Uri.parse(ApiConstants.requestById(id)));
      
      if (response.statusCode == 200) {
        return _requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to cancel request');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Update provider location during active request
  Future<TowRequestModel> updateProviderLocationInRequest(
    int requestId, 
    double lat, 
    double lng,
  ) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.requestProviderLocation(requestId)),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'latitude': lat, 'longitude': lng}),
      );
      
      if (response.statusCode == 200) {
        return _requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException('Failed to update provider location');
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  // ==================== HELPERS ====================

  ServiceProviderModel _providerFromJson(Map<String, dynamic> json) {
    return ServiceProviderModel(
      id: json['id'].toString(),
      name: json['name'] ?? '',
      phoneNumber: json['phoneNumber'] ?? '',
      vehicleType: _parseVehicleType(json['vehicleType']),
      vehiclePlate: json['vehiclePlate'] ?? '',
      currentLocation: LocationModel(
        latitude: (json['latitude'] ?? 0).toDouble(),
        longitude: (json['longitude'] ?? 0).toDouble(),
        timestamp: DateTime.now(),
      ),
      isAvailable: json['isAvailable'] ?? false,
      serviceRadiusKm: (json['serviceRadiusKm'] ?? 20).toDouble(),
      rating: (json['rating'] ?? 5.0).toDouble(),
      completedJobs: json['completedJobs'] ?? 0,
    );
  }

  VehicleType _parseVehicleType(String? type) {
    switch (type?.toLowerCase()) {
      case 'flatbed':
        return VehicleType.flatbed;
      case 'towtruck':
        return VehicleType.towTruck;
      case 'crane':
        return VehicleType.crane;
      case 'recovery':
        return VehicleType.recovery;
      default:
        return VehicleType.flatbed;
    }
  }

  TowRequestModel _requestFromJson(Map<String, dynamic> json) {
    ServiceProviderModel? provider;
    if (json['assignedProvider'] != null) {
      provider = _providerFromJson(json['assignedProvider']);
    } else if (json['assignedProviderId'] != null && 
               json['providerLatitude'] != null) {
      // Minimal provider info from request
      provider = ServiceProviderModel(
        id: json['assignedProviderId'].toString(),
        name: 'Provider',
        phoneNumber: '',
        vehicleType: VehicleType.flatbed,
        vehiclePlate: '',
        currentLocation: LocationModel(
          latitude: (json['providerLatitude'] ?? 0).toDouble(),
          longitude: (json['providerLongitude'] ?? 0).toDouble(),
          timestamp: DateTime.now(),
        ),
        isAvailable: false,
      );
    }

    return TowRequestModel(
      id: json['id'].toString(),
      pickupLocation: LocationModel(
        latitude: (json['userLatitude'] ?? 0).toDouble(),
        longitude: (json['userLongitude'] ?? 0).toDouble(),
        address: json['userAddress'],
        timestamp: DateTime.now(),
      ),
      vehicleDescription: json['vehicleDescription'],
      problemDescription: json['problemDescription'],
      status: _parseRequestStatus(json['status']),
      assignedProvider: provider,
      createdAt: json['createdAt'] != null 
          ? DateTime.parse(json['createdAt']) 
          : DateTime.now(),
      acceptedAt: json['acceptedAt'] != null 
          ? DateTime.parse(json['acceptedAt']) 
          : null,
      completedAt: json['completedAt'] != null 
          ? DateTime.parse(json['completedAt']) 
          : null,
      estimatedArrivalMinutes: json['estimatedArrivalMinutes']?.toDouble(),
    );
  }

  RequestStatus _parseRequestStatus(String? status) {
    switch (status) {
      case 'Searching':
        return RequestStatus.searching;
      case 'Pending':
        return RequestStatus.pending;
      case 'Accepted':
        return RequestStatus.accepted;
      case 'Arrived':
        return RequestStatus.arrived;
      case 'InProgress':
        return RequestStatus.inProgress;
      case 'Completed':
        return RequestStatus.completed;
      case 'Cancelled':
        return RequestStatus.cancelled;
      default:
        return RequestStatus.searching;
    }
  }

  void dispose() {
    _client.close();
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => 'ApiException: $message';
}
