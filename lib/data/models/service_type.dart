import 'package:flutter/material.dart';

import '../../core/l10n/app_localizations.dart';

/// The kind of roadside assistance offered by a provider / requested by a
/// customer. Kept deliberately small and obvious so anyone can pick the right
/// one at a glance (Stitch "Select Service" / "Offered Services").
enum ServiceType {
  towing,
  flatTire,
  fuel,
  jumpStart;

  /// Stable value persisted in the backend (`OfferedServices` / `ServiceType`).
  String get apiValue {
    switch (this) {
      case ServiceType.towing:
        return 'Towing';
      case ServiceType.flatTire:
        return 'FlatTire';
      case ServiceType.fuel:
        return 'Fuel';
      case ServiceType.jumpStart:
        return 'JumpStart';
    }
  }

  IconData get icon {
    switch (this) {
      case ServiceType.towing:
        return Icons.local_shipping;
      case ServiceType.flatTire:
        return Icons.tire_repair;
      case ServiceType.fuel:
        return Icons.local_gas_station;
      case ServiceType.jumpStart:
        return Icons.bolt;
    }
  }

  /// Parse a backend value back into an enum (case-insensitive). Returns null
  /// for unknown / empty values.
  static ServiceType? fromApi(String? value) {
    if (value == null) return null;
    switch (value.trim().toLowerCase()) {
      case 'towing':
        return ServiceType.towing;
      case 'flattire':
      case 'flat_tire':
      case 'tire':
        return ServiceType.flatTire;
      case 'fuel':
      case 'fueldelivery':
        return ServiceType.fuel;
      case 'jumpstart':
      case 'jump_start':
      case 'battery':
        return ServiceType.jumpStart;
      default:
        return null;
    }
  }

  /// Encode a set of services into the comma-separated string the backend
  /// stores in `Service.OfferedServices`.
  static String encode(Iterable<ServiceType> services) =>
      services.map((s) => s.apiValue).join(',');

  /// Decode a comma-separated backend string into a set of services.
  static Set<ServiceType> decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    return raw
        .split(',')
        .map((s) => ServiceType.fromApi(s))
        .whereType<ServiceType>()
        .toSet();
  }
}

/// The name a customer reads, in their own language. [ServiceType.apiValue] is
/// a wire value and must never be shown — Arabic is a first-class language
/// here, so every service name goes through [AppLocalizations].
extension ServiceTypeL10n on ServiceType {
  String labelFor(AppLocalizations l10n) {
    switch (this) {
      case ServiceType.towing:
        return l10n.serviceTowing;
      case ServiceType.flatTire:
        return l10n.serviceFlatTire;
      case ServiceType.fuel:
        return l10n.serviceFuel;
      case ServiceType.jumpStart:
        return l10n.serviceJumpStart;
    }
  }
}
