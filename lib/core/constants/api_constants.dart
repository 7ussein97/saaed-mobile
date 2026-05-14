/// API configuration constants.
/// 
/// Update baseUrl to match your backend server address.
class ApiConstants {
  ApiConstants._();

  // For Android emulator, use 10.0.2.2 to access localhost
  // For physical device, use your computer's IP address
  // For web, use localhost
  
  // Your computer's IP address (update this if it changes)
  static const String _computerIp = 'localhost';
  static const int _port = 5268;

  // Base URL for the API
  static String get baseUrl => 'http://$_computerIp:$_port/api';
  
  // Alternative for Android emulator
  static const String emulatorBaseUrl = 'http://10.0.2.2:5000/api';
  
  // Alternative for web/localhost
  static const String localhostBaseUrl = 'http://localhost:5000/api';

  // Endpoints
  static String get providers => '$baseUrl/ServiceProviders';
  static String get providersNearby => '$baseUrl/ServiceProviders/nearby';
  static String get providersAvailable => '$baseUrl/ServiceProviders/available';
  static String providerById(int id) => '$baseUrl/ServiceProviders/$id';
  static String providerByPhone(String phone) => '$baseUrl/ServiceProviders/phone/$phone';
  static String providerAvailability(int id) => '$baseUrl/ServiceProviders/$id/availability';
  static String providerLocation(int id) => '$baseUrl/ServiceProviders/$id/location';

  static String get requests => '$baseUrl/ServiceRequests';
  static String get requestsPending => '$baseUrl/ServiceRequests/pending';
  static String get requestsActive => '$baseUrl/ServiceRequests/active';
  static String requestById(int id) => '$baseUrl/ServiceRequests/$id';
  static String requestAssign(int requestId, int providerId) => 
      '$baseUrl/ServiceRequests/$requestId/assign/$providerId';
  static String requestStatus(int id) => '$baseUrl/ServiceRequests/$id/status';
  static String requestProviderLocation(int id) => '$baseUrl/ServiceRequests/$id/provider-location';
}
