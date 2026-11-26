/// A single chat message exchanged between the customer and the assigned
/// provider on a service request. Delivered via REST history and pushed live
/// over the SignalR `ChatMessage` event with the same camelCase payload.
class ChatMessageModel {
  final int id;
  final int requestId;
  final bool senderIsProvider;
  final String text;
  final DateTime sentAt;
  final DateTime? readAt;

  const ChatMessageModel({
    required this.id,
    required this.requestId,
    required this.senderIsProvider,
    required this.text,
    required this.sentAt,
    this.readAt,
  });

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      requestId: (json['requestId'] as num?)?.toInt() ??
          (json['serviceRequestId'] as num?)?.toInt() ??
          0,
      senderIsProvider: json['senderIsProvider'] == true,
      text: json['text']?.toString() ?? '',
      sentAt: parseUtc(json['sentAt']) ?? DateTime.now(),
      readAt: parseUtc(json['readAt']),
    );
  }

  ChatMessageModel copyWith({DateTime? readAt}) {
    return ChatMessageModel(
      id: id,
      requestId: requestId,
      senderIsProvider: senderIsProvider,
      text: text,
      sentAt: sentAt,
      readAt: readAt ?? this.readAt,
    );
  }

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
