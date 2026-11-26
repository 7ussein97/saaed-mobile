import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../../data/models/models.dart';

/// Service for communicating with the ASP.NET backend API.
class ApiService {
  /// Always a [_TimeoutClient], so every request this class makes is bounded
  /// whether or not the method that makes it remembers to say so.
  final http.Client _client;

  /// Bearer token for authenticated requests. Set by AuthService after login
  /// and cleared on logout. When present it is attached to every request.
  String? authToken;

  ApiService({http.Client? client})
      : _client = _TimeoutClient(client ?? http.Client());

  Map<String, String> get _headers {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (authToken != null && authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    return headers;
  }

  // ==================== HEALTH ====================

  /// Anonymous liveness probe (`GET /api/health`). Returns true when the
  /// backend is reachable and answers 200.
  Future<bool> health() async {
    try {
      final response = await _client
          .get(Uri.parse(ApiConstants.health))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('health check failed: $e');
      return false;
    }
  }

  // ==================== AUTH (OTP + JWT) ====================

  /// Request an OTP for [phoneNumber]. Returns the dev code (backend echoes it
  /// in development only) or null.
  Future<String?> sendOtp(String phoneNumber) async {
    final response = await _client.post(
      Uri.parse('${ApiConstants.baseUrl}/auth/send-otp'),
      headers: _headers,
      body: jsonEncode({'phoneNumber': phoneNumber}),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['devCode']?.toString();
    }
    throw ApiException.fromResponse('Failed to send OTP', response);
  }

  /// Verify the OTP. Returns: { verified, token?, phone, hasProviderProfile, provider? }.
  /// Every valid phone gets a token — the provider profile is optional.
  Future<Map<String, dynamic>> verifyOtp(String phoneNumber, String code) async {
    final response = await _client.post(
      Uri.parse('${ApiConstants.baseUrl}/auth/verify-otp'),
      headers: _headers,
      body: jsonEncode({'phoneNumber': phoneNumber, 'code': code}),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return {
        'verified': data['verified'] == true,
        'token': data['token'],
        'phone': data['phone'] ?? phoneNumber,
        'hasProviderProfile': data['hasProviderProfile'] == true,
        'provider': data['provider'] != null
            ? _providerFromJson(data['provider'])
            : null,
      };
    } else if (response.statusCode == 401) {
      return {'verified': false, 'hasProviderProfile': false};
    }
    throw ApiException.fromResponse('Failed to verify OTP', response);
  }

  /// Re-issue a fresh token to keep the session alive (sliding expiry).
  ///
  /// Returns the same shape as [getMe] plus a 'token' on success; returns null
  /// ONLY when the token is definitively invalid/expired (HTTP 401) so the
  /// caller can log out. **Throws** on a network error or any other status, so
  /// a transient offline launch does NOT log the user out.
  Future<Map<String, dynamic>?> refreshToken() async {
    final response = await _client.post(
      Uri.parse('${ApiConstants.baseUrl}/auth/refresh'),
      headers: _headers,
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['token'] != null) authToken = data['token'] as String;
      return {
        'token': data['token'],
        'phone': data['phone'],
        'hasProviderProfile': data['hasProviderProfile'] == true,
        'provider': data['provider'] != null
            ? _providerFromJson(data['provider'])
            : null,
      };
    }
    if (response.statusCode == 401) return null; // token invalid → log out
    throw ApiException.fromResponse('refresh failed', response); // transient
  }

