import 'location_model.dart';
import 'service_provider_model.dart';

/// Status of a towing request throughout its lifecycle
enum RequestStatus {
  searching,    // Looking for providers
  pending,      // Waiting for provider to accept
  accepted,     // Provider accepted, en route
  arrived,      // Provider arrived at user location
  inProgress,   // Towing in progress
  completed,    // Job completed
  cancelled;    // Request cancelled

  String get displayName {
    switch (this) {
      case RequestStatus.searching:
        return 'Searching...';
      case RequestStatus.pending:
        return 'Waiting for Response';
      case RequestStatus.accepted:
        return 'Help is on the way!';
      case RequestStatus.arrived:
        return 'Provider Arrived';
      case RequestStatus.inProgress:
        return 'Towing in Progress';
      case RequestStatus.completed:
        return 'Completed';
      case RequestStatus.cancelled:
        return 'Cancelled';
    }
  }

  bool get isActive => this == accepted || this == arrived || this == inProgress;
}

/// Represents a towing service request.
/// 
/// This is the core transaction model connecting users and providers.
/// TODO: Add payment fields when implementing payment system
/// TODO: Add rating/review fields after completion
/// TODO: Add real-time sync with Firebase/Supabase
class TowRequestModel {
  final String id;
  final String? userId;  // TODO: Link to authenticated user
  final LocationModel pickupLocation;
  final LocationModel? dropoffLocation;
  final String? vehicleDescription;
  final String? problemDescription;
  final RequestStatus status;
  final ServiceProviderModel? assignedProvider;
  final DateTime createdAt;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final double? estimatedArrivalMinutes;

  const TowRequestModel({
    required this.id,
    this.userId,
    required this.pickupLocation,
    this.dropoffLocation,
    this.vehicleDescription,
    this.problemDescription,
    this.status = RequestStatus.searching,
    this.assignedProvider,
    required this.createdAt,
    this.acceptedAt,
    this.completedAt,
    this.estimatedArrivalMinutes,
  });

  /// Check if request can be cancelled
  bool get canBeCancelled => 
      status == RequestStatus.searching || 
      status == RequestStatus.pending ||
      status == RequestStatus.accepted;

  /// Get elapsed time since request was created
  Duration get elapsedTime => DateTime.now().difference(createdAt);

  TowRequestModel copyWith({
    String? id,
    String? userId,
    LocationModel? pickupLocation,
    LocationModel? dropoffLocation,
    String? vehicleDescription,
    String? problemDescription,
    RequestStatus? status,
    ServiceProviderModel? assignedProvider,
    DateTime? createdAt,
    DateTime? acceptedAt,
    DateTime? completedAt,
    double? estimatedArrivalMinutes,
  }) {
    return TowRequestModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      pickupLocation: pickupLocation ?? this.pickupLocation,
      dropoffLocation: dropoffLocation ?? this.dropoffLocation,
      vehicleDescription: vehicleDescription ?? this.vehicleDescription,
      problemDescription: problemDescription ?? this.problemDescription,
      status: status ?? this.status,
      assignedProvider: assignedProvider ?? this.assignedProvider,
      createdAt: createdAt ?? this.createdAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      completedAt: completedAt ?? this.completedAt,
      estimatedArrivalMinutes: estimatedArrivalMinutes ?? this.estimatedArrivalMinutes,
    );
  }

  // TODO: Implement when connecting to backend
  // Map<String, dynamic> toJson() => {...};
  // factory TowRequestModel.fromJson(Map<String, dynamic> json) => ...;
}
