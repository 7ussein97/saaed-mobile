import 'payer_model.dart';
import 'service_type.dart';
import 'vehicle_model.dart';

/// One car covered by one payer — the customer's side of the arrangement that
/// already exists between their insurer and its approved tow operators.
///
/// Attaching a profile to a request snapshots the payer onto it, which is what
/// keeps the customer away from a truck their insurer will not pay.
class CoverageProfileModel {
  final int id;
  final PayerModel payer;
  final VehicleModel vehicle;
  final String? policyNumber;
  final DateTime? validUntil;

  /// Services this policy pays for. Empty means every service is covered.
  final Set<ServiceType> coveredServices;

  final bool isActive;

  const CoverageProfileModel({
    required this.id,
    required this.payer,
    required this.vehicle,
    this.policyNumber,
    this.validUntil,
    this.coveredServices = const {},
    this.isActive = true,
  });

  factory CoverageProfileModel.fromJson(Map<String, dynamic> json) {
    final payerJson = json['payer'];
    final vehicleJson = json['vehicle'];
    return CoverageProfileModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      payer: payerJson is Map<String, dynamic>
          ? PayerModel.fromJson(payerJson)
          : PayerModel(
              id: (json['payerId'] as num?)?.toInt() ?? 0,
              name: json['payerName']?.toString() ?? '',
            ),
      vehicle: vehicleJson is Map<String, dynamic>
          ? VehicleModel.fromJson(vehicleJson)
          : VehicleModel(
              id: (json['vehicleId'] as num?)?.toInt() ?? 0,
              plateNumber: json['plateNumber']?.toString() ?? '',
            ),
      policyNumber: json['policyNumber'] as String?,
      validUntil: parseUtc(json['validUntil']),
      coveredServices: ServiceType.decode(json['coveredServices'] as String?),
      isActive: json['isActive'] != false,
    );
  }

  /// Whether this policy pays for [type]. An empty service list covers
  /// everything, mirroring how the backend reads the CSV.
  bool covers(ServiceType? type) {
    if (type == null) return true;
    if (coveredServices.isEmpty) return true;
    return coveredServices.contains(type);
  }

  bool get isExpired =>
      validUntil != null && validUntil!.isBefore(DateTime.now());

  /// Safe to offer on a request: active and still in date.
  bool get isUsable => isActive && !isExpired;

  /// The backend stores UTC but serializes it without a 'Z' (Kind=Unspecified),
  /// so append 'Z' when there is no timezone designator.
  static DateTime? parseUtc(dynamic value) {
    if (value == null) return null;
    final s = value.toString();
    if (s.isEmpty) return null;
    final hasZone = RegExp(r'([zZ]|[+-]\d\d:?\d\d)$').hasMatch(s);
    return DateTime.parse(hasZone ? s : '${s}Z');
  }
}
