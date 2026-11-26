/// API configuration constants.
///
/// Update baseUrl to match your backend server address.
class ApiConstants {
  ApiConstants._();

  // For Android emulator, use 10.0.2.2 to access localhost
  // For physical device, use your computer's IP address
  // For web, use localhost

  // Production override — pass at build/run time, e.g.:
  //   flutter run --dart-define=API_BASE_URL=https://api.saaed.om/api
  //   flutter build apk --dart-define=API_BASE_URL=https://api.saaed.om/api
  // App stores require HTTPS (iOS ATS / Android cleartext is blocked by default),
  // so a real release MUST set this to an https:// URL.
  static const String _override =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  // Local dev fallback (Android emulator: use 10.0.2.2).
  static const String _computerIp = 'localhost';
  static const int _port = 5268;

  // Base URL for the API
  static String get baseUrl =>
      _override.isNotEmpty ? _override : 'http://$_computerIp:$_port/api';

  /// Server origin without the '/api' suffix — for static assets like
  /// uploaded photos ("/uploads/...") and the SignalR hub.
  static String get serverRoot =>
      baseUrl.endsWith('/api') ? baseUrl.substring(0, baseUrl.length - 4) : baseUrl;

  // Endpoints
  static String get health => '$baseUrl/health';

  static String get providers => '$baseUrl/ServiceProviders';
  static String get providersNearby => '$baseUrl/ServiceProviders/nearby';
  static String get providersAvailable => '$baseUrl/ServiceProviders/available';
  static String providerById(int id) => '$baseUrl/ServiceProviders/$id';
  static String providerByPhone(String phone) => '$baseUrl/ServiceProviders/phone/$phone';
  static String providerAvailability(int id) => '$baseUrl/ServiceProviders/$id/availability';
  static String providerLocation(int id) => '$baseUrl/ServiceProviders/$id/location';
  static String providerProfile(int id) => '$baseUrl/ServiceProviders/$id/profile';
  static String providerStats(int id) => '$baseUrl/ServiceProviders/$id/stats';

  static String get requests => '$baseUrl/ServiceRequests';
  static String get requestsPending => '$baseUrl/ServiceRequests/pending';
  static String get requestsMine => '$baseUrl/ServiceRequests/mine';
  static String get requestsMineHistory => '$baseUrl/ServiceRequests/mine/history';
  static String providerHistory(int providerId) =>
      '$baseUrl/ServiceRequests/provider/$providerId';
  static String providerActiveJob(int providerId) =>
      '$baseUrl/ServiceRequests/provider/$providerId/active';
  static String requestById(int id) => '$baseUrl/ServiceRequests/$id';
  static String requestAssign(int requestId, int providerId) =>
      '$baseUrl/ServiceRequests/$requestId/assign/$providerId';
  static String requestConfirm(int id) => '$baseUrl/ServiceRequests/$id/confirm';
  static String requestDecline(int id) => '$baseUrl/ServiceRequests/$id/decline';
  static String requestStatus(int id) => '$baseUrl/ServiceRequests/$id/status';
  static String requestProviderLocation(int id) => '$baseUrl/ServiceRequests/$id/provider-location';
  static String requestRate(int id) => '$baseUrl/ServiceRequests/$id/rate';
  static String requestRateCustomer(int id) => '$baseUrl/ServiceRequests/$id/rate-customer';
  static String requestMessages(int id) => '$baseUrl/ServiceRequests/$id/messages';
  static String requestMessagesRead(int id) => '$baseUrl/ServiceRequests/$id/messages/read';
  static String requestMessagesUnread(int id) => '$baseUrl/ServiceRequests/$id/messages/unread';
  static String requestFare(int id) => '$baseUrl/ServiceRequests/$id/fare';
  static String requestPhoto(int id) => '$baseUrl/ServiceRequests/$id/photo';
  static String requestEscalate(int id) => '$baseUrl/ServiceRequests/$id/escalate';
  static String requestDropCoverage(int id) =>
      '$baseUrl/ServiceRequests/$id/drop-coverage';

  static String get payers => '$baseUrl/payers';
  static String get payerRequest => '$baseUrl/payers/request';

  static String get vehicles => '$baseUrl/vehicles';
  static String vehicleById(int id) => '$baseUrl/vehicles/$id';

  static String get coverage => '$baseUrl/coverage';
  static String coverageById(int id) => '$baseUrl/coverage/$id';
}
