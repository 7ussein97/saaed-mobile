/// A party that pays for a covered job instead of the customer — an insurer,
/// an auto club (AAA-style roadside cover) or another arrangement.
///
/// The backend keeps the canonical list: customers and providers both PICK
/// from it, never type a name, so a covered request always matches an approved
/// truck by id.
class PayerModel {
  final int id;
  final String name;

  /// "Insurer" | "AutoClub" | "Other" — as stored by the backend.
  final String type;

  const PayerModel({
    required this.id,
    required this.name,
    this.type = 'Insurer',
  });

  factory PayerModel.fromJson(Map<String, dynamic> json) {
    return PayerModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      type: json['type']?.toString() ?? 'Insurer',
    );
  }

  /// Decode the comma-separated payer-id string the backend stores in
  /// `Service.AcceptedPayers`.
  static Set<int> decodeIds(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    return raw
        .split(',')
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .toSet();
  }

  /// Encode payer ids back into that comma-separated string. An empty set
  /// encodes to '' — which the backend reads as "takes no insurance work".
  static String encodeIds(Iterable<int> ids) => ids.join(',');

  @override
  bool operator ==(Object other) => other is PayerModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