  /// Validate the stored token. Returns { phone, hasProviderProfile, provider? }
  /// or null if the token is invalid/expired.
  Future<Map<String, dynamic>?> getMe() async {
    try {
      final response = await _client.get(
        Uri.parse('${ApiConstants.baseUrl}/auth/me'),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'phone': data['phone'],
          'hasProviderProfile': data['hasProviderProfile'] == true,
          'provider': data['provider'] != null
              ? _providerFromJson(data['provider'])
              : null,
        };
      }
      return null;
    } catch (e) {
      debugPrint('getMe error: $e');
      return null;
    }
  }

  /// The caller's full request history (any status), newest first. Paged.
  Future<List<TowRequestModel>> getMyRequestHistory({
    int skip = 0,
    int take = 50,
  }) async {
    try {
      final uri = Uri.parse(ApiConstants.requestsMineHistory).replace(
        queryParameters: {'skip': '$skip', 'take': '$take'},
      );
      final response = await _client.get(uri, headers: _headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => requestFromJson(json)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('getMyRequestHistory error: $e');
      return [];
    }
  }

  /// A provider's job history (any status), newest first. Paged.
  Future<List<TowRequestModel>> getProviderHistory(
    int providerId, {
    int skip = 0,
    int take = 50,
  }) async {
    try {
      final uri = Uri.parse(ApiConstants.providerHistory(providerId)).replace(
        queryParameters: {'skip': '$skip', 'take': '$take'},
      );
      final response = await _client.get(uri, headers: _headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => requestFromJson(json)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('getProviderHistory error: $e');
      return [];
    }
  }

  /// A provider's single in-progress job (for resuming after a force-quit), or
  /// null if they have none.
  Future<TowRequestModel?> getProviderActiveJob(int providerId) async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.providerActiveJob(providerId)),
        headers: _headers,
      );
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        return requestFromJson(jsonDecode(response.body));
      }
      return null; // 204 No Content
    } catch (e) {
      debugPrint('getProviderActiveJob error: $e');
      return null;
    }
  }

  /// The caller's most recent ACTIVE request, for resuming progress. Returns
  /// null when there is genuinely none (204/404), but **throws** on a network
  /// error so the caller can fall back to a locally-cached request when offline.
  Future<TowRequestModel?> getMyActiveRequest() async {
    final response = await _client.get(
      Uri.parse(ApiConstants.requestsMine),
      headers: _headers,
    );
    if (response.statusCode == 200 && response.body.isNotEmpty) {
      return requestFromJson(jsonDecode(response.body));
    }
    if (response.statusCode == 204 || response.statusCode == 404) return null;
    throw ApiException.fromResponse('getMyActiveRequest failed', response);
  }

  /// Submit an optional rating (1..5) once a service is complete.
  Future<void> rateRequest(int requestId, int rating, {String? comment}) async {
    final response = await _client.post(
      Uri.parse(ApiConstants.requestRate(requestId)),
      headers: _headers,
      body: jsonEncode({'rating': rating, 'comment': comment}),
    );
    if (response.statusCode != 200) {
      throw ApiException.fromResponse('Failed to submit rating', response);
    }
  }

  /// Provider rates the customer (1..5) once a service is complete.
  Future<bool> rateCustomer(int requestId, int rating, {String? comment}) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestRateCustomer(requestId)),
        headers: _headers,
        body: jsonEncode({'rating': rating, 'comment': comment}),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('rateCustomer error: $e');
      return false;
    }
  }

  // ==================== CHAT ====================

  /// Chat history for a request, ascending by sentAt.
  Future<List<ChatMessageModel>> getMessages(int requestId) async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.requestMessages(requestId)),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((json) => ChatMessageModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('getMessages error: $e');
      return [];
    }
  }

  /// Send a chat message on a request. Returns the saved message or null.
  Future<ChatMessageModel?> sendMessage(int requestId, String text) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestMessages(requestId)),
        headers: _headers,
        body: jsonEncode({'text': text}),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return ChatMessageModel.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      debugPrint('sendMessage error: $e');
      return null;
    }
  }

  /// Mark every message addressed to the caller on a request as read.
  /// Returns true when the backend accepted the call.
  Future<bool> markMessagesRead(int requestId) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestMessagesRead(requestId)),
        headers: _headers,
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('markMessagesRead error: $e');
      return false;
    }
  }

  /// Count of unread messages addressed to the caller on a request. Returns
  /// null when the count could not be read (any failure) so callers keep the
  /// badge they already have instead of wiping a real count on one bad poll.
  Future<int?> getUnreadCount(int requestId) async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.requestMessagesUnread(requestId)),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return (data['unread'] as num?)?.toInt() ?? 0;
      }
      debugPrint('getUnreadCount failed: ${response.statusCode}');
      return null;
    } catch (e) {
      debugPrint('getUnreadCount error: $e');
      return null;
    }
  }

  // ==================== PHOTO UPLOAD ====================

  /// Upload a photo of the vehicle for a request (multipart field "file").
  /// Takes raw bytes so it works on mobile, desktop, and web alike.
  /// Returns the stored photo URL ("/uploads/...") or null on failure.
  Future<String?> uploadRequestPhoto(int requestId, Uint8List bytes,
      {String? filename}) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConstants.requestPhoto(requestId)),
      );
      if (authToken != null && authToken!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $authToken';
      }
      // Backend only accepts .jpg/.jpeg/.png — fall back to a safe name when
      // the picked file has no usable extension (e.g. web camera captures).
      var name = (filename ?? '').toLowerCase();
      if (!name.endsWith('.jpg') &&
          !name.endsWith('.jpeg') &&
          !name.endsWith('.png')) {
        name = 'photo.jpg';
      }
      request.files
          .add(http.MultipartFile.fromBytes('file', bytes, filename: name));
      final streamed = await _client.send(request);
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data['photoUrl'] as String?;
      }
      debugPrint('uploadRequestPhoto failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('uploadRequestPhoto error: $e');
      return null;
    }
  }

  // ==================== PAYERS (INSURERS / AUTO CLUBS) ====================

  /// The canonical list of ACTIVE payers, for the customer's coverage picker
  /// and the provider's approved-insurers picker. Both sides pick from the same
  /// list so a covered request can be matched by id.
  Future<List<PayerModel>> getPayers() async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.payers),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((json) => PayerModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }
      debugPrint('getPayers failed: ${response.statusCode}');
      return [];
    } catch (e) {
      debugPrint('getPayers error: $e');
      return [];
    }
  }

  /// Ask for an insurer that is not on the list yet. The backend files it as an
  /// INACTIVE prospect — it never becomes selectable until the owner approves
  /// it — so this is only a demand signal. Returns true when it was recorded.
  Future<bool> requestPayer(String name) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.payerRequest),
        headers: _headers,
        body: jsonEncode({'name': name}),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('requestPayer error: $e');
      return false;
    }
  }

  // ==================== VEHICLES ====================

  /// The caller's saved cars (owner-scoped by the phone claim).
  Future<List<VehicleModel>> getVehicles() async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.vehicles),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((json) => VehicleModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }
      debugPrint('getVehicles failed: ${response.statusCode}');
      return [];
    } catch (e) {
      debugPrint('getVehicles error: $e');
      return [];
    }
  }

  /// Save a car. Setting [isDefault] clears the flag on the caller's others.
  /// Returns the stored vehicle or null on failure.
  Future<VehicleModel?> createVehicle({
    required String plateNumber,
    String? make,
    String? model,
    String? color,
    bool isDefault = false,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.vehicles),
        headers: _headers,
        body: jsonEncode({
          'plateNumber': plateNumber,
          'make': make,
          'model': model,
          'color': color,
          'isDefault': isDefault,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return VehicleModel.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
      debugPrint('createVehicle failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('createVehicle error: $e');
      return null;
    }
  }

  /// Update one of the caller's cars. Only non-null fields are sent.
  Future<VehicleModel?> updateVehicle(
    int id, {
    String? plateNumber,
    String? make,
    String? model,
    String? color,
    bool? isDefault,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (plateNumber != null) body['plateNumber'] = plateNumber;
      if (make != null) body['make'] = make;
      if (model != null) body['model'] = model;
      if (color != null) body['color'] = color;
      if (isDefault != null) body['isDefault'] = isDefault;

      final response = await _client.put(
        Uri.parse(ApiConstants.vehicleById(id)),
        headers: _headers,
        body: jsonEncode(body),
      );
      if (response.statusCode == 200) {
        return VehicleModel.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
      debugPrint('updateVehicle failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('updateVehicle error: $e');
      return null;
    }
  }

  /// Delete one of the caller's cars. Returns true when it is gone.
  Future<bool> deleteVehicle(int id) async {
    try {
      final response = await _client.delete(
        Uri.parse(ApiConstants.vehicleById(id)),
        headers: _headers,
      );
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('deleteVehicle error: $e');
      return false;
    }
  }

  // ==================== COVERAGE ====================

  /// The caller's coverage profiles, each with its payer and vehicle attached.
  Future<List<CoverageProfileModel>> getCoverage() async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.coverage),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((json) =>
                CoverageProfileModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }
      debugPrint('getCoverage failed: ${response.statusCode}');
      return [];
    } catch (e) {
      debugPrint('getCoverage error: $e');
      return [];
    }
  }

  /// Link a car to a payer. An empty [coveredServices] means the policy covers
  /// every service.
  ///
  /// **Throws** [ApiException] on failure so the caller can branch on
  /// `errorCode == 'payer_not_active'` (a prospect the owner has not approved
  /// yet) instead of guessing at a null.
  Future<CoverageProfileModel> createCoverage({
    required int payerId,
    required int vehicleId,
    String? policyNumber,
    DateTime? validUntil,
    Set<ServiceType>? coveredServices,
  }) async {
    final response = await _client.post(
      Uri.parse(ApiConstants.coverage),
      headers: _headers,
      body: jsonEncode({
        'payerId': payerId,
        'vehicleId': vehicleId,
        'policyNumber': policyNumber,
        'validUntil': validUntil?.toUtc().toIso8601String(),
        'coveredServices': ServiceType.encode(coveredServices ?? const {}),
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return CoverageProfileModel.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw ApiException.fromResponse('Failed to add coverage', response);
  }

  /// Remove one of the caller's coverage profiles. Returns true when it is gone.
  Future<bool> deleteCoverage(int id) async {
    try {
      final response = await _client.delete(
        Uri.parse(ApiConstants.coverageById(id)),
        headers: _headers,
      );
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('deleteCoverage error: $e');
      return false;
    }
  }

  // ==================== SERVICE PROVIDERS ====================

  /// Get available service providers
  Future<List<ServiceProviderModel>> getAvailableProviders() async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.providersAvailable),
        headers: _headers,
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => _providerFromJson(json)).toList();
      } else {
        throw ApiException.fromResponse('Failed to load available providers', response);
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

      final response = await _client.get(uri, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => _providerFromJson(json)).toList();
      } else {
        throw ApiException.fromResponse('Failed to find nearby providers', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get provider by ID
  Future<ServiceProviderModel?> getProviderById(int id) async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.providerById(id)),
        headers: _headers,
      );

      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw ApiException.fromResponse('Failed to get provider', response);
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
        headers: _headers,
      );

      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw ApiException.fromResponse('Failed to find provider', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// A provider's earnings/jobs statistics (own profile only).
  Future<ProviderStatsModel?> getProviderStats(int providerId) async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.providerStats(providerId)),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        return ProviderStatsModel.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      debugPrint('getProviderStats error: $e');
      return null;
    }
  }

  /// Update provider availability
  Future<ServiceProviderModel> updateProviderAvailability(int id, bool isAvailable) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.providerAvailability(id)),
        headers: _headers,
        body: jsonEncode({'isAvailable': isAvailable}),
      );

      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to update availability', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Update provider profile fields (radius, vehicle type, plate, name,
  /// offered services). All fields are optional — only the ones provided are
  /// persisted.
  Future<ServiceProviderModel> updateProviderProfile(
    int id, {
    double? serviceRadiusKm,
    String? vehicleType,
    String? vehiclePlate,
    String? name,
    List<String>? offeredServices,
    Set<int>? acceptedPayers,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (serviceRadiusKm != null) body['serviceRadiusKm'] = serviceRadiusKm;
      if (vehicleType != null) body['vehicleType'] = vehicleType;
      if (vehiclePlate != null) body['vehiclePlate'] = vehiclePlate;
      if (name != null) body['name'] = name;
      if (offeredServices != null) {
        body['offeredServices'] = offeredServices.join(',');
      }
      // An empty set is meaningful here: it takes the provider OUT of all
      // insurance work, so send it rather than skipping the field.
      if (acceptedPayers != null) {
        body['acceptedPayers'] = PayerModel.encodeIds(acceptedPayers);
      }

      final response = await _client.patch(
        Uri.parse(ApiConstants.providerProfile(id)),
        headers: _headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return _providerFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to update profile', response);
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
        headers: _headers,
        body: jsonEncode({'latitude': lat, 'longitude': lng}),
      );

      if (response.statusCode != 200) {
        throw ApiException.fromResponse('Failed to update location', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Register a new service provider. The backend takes the phone number from
  /// the JWT claim, so the caller must already be logged in.
  Future<ServiceProviderModel> createProvider({
    required String name,
    required String phoneNumber,
    required String vehicleType,
    required String vehiclePlate,
    required double latitude,
    required double longitude,
    double serviceRadiusKm = 20.0,
    List<String>? offeredServices,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.providers),
        headers: _headers,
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
          'offeredServices': (offeredServices ?? const []).join(','),
        }),
      );

      if (response.statusCode == 201) {
        // Backend returns { token, provider } so the new provider is logged in.
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final providerJson = data['provider'] ?? data;
        final result = _providerFromJson(providerJson);
        if (data['token'] != null) {
          authToken = data['token'] as String;
        }
        return result;
      } else {
        throw ApiException.fromResponse('Failed to register provider', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  // ==================== SERVICE REQUESTS ====================

  /// Create a new towing request. [dropoff] and [scheduledAt] are optional —
  /// a future [scheduledAt] books the request instead of dispatching it now.
  Future<TowRequestModel> createRequest({
    required double userLatitude,
    required double userLongitude,
    String? userAddress,
    String? vehicleDescription,
    String? problemDescription,
    String? requestedVehicleType,
    String? serviceType,
    LocationModel? dropoff,
    DateTime? scheduledAt,
    int? vehicleId,
    int? coverageProfileId,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requests),
        headers: _headers,
        body: jsonEncode({
          'userLatitude': userLatitude,
          'userLongitude': userLongitude,
          'userAddress': userAddress,
          'vehicleDescription': vehicleDescription,
          'problemDescription': problemDescription,
          'requestedVehicleType': requestedVehicleType,
          'serviceType': serviceType,
          'dropoffLatitude': dropoff?.latitude,
          'dropoffLongitude': dropoff?.longitude,
          'dropoffAddress': dropoff?.address,
          'scheduledAt': scheduledAt?.toUtc().toIso8601String(),
          'vehicleId': vehicleId,
          'coverageProfileId': coverageProfileId,
        }),
      )
          // Dispatch is the one call a stranded customer is staring at, so it
          // keeps a tight bound over headers AND body together rather than
          // leaning on the client-wide one alone.
          .timeout(const Duration(seconds: 20));

      // 201 = created; 200 = the caller already had an active request and the
      // server returned it instead of orphaning it (never lose a request).
      if (response.statusCode == 201 || response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to create request', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get request by ID
  Future<TowRequestModel?> getRequestById(int id) async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.requestById(id)),
        headers: _headers,
      );

      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw ApiException.fromResponse('Failed to get request', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Get pending requests for providers
  Future<List<TowRequestModel>> getPendingRequests() async {
    try {
      final response = await _client.get(
        Uri.parse(ApiConstants.requestsPending),
        headers: _headers,
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => requestFromJson(json)).toList();
      } else {
        throw ApiException.fromResponse('Failed to get pending requests', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Assign a provider to a request at the price they propose. The backend
  /// refuses the proposal with 400 `fare_required` outside 0.5..500.
  Future<TowRequestModel> assignProvider(
    int requestId,
    int providerId, {
    required double fare,
  }) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestAssign(requestId, providerId)),
        headers: _headers,
        body: jsonEncode({'fare': fare}),
      );

      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to assign provider', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Customer confirms the proposed provider (AwaitingCustomer → Accepted).
  Future<TowRequestModel> confirmProvider(int requestId) async {
    final response = await _client.post(
      Uri.parse(ApiConstants.requestConfirm(requestId)),
      headers: _headers,
    );
    if (response.statusCode == 200) {
      return requestFromJson(jsonDecode(response.body));
    }
    throw ApiException.fromResponse('Failed to confirm provider', response);
  }

  /// Customer declines the proposed provider (AwaitingCustomer → Searching).
  /// The request re-opens so another nearby provider can pick it up.
  Future<TowRequestModel> declineProvider(int requestId) async {
    final response = await _client.post(
      Uri.parse(ApiConstants.requestDecline(requestId)),
      headers: _headers,
    );
    if (response.statusCode == 200) {
      return requestFromJson(jsonDecode(response.body));
    }
    throw ApiException.fromResponse('Failed to decline provider', response);
  }

  /// Update request status
  Future<TowRequestModel> updateRequestStatus(int id, String status) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.requestStatus(id)),
        headers: _headers,
        body: jsonEncode({'status': status}),
      );

      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to update status', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Cancel a request
  Future<TowRequestModel> cancelRequest(int id) async {
    try {
      final response = await _client.delete(
        Uri.parse(ApiConstants.requestById(id)),
        headers: _headers,
      );

      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to cancel request', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  /// Assigned provider proposes/updates the estimated price for a request.
  /// Returns the updated request or null on failure.
  Future<TowRequestModel?> setRequestFare(int requestId, double amount) async {
    try {
      final response = await _client.patch(
        Uri.parse(ApiConstants.requestFare(requestId)),
        headers: _headers,
        body: jsonEncode({'amount': amount}),
      );
      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      }
      debugPrint('setRequestFare failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('setRequestFare error: $e');
      return null;
    }
  }

  /// Fill in the request details AFTER it was dispatched — the customer adds
  /// their vehicle, the problem and a drop-off while they wait. Only non-null
  /// fields are applied by the backend. Returns null on failure.
  Future<TowRequestModel?> updateRequestDetails(
    int requestId, {
    String? vehicleDescription,
    String? problemDescription,
    String? requestedVehicleType,
    LocationModel? dropoff,
  }) async {
    try {
      final response = await _client.patch(
        Uri.parse('${ApiConstants.requestById(requestId)}/details'),
        headers: _headers,
        body: jsonEncode({
          'vehicleDescription': vehicleDescription,
          'problemDescription': problemDescription,
          'requestedVehicleType': requestedVehicleType,
          'dropoffLatitude': dropoff?.latitude,
          'dropoffLongitude': dropoff?.longitude,
          'dropoffAddress': dropoff?.address,
        }),
      );
      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      }
      debugPrint(
          'updateRequestDetails failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('updateRequestDetails error: $e');
      return null;
    }
  }

  /// Widen a covered request to the NEAREST approved trucks, ignoring their
  /// declared service radius — the customer's explicit choice to wait longer
  /// rather than pay. Only valid while still searching on a covered request.
  /// Returns the updated request or null on failure.
  Future<TowRequestModel?> escalateRequest(int id) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestEscalate(id)),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      }
      debugPrint('escalateRequest failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('escalateRequest error: $e');
      return null;
    }
  }

  /// Give up on the insurance and turn the request into an ordinary paid one,
  /// re-opening it to every provider. Returns the updated request or null.
  Future<TowRequestModel?> dropCoverage(int id) async {
    try {
      final response = await _client.post(
        Uri.parse(ApiConstants.requestDropCoverage(id)),
        headers: _headers,
      );
      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      }
      debugPrint('dropCoverage failed: ${response.statusCode} ${response.body}');
      return null;
    } catch (e) {
      debugPrint('dropCoverage error: $e');
      return null;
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
        headers: _headers,
        body: jsonEncode({'latitude': lat, 'longitude': lng}),
      );

      if (response.statusCode == 200) {
        return requestFromJson(jsonDecode(response.body));
      } else {
        throw ApiException.fromResponse('Failed to update provider location', response);
      }
    } catch (e) {
      debugPrint('API Error: $e');
      rethrow;
    }
  }

  // ==================== HELPERS ====================

  static ServiceProviderModel _providerFromJson(Map<String, dynamic> json) {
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
      isVerified: json['isVerified'] ?? false,
      offeredServices: ServiceType.decode(json['offeredServices'] as String?),
      acceptedPayers: PayerModel.decodeIds(json['acceptedPayers'] as String?),
    );
  }

  static VehicleType _parseVehicleType(String? type) {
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

  /// Map a backend/SignalR request payload (camelCase) to the model. Public
  /// and static so realtime handlers can apply hub event payloads directly
  /// without a refetch.
  static TowRequestModel requestFromJson(Map<String, dynamic> json) {
    ServiceProviderModel? provider;

    // The LIVE tow-truck position lives on the request (providerLatitude/Longitude),
    // updated every 5s by the driver's app. Prefer it over the provider's
    // static profile row so the customer sees real movement.
    final liveLat = json['providerLatitude'];
    final liveLng = json['providerLongitude'];

    if (json['assignedProvider'] != null) {
      provider = _providerFromJson(json['assignedProvider']);
      if (liveLat != null && liveLng != null) {
        provider = provider.copyWith(
          currentLocation: LocationModel(
            latitude: liveLat.toDouble(),
            longitude: liveLng.toDouble(),
            timestamp: DateTime.now(),
          ),
        );
      }
    } else if (json['assignedProviderId'] != null && liveLat != null) {
      // Minimal provider info from request
      provider = ServiceProviderModel(
        id: json['assignedProviderId'].toString(),
        name: 'Provider',
        phoneNumber: '',
        vehicleType: VehicleType.flatbed,
        vehiclePlate: '',
        currentLocation: LocationModel(
          latitude: (liveLat ?? 0).toDouble(),
          longitude: (liveLng ?? 0).toDouble(),
          timestamp: DateTime.now(),
        ),
        isAvailable: false,
      );
    }

    LocationModel? dropoff;
    if (json['dropoffLatitude'] != null && json['dropoffLongitude'] != null) {
      dropoff = LocationModel(
        latitude: (json['dropoffLatitude'] as num).toDouble(),
        longitude: (json['dropoffLongitude'] as num).toDouble(),
        address: json['dropoffAddress'] as String?,
        timestamp: DateTime.now(),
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
      dropoffLocation: dropoff,
      vehicleDescription: json['vehicleDescription'],
      problemDescription: json['problemDescription'],
      serviceType: ServiceType.fromApi(json['serviceType'] as String?),
      status: _parseRequestStatus(json['status']),
      assignedProvider: provider,
      createdAt: _parseUtc(json['createdAt']) ?? DateTime.now(),
      acceptedAt: _parseUtc(json['acceptedAt']),
      completedAt: _parseUtc(json['completedAt']),
      scheduledAt: _parseUtc(json['scheduledAt']),
      estimatedArrivalMinutes: json['estimatedArrivalMinutes']?.toDouble(),
      estimatedFare: (json['estimatedFare'] as num?)?.toDouble(),
      finalFare: (json['finalFare'] as num?)?.toDouble(),
      photoUrl: json['photoUrl'] as String?,
      customerRating: (json['customerRating'] as num?)?.toInt(),
      payerId: (json['payerId'] as num?)?.toInt(),
      payerName: json['payerName'] as String?,
      policyNumber: json['policyNumber'] as String?,
      isEscalated: json['isEscalated'] == true,
    );
  }

  /// The backend stores UTC but serializes it without a 'Z' (Kind=Unspecified),
  /// which `DateTime.parse` would misread as local time. Append 'Z' when there's
  /// no timezone designator so timestamps are correct after `.toLocal()`.
  static DateTime? _parseUtc(dynamic value) {
    if (value == null) return null;
    final s = value.toString();
    if (s.isEmpty) return null;
    final hasZone = RegExp(r'([zZ]|[+-]\d\d:?\d\d)$').hasMatch(s);
    return DateTime.parse(hasZone ? s : '${s}Z');
  }

  static RequestStatus _parseRequestStatus(String? status) {
    switch (status) {
      case 'Scheduled':
        return RequestStatus.scheduled;
      case 'Searching':
        return RequestStatus.searching;
      case 'Pending':
        return RequestStatus.pending;
      case 'AwaitingCustomer':
        return RequestStatus.awaitingCustomer;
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

/// Wraps the real [http.Client] so EVERY request is bounded, including ones
/// written later: nothing in [ApiService] can reach the network without
/// passing through [send]. Without a bound, a half-open socket on any route —
/// dispatch, nearby providers, a background poll — leaves its caller awaiting
/// forever and the screen stuck on whatever spinner it put up, which is how a
/// stranded customer ends up unable to ask for help.
class _TimeoutClient extends http.BaseClient {
  _TimeoutClient(this._inner);

  /// Long enough for a slow mobile link out in the interior, short enough that
  /// a failure comes back as something the screen can offer a retry for.
  static const Duration _standard = Duration(seconds: 20);

  /// Photo uploads push megabytes over that same link, so they get more room.
  static const Duration _upload = Duration(seconds: 60);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final limit = request is http.MultipartRequest ? _upload : _standard;
    final label = '${request.method} ${request.url.path}';
    final response = await _inner
        .send(request)
        .timeout(limit, onTimeout: () => throw TimeoutException(label, limit));
    // `send` resolves as soon as the headers land — the body is read by the
    // caller afterwards, so it needs a bound of its own or a transfer that
    // stalls mid-body still hangs.
    return http.StreamedResponse(
      response.stream.timeout(limit, onTimeout: (sink) {
        sink.addError(TimeoutException(label, limit));
        sink.close();
      }),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}

class ApiException implements Exception {
  final String message;

  /// HTTP status of the failed response, when the failure came from one.
  final int? statusCode;

  /// The backend's machine-readable code (the JSON body's "error" field, e.g.
  /// 'fare_required'), when the body carried one. Null for transport failures
  /// and plain-text bodies.
  final String? errorCode;

  ApiException(this.message, {this.statusCode, this.errorCode});

  /// Wrap a non-success response, keeping the body in the message (as the
  /// request/assign calls have always done) and lifting its "error" code out.
  factory ApiException.fromResponse(String message, http.Response response) {
    return ApiException(
      '$message: ${response.body}',
      statusCode: response.statusCode,
      errorCode: _errorCodeOf(response.body),
    );
  }

  static String? _errorCodeOf(String body) {
    if (body.isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] != null) {
        return decoded['error'].toString();
      }
    } catch (_) {/* non-JSON body — no code to lift */}
    return null;
  }

  @override
  String toString() => 'ApiException: $message';
}
