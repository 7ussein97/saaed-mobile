/// A car saved by the customer. The plate is what an insurer is given on the
/// phone today, so it is the only required field — make/model/colour just help
/// the driver spot the car.
class VehicleModel {
  final int id;
  final String plateNumber;
  final String? make;
  final String? model;
  final String? color;
  final bool isDefault;

  const VehicleModel({
    required this.id,
    required this.plateNumber,
    this.make,
    this.model,
    this.color,
    this.isDefault = false,
  });

  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    return VehicleModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      plateNumber: json['plateNumber']?.toString() ?? '',
      make: json['make'] as String?,
      model: json['model'] as String?,
      color: json['color'] as String?,
      isDefault: json['isDefault'] == true,
    );
  }

  /// "Toyota Land Cruiser · White" — whatever parts were filled in, for a
  /// one-line subtitle under the plate.
  String get description {
    final parts = [make, model]
        .map((p) => p?.trim())
        .where((p) => p != null && p.isNotEmpty)
        .join(' ');
    final shade = color?.trim();
    if (parts.isEmpty) return shade ?? '';
    if (shade == null || shade.isEmpty) return parts;
    return '$parts · $shade';
  }

  VehicleModel copyWith({
    int? id,
    String? plateNumber,
    String? make,
    String? model,
    String? color,
    bool? isDefault,
  }) {
    return VehicleModel(
      id: id ?? this.id,
      plateNumber: plateNumber ?? this.plateNumber,
      make: make ?? this.make,
      model: model ?? this.model,
      color: color ?? this.color,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  @override
  bool operator ==(Object other) => other is VehicleModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
