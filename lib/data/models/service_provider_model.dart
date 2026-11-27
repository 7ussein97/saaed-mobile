import '../../core/l10n/app_localizations.dart';
import 'location_model.dart';
import 'service_type.dart';

/// Types of towing/recovery vehicles available
enum VehicleType {
  flatbed,
  towTruck,
  crane,
  recovery;

  String get icon {
    switch (this) {
      case VehicleType.flatbed:
        return '🚛';
      case VehicleType.towTruck:
        return '🚗';
      case VehicleType.crane:
        return '🏗️';
      case VehicleType.recovery:
        return '🔧';
    }
  }
}

/// The truck description a customer reads on the tracking screen and on
/// provider cards, in their own language.
extension VehicleTypeL10n on VehicleType {
  String labelFor(AppLocalizations l10n) {
    switch (this) {
      case VehicleType.flatbed:
        return l10n.flatbed;
      case VehicleType.towTruck:
        return l10n.towTruck;
      case VehicleType.crane:
        return l10n.crane;
      case VehicleType.recovery:
        return l10n.recovery;
    }
  }
}

/// Represents a service provider (tow truck operator).
class ServiceProviderModel {
  final String id;
  final String name;
  final String phoneNumber;
  final VehicleType vehicleType;
  final String vehiclePlate;
  final LocationModel currentLocation;
  final bool isAvailable;
  final double serviceRadiusKm;
  final double rating;
  final int completedJobs;
  final bool isVerified;

  /// Roadside services this provider offers (towing, tire, fuel, jump start).
  /// Empty means "not configured yet" — treated as offering everything so a
  /// freshly-registered provider still receives requests.
  final Set<ServiceType> offeredServices;

  /// Payers (insurers / auto clubs) that have approved this provider as a
  /// vendor. Empty means the OPPOSITE of [offeredServices]: no insurance work
  /// at all, cash jobs only — an approval is something you are granted, never
  /// something you are assumed to have.
  final Set<int> acceptedPayers;

  const ServiceProviderModel({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.vehicleType,
    required this.vehiclePlate,
    required this.currentLocation,
    this.isAvailable = false,
    this.serviceRadiusKm = 20.0,
    this.rating = 5.0,
    this.completedJobs = 0,
    this.isVerified = false,
    this.offeredServices = const {},
    this.acceptedPayers = const {},
  });

  /// Whether this provider can handle [type]. A provider with no configured
  /// services is assumed to handle anything.
  bool offers(ServiceType? type) {
    if (type == null) return true;
    if (offeredServices.isEmpty) return true;
    return offeredServices.contains(type);
  }

  /// Whether this provider may take a job billed to [payerId]. A null payer is
  /// an ordinary paid job, open to everyone; a covered job needs an explicit
  /// approval, so an empty [acceptedPayers] matches nothing.
  bool acceptsPayer(int? payerId) {
    if (payerId == null) return true;
    return acceptedPayers.contains(payerId);
  }

  /// True when the provider has not opted into any insurance work.
  bool get takesNoInsuranceWork => acceptedPayers.isEmpty;

  /// Check if provider can service a location
  bool canServiceLocation(LocationModel userLocation) {
    if (!isAvailable) return false;
    final distance = currentLocation.distanceTo(userLocation);
    return distance <= serviceRadiusKm;
  }

  /// Get distance to a location
  double distanceToUser(LocationModel userLocation) {
    return currentLocation.distanceTo(userLocation);
  }

  ServiceProviderModel copyWith({
    String? id,
    String? name,
    String? phoneNumber,
    VehicleType? vehicleType,
    String? vehiclePlate,
    LocationModel? currentLocation,
    bool? isAvailable,
    double? serviceRadiusKm,
    double? rating,
    int? completedJobs,
    bool? isVerified,
    Set<ServiceType>? offeredServices,
    Set<int>? acceptedPayers,
  }) {
    return ServiceProviderModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      vehicleType: vehicleType ?? this.vehicleType,
      vehiclePlate: vehiclePlate ?? this.vehiclePlate,
      currentLocation: currentLocation ?? this.currentLocation,
      isAvailable: isAvailable ?? this.isAvailable,
      serviceRadiusKm: serviceRadiusKm ?? this.serviceRadiusKm,
      rating: rating ?? this.rating,
      completedJobs: completedJobs ?? this.completedJobs,
      isVerified: isVerified ?? this.isVerified,
      offeredServices: offeredServices ?? this.offeredServices,
      acceptedPayers: acceptedPayers ?? this.acceptedPayers,
    );
  }
}

/// Aggregated earnings/jobs statistics for a provider, computed server-side
/// from Completed requests' FinalFare (`GET api/ServiceProviders/{id}/stats`).
class ProviderStatsModel {
  final int jobsToday;
  final int jobsWeek;
  final int jobsTotal;
  final double earningsToday;
  final double earningsWeek;
  final double earningsTotal;
  final double rating;

  const ProviderStatsModel({
    required this.jobsToday,
    required this.jobsWeek,
    required this.jobsTotal,
    required this.earningsToday,
    required this.earningsWeek,
    required this.earningsTotal,
    required this.rating,
  });

  factory ProviderStatsModel.fromJson(Map<String, dynamic> json) {
    return ProviderStatsModel(
      jobsToday: (json['jobsToday'] as num?)?.toInt() ?? 0,
      jobsWeek: (json['jobsWeek'] as num?)?.toInt() ?? 0,
      jobsTotal: (json['jobsTotal'] as num?)?.toInt() ?? 0,
      earningsToday: (json['earningsToday'] as num?)?.toDouble() ?? 0,
      earningsWeek: (json['earningsWeek'] as num?)?.toDouble() ?? 0,
      earningsTotal: (json['earningsTotal'] as num?)?.toDouble() ?? 0,
      rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
    );
  }
}
