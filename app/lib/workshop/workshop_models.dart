const workshopLicenses = {
  'CC0-1.0', 'CC-BY-4.0', 'CC-BY-SA-4.0', 'MIT', 'Apache-2.0',
  'BSD-2-Clause', 'BSD-3-Clause', 'LicenseRef-Author-Permission',
};

/// Stable codes only: never put a key, server body or local path in an error.
class WorkshopException implements Exception {
  const WorkshopException(this.code);
  final String code;
  @override
  String toString() => 'WorkshopException($code)';
}

Never workshopInvalid([String code = 'workshop_bad_response']) => throw WorkshopException(code);

bool workshopId(Object? value) => value is String && value.length <= 40 &&
    RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(value);
bool workshopHash(Object? value) => value is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
bool workshopText(Object? value, int cap) => value is String && value.trim().isNotEmpty &&
    value.runes.length <= cap && !value.runes.any((r) => r < 32 || r >= 0xd800 && r <= 0xdfff);

Uri workshopOrigin(Uri value) {
  if (value.scheme != 'https' || value.host.isEmpty || value.userInfo.isNotEmpty ||
      value.hasQuery || value.hasFragment || value.path.isNotEmpty && value.path != '/') {
    workshopInvalid('workshop_untrusted_origin');
  }
  return Uri(scheme: 'https', host: _workshopOriginHost(value.host), port: value.hasPort ? value.port : null);
}

String _workshopOriginHost(String host) {
  // Uri already validated the host. Normalize ordinary IPv6 by value; zone
  // identifiers and IPvFuture keep their existing handling and support limits.
  if (!host.contains(':') || host.contains('%') || host.startsWith('[')) {
    return host;
  }
  final bytes = Uri.parseIPv6Address(host);
  final pieces = List<int>.generate(8, (i) => (bytes[i * 2] << 8) | bytes[i * 2 + 1], growable: false);
  var longestStart = -1, longestLength = 1;
  for (var i = 0; i < pieces.length;) {
    if (pieces[i] != 0) {
      i++;
      continue;
    }
    final start = i;
    while (i < pieces.length && pieces[i] == 0) {
      i++;
    }
    if (i - start > longestLength) {
      longestStart = start;
      longestLength = i - start;
    }
  }
  final words = pieces.map((piece) => piece.toRadixString(16)).toList(growable: false);
  if (longestStart < 0) {
    return words.join(':');
  }
  return '${words.take(longestStart).join(':')}::${words.skip(longestStart + longestLength).join(':')}';
}

bool workshopSource(Object? value) {
  if (!workshopText(value, 2048)) return false;
  final source = value as String;
  if (RegExp(r'\s').hasMatch(source)) return false;
  final uri = Uri.tryParse(source);
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;
}

/// The server permits 80-character SemVer, including numeric identifiers
/// larger than int64. Compare their digit strings without losing precision.
class WorkshopVersion implements Comparable<WorkshopVersion> {
  WorkshopVersion._(this.value, this.core, this.pre);
  final String value;
  final List<String> core;
  final List<String> pre;
  static final _syntax = RegExp(
    r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-((?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*))?$',
  );
  static WorkshopVersion? tryParse(Object? value) {
    if (value is! String || value.length > 80) return null;
    final match = _syntax.firstMatch(value);
    if (match == null) return null;
    return WorkshopVersion._(value, [match[1]!, match[2]!, match[3]!], match[4]?.split('.') ?? const []);
  }
  static int _digits(String a, String b) => a.length == b.length ? a.compareTo(b) : a.length.compareTo(b.length);
  @override
  int compareTo(WorkshopVersion other) {
    for (var i = 0; i < 3; i++) {
      final n = _digits(core[i], other.core[i]);
      if (n != 0) return n;
    }
    if (pre.isEmpty || other.pre.isEmpty) {
      return pre.isEmpty == other.pre.isEmpty ? 0 : (pre.isEmpty ? 1 : -1);
    }
    for (var i = 0; i < pre.length && i < other.pre.length; i++) {
      final a = pre[i], b = other.pre[i];
      final an = RegExp(r'^[0-9]+$').hasMatch(a), bn = RegExp(r'^[0-9]+$').hasMatch(b);
      final n = an && bn ? _digits(a, b) : an != bn ? (an ? -1 : 1) : a.compareTo(b);
      if (n != 0) return n;
    }
    return pre.length.compareTo(other.pre.length);
  }
}

Map<String, Object?> workshopMap(Object? value) {
  if (value is! Map<String, Object?>) workshopInvalid();
  return value;
}

class WorkshopAccountCapabilities {
  WorkshopAccountCapabilities._(this.origin, this.clientId);
  factory WorkshopAccountCapabilities.fromJson(Object? value) {
    final m = workshopMap(value), origin = m['origin'], clientId = m['clientId'];
    if (origin is! String || clientId != null && (clientId is! String ||
        !RegExp(r'^[A-Za-z0-9._-]{1,64}$').hasMatch(clientId))) {
      workshopInvalid();
    }
    final parsed = Uri.tryParse(origin);
    if (parsed == null) workshopInvalid();
    return WorkshopAccountCapabilities._(workshopOrigin(parsed), clientId as String?);
  }
  final Uri origin;
  final String? clientId;
}
