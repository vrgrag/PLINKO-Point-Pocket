import 'dart:typed_data';

// ============================================================
// MASK KEY — Point Pocket string veiler
// ============================================================
// Sensitive strings (config endpoint, attribution key, messaging id,
// user-agent fragments) live as encoded int lists.  Plaintext never
// touches the compiled binary.
//
// Scheme (project-specific, do NOT copy verbatim to other projects):
//   1. Seed phrase is folded into a 64-bit SplitMix64-style seed.
//   2. That seed drives a Weyl-sequence + LCG hybrid to produce a
//      variable-length keystream of pseudo-random bytes.
//   3. Each output byte = input ^ stream[i % L] ^ ((i * 0x0D) & 0xFF).
//      The multiplicative positional term (0x0D = 13) desynchronises
//      identical plaintext bytes so entropy is spread evenly.
//
// The transform is symmetric — the same routine encodes (via
// `tool/pack_secrets.dart` if you build one later) and decodes here.
// ============================================================

// Per-project random ASCII phrase.  Never reuse across shipped apps.
const String _seedPhrase = 'p0ckEt_v7r-mask-2026';

// Keystream length — different from every other project in the family.
const int _streamSize = 37;

// Multiplicative positional term (odd 8-bit constant unique per project).
const int _positionMul = 0x0D;

Uint8List _forgeStream() {
  // SplitMix64-style folding of the seed phrase into a 64-bit state.
  int lo = 0x9E3779B97F4A7C15 & 0xFFFFFFFF;
  int hi = 0x9E3779B97F4A7C15 >> 32;

  for (final int c in _seedPhrase.codeUnits) {
    lo = (lo + c + ((hi & 0xFF) << 3)) & 0xFFFFFFFF;
    hi = (hi ^ (lo * 0x85EBCA6B & 0xFFFFFFFF)) & 0xFFFFFFFF;
    // rotl32(hi, 7)
    hi = ((hi << 7) | (hi >> 25)) & 0xFFFFFFFF;
  }

  // Guarantee non-degenerate LCG state.
  int state = ((hi ^ lo) == 0) ? 0xB5297A4D : (hi ^ lo) & 0xFFFFFFFF;
  int weyl = (lo | 1) & 0xFFFFFFFF; // odd Weyl increment

  final Uint8List stream = Uint8List(_streamSize);
  for (int i = 0; i < _streamSize; i++) {
    // Weyl sequence step (guaranteed cycle length 2^32 with odd increment).
    weyl = (weyl + 0xB4B4B4B5) & 0xFFFFFFFF;
    // LCG step — Numerical Recipes constants.
    state = (state * 1664525 + weyl) & 0xFFFFFFFF;
    // Sample bits 8..15 (middle byte) for reduced correlation.
    stream[i] = (state >> 8) & 0xFF;
  }
  return stream;
}

final Uint8List _stream = _forgeStream();

/// Reverse a packed byte list back to the source string. Returns an
/// empty string when [packed] is empty — that is the safe path the
/// Point Pocket build takes until the manager delivers real secrets.
String unwrap(List<int> packed) {
  if (packed.isEmpty) return '';
  final Uint8List out = Uint8List(packed.length);
  for (int i = 0; i < packed.length; i++) {
    final int keyByte = _stream[i % _streamSize];
    final int posByte = (i * _positionMul) & 0xFF;
    out[i] = (packed[i] ^ keyByte ^ posByte) & 0xFF;
  }
  return String.fromCharCodes(out);
}
