import 'dart:convert' show utf8;

class NameColorsUtility {
  NameColorsUtility({this.saturation = 0.62, this.lightness = 0.58});
  final double saturation;
  final double lightness;

  final Map<String, int> _cache = {};

  int of(String name) => _cache.putIfAbsent(
    name,
    () => _hslToArgb(_hueFor(name), saturation, lightness),
  );

  double _hueFor(String name) => (_stableHash(name) / 4294967296.0) * 360.0;
}

int _mul32(int a, int b) {
  final low = (a & 0xFFFF) * b;
  final high = ((a >> 16) * b) & 0xFFFF;
  return (low + (high << 16)) & 0xFFFFFFFF;
}

int _stableHash(String input) {
  var hash = 0x811C9DC5; // FNV-1a offset basis
  for (final byte in utf8.encode(input)) {
    hash ^= byte;
    hash = _mul32(hash, 0x01000193);
  }
  hash ^= hash >> 16;
  hash = _mul32(hash, 0x85EBCA6B);
  hash ^= hash >> 13;
  hash = _mul32(hash, 0xC2B2AE35);
  hash ^= hash >> 16;
  return hash;
}

/// h in [0,360), s/l in [0,1] -> ARGB int.
int _hslToArgb(double h, double s, double l, {int alpha = 255}) {
  final c = (1 - (2 * l - 1).abs()) * s;
  final hp = (h % 360) / 60;
  final x = c * (1 - ((hp % 2) - 1).abs());
  final (double r, double g, double b) = switch (hp.floor()) {
    0 => (c, x, 0.0),
    1 => (x, c, 0.0),
    2 => (0.0, c, x),
    3 => (0.0, x, c),
    4 => (x, 0.0, c),
    _ => (c, 0.0, x),
  };
  final m = l - c / 2;
  int ch(double v) => ((v + m) * 255).round().clamp(0, 255);
  return (alpha << 24) | (ch(r) << 16) | (ch(g) << 8) | ch(b);
}
