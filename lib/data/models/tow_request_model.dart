import '../../core/l10n/app_localizations.dart';
import 'location_model.dart';
import 'service_provider_model.dart';
import 'service_type.dart';

/// Status of a towing request throughout its lifecycle
enum RequestStatus {
  scheduled,         // Booked for later — not yet broadcast to providers
  searching,         // Looking for providers
  pending,           // Waiting for provider to accept
  awaitingCustomer,  // A provider proposed — waiting for the customer to confirm
  accepted,          // Both confirmed; provider en route
  arrived,           // Provider arrived at user location
  inProgress,        // Service in progress
  completed,         // Job completed
  cancelled;         // Request cancelled

  /// API string used by the backend `Status` column.
  String get apiValue {
    switch (this) {
      case RequestStatus.scheduled:
        return 'Scheduled';
      case RequestStatus.searching:
        return 'Searching';
      case RequestStatus.pending:
        return 'Pending';
      case RequestStatus.awaitingCustomer:
        return 'AwaitingCustomer';
      case RequestStatus.accepted:
        return 'Accepted';
      case RequestStatus.arrived:
        return 'Arrived';
      case RequestStatus.inProgress:
        return 'InProgress';
      case RequestStatus.completed:
        return 'Completed';
      case RequestStatus.cancelled:
        return 'Cancelled';
    }
  }

  bool get isActive => this == accepted || this == arrived || this == inProgress;
}

/// The live status badge both apps show, in the reader's own language.
/// [RequestStatus.apiValue] is the wire value and must never be shown.
extension RequestStatusL10n on RequestStatus {
  String labelFor(AppLocalizations l10n) {
    switch (this) {
      case RequestStatus.scheduled:
        return l10n.statusScheduled;
      case RequestStatus.searching:
        return l10n.searching;
      case RequestStatus.pending:
        return l10n.waitingForResponse;
      case RequestStatus.awaitingCustomer:
        return l10n.providerFoundConfirm;
      case RequestStatus.accepted:
        return l10n.helpIsOnTheWay;
      case RequestStatus.arrived:
        return l10n.providerArrived;
      case RequestStatus.inProgress:
        return l10n.statusInProgress;
      case RequestStatus.completed:
        return l10n.completed;
      case RequestStatus.cancelled:
        return l10n.cancelled;
    }
  }
}

/// Represents a towing service request.
///
/// This is the core transaction model connecting users and providers.
class TowRequestModel {
  final String id;
  final String? userId;
  final LocationModel pickupLocation;
  final LocationModel? dropoffLocation;
  final String? vehicleDescription;
  final String? problemDescription;
  final ServiceType? serviceType;
  final RequestStatus status;
  final ServiceProviderModel? assignedProvider;
  final DateTime createdAt;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final DateTime? scheduledAt;
  final double? estimatedArrivalMinutes;
  final double? estimatedFare;
  final double? finalFare;
  final String? photoUrl;
  final int? customerRating;

  /// Set when the job is covered — the insurer/auto club that gets invoiced
  /// instead of the customer. Null means an ordinary paid request.
  final int? payerId;

  /// Name of that payer, sent down with the request so both apps can show
  /// "Covered by X" without a second lookup.
  final String? payerName;

  final String? policyNumber;

  /// The customer chose to reach the nearest approved truck even though they
  /// are outside its declared zone — a longer wait, never automatic.
  final bool isEscalated;

  const TowRequestModel({
    required this.id,
    this.userId,
    required this.pickupLocation,
    this.dropoffLocation,
    this.vehicleDescription,
    this.problemDescription,
    this.serviceType,
    this.status = RequestStatus.searching,
    this.assignedProvider,
    required this.createdAt,
    this.acceptedAt,
    this.completedAt,
    this.scheduledAt,
    this.estimatedArrivalMinutes,
    this.estimatedFare,
    this.finalFare,
    this.photoUrl,
    this.customerRating,
    this.payerId,
    this.payerName,
    this.policyNumber,
    this.isEscalated = false,
  });

  /// Whether this job is billed to a payer rather than the customer.
  bool get isCovered => payerId != null;

  /// Check if request can be cancelled.
  /// Production rule: once a provider has accepted, the requester cannot cancel
  /// — they must contact the provider directly.
  bool get canBeCancelled =>
      status == RequestStatus.scheduled ||
      status == RequestStatus.searching ||
      status == RequestStatus.pending ||
      status == RequestStatus.awaitingCustomer;

  /// Get elapsed time since request was created
  Duration get elapsedTime => DateTime.now().difference(createdAt);

  TowRequestModel copyWith({
    String? id,
    String? userId,
    LocationModel? pickupLocation,
    LocationModel? dropoffLocation,
    String? vehicleDescription,
    String? problemDescription,
    ServiceType? serviceType,
    RequestStatus? status,
    ServiceProviderModel? assignedProvider,
    DateTime? createdAt,
    DateTime? acceptedAt,
    DateTime? completedAt,
    DateTime? scheduledAt,
    double? estimatedArrivalMinutes,
    double? estimatedFare,
    double? finalFare,
    String? photoUrl,
    int? customerRating,
    int? payerId,
    String? payerName,
    String? policyNumber,
    bool? isEscalated,
  }) {
    return TowRequestModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      pickupLocation: pickupLocation ?? this.pickupLocation,
      dropoffLocation: dropoffLocation ?? this.dropoffLocation,
      vehicleDescription: vehicleDescription ?? this.vehicleDescription,
      problemDescription: problemDescription ?? this.problemDescription,
      serviceType: serviceType ?? this.serviceType,
      status: status ?? this.status,
      assignedProvider: assignedProvider ?? this.assignedProvider,
      createdAt: createdAt ?? this.createdAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      completedAt: completedAt ?? this.completedAt,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      estimatedArrivalMinutes: estimatedArrivalMinutes ?? this.estimatedArrivalMinutes,
      estimatedFare: estimatedFare ?? this.estimatedFare,
      finalFare: finalFare ?? this.finalFare,
      photoUrl: photoUrl ?? this.photoUrl,
      customerRating: customerRating ?? this.customerRating,
      payerId: payerId ?? this.payerId,
      payerName: payerName ?? this.payerName,
      policyNumber: policyNumber ?? this.policyNumber,
      isEscalated: isEscalated ?? this.isEscalated,
    );
  }
}
