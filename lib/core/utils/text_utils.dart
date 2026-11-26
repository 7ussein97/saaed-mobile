/// Safe initials for an avatar. Never throws on empty / oddly-spaced names
/// (the backend can store an empty name), unlike `name.split(' ').map((n)=>n[0])`.
String initialsOf(String? name, {String fallback = '?'}) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return fallback;
  return parts.map((p) => p[0]).take(2).join().toUpperCase();
}
