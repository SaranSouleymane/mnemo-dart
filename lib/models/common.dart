String toIso(DateTime value) => value.toUtc().toIso8601String();

DateTime parseIso(Object? value, {DateTime? fallback}) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toLocal();
  }
  return fallback ?? DateTime.now();
}

DateTime? parseIsoOrNull(Object? value) {
  if (value is String) return DateTime.tryParse(value)?.toLocal();
  return null;
}

int asInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double asDouble(Object? value, [double fallback = 0]) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

bool asBool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.toLowerCase() == 'true';
  return fallback;
}

List<String> asStringList(Object? value) {
  if (value is List) {
    return value.map((item) => item?.toString() ?? '').where((item) => item.isNotEmpty).toList();
  }
  return const [];
}

List<int> asIntList(Object? value) {
  if (value is List) {
    return value.map((item) => asInt(item, -1)).where((item) => item >= 0).toList();
  }
  return const [];
}

List<Map<String, Object?>> asMapList(Object? value) {
  if (value is List) {
    return value.whereType<Map>().map((item) {
      return item.map((key, entry) => MapEntry(key.toString(), entry));
    }).toList();
  }
  return const [];
}

DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String dayKey(DateTime value) {
  final date = dateOnly(value);
  return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

DateTime addDays(DateTime value, int days) => dateOnly(value).add(Duration(days: days));

int daysBetween(DateTime from, DateTime to) => dateOnly(to).difference(dateOnly(from)).inDays;
