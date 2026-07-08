import 'dart:typed_data';

// ============================================================
// pack_secrets.dart — one-shot tool to emit encoded byte arrays
// ============================================================
// Run once per project (or every time the seed / stream size /
// positional multiplier change in `lib/cipher/mask_key.dart`):
//
//     dart run tool/pack_secrets.dart
//
// Paste the printed arrays into `lib/cipher/secret_bundle.dart`.
// The routine below MUST stay in lock-step with `mask_key.dart`:
// XOR is symmetric, so re-running this file after the seed changes
// is the only way to keep old arrays decoding correctly.
// ============================================================

// KEEP THESE THREE VALUES IDENTICAL TO lib/cipher/mask_key.dart.
const String _seedPhrase = 'p0ckEt_v7r-mask-2026';
const int _streamSize = 37;
const int _positionMul = 0x0D;

Uint8List _forgeStream() {
  int lo = 0x9E3779B97F4A7C15 & 0xFFFFFFFF;
  int hi = 0x9E3779B97F4A7C15 >> 32;

  for (final int c in _seedPhrase.codeUnits) {
    lo = (lo + c + ((hi & 0xFF) << 3)) & 0xFFFFFFFF;
    hi = (hi ^ (lo * 0x85EBCA6B & 0xFFFFFFFF)) & 0xFFFFFFFF;
    hi = ((hi << 7) | (hi >> 25)) & 0xFFFFFFFF;
  }

  int state = ((hi ^ lo) == 0) ? 0xB5297A4D : (hi ^ lo) & 0xFFFFFFFF;
  int weyl = (lo | 1) & 0xFFFFFFFF;

  final Uint8List stream = Uint8List(_streamSize);
  for (int i = 0; i < _streamSize; i++) {
    weyl = (weyl + 0xB4B4B4B5) & 0xFFFFFFFF;
    state = (state * 1664525 + weyl) & 0xFFFFFFFF;
    stream[i] = (state >> 8) & 0xFF;
  }
  return stream;
}

final Uint8List _stream = _forgeStream();

List<int> pack(String plain) {
  final List<int> bytes = plain.codeUnits;
  final List<int> out = List<int>.filled(bytes.length, 0);
  for (int i = 0; i < bytes.length; i++) {
    final int keyByte = _stream[i % _streamSize];
    final int posByte = (i * _positionMul) & 0xFF;
    out[i] = (bytes[i] ^ keyByte ^ posByte) & 0xFF;
  }
  return out;
}

String unpack(List<int> packed) {
  final Uint8List out = Uint8List(packed.length);
  for (int i = 0; i < packed.length; i++) {
    final int keyByte = _stream[i % _streamSize];
    final int posByte = (i * _positionMul) & 0xFF;
    out[i] = (packed[i] ^ keyByte ^ posByte) & 0xFF;
  }
  return String.fromCharCodes(out);
}

void _print(String name, String plain) {
  final List<int> packed = pack(plain);
  // Sanity round-trip.
  assert(unpack(packed) == plain,
      'Round-trip failed for $name — check mask_key.dart parity.');

  final String arr = packed.map((int b) => '0x${b.toRadixString(16).padLeft(2, '0')}').join(', ');
  print('// $name = "$plain"');
  print('const List<int> $name = <int>[');
  // Wrap ~10 bytes per line for readability.
  final List<String> chunks = <String>[];
  for (int i = 0; i < packed.length; i += 10) {
    final int end = (i + 10).clamp(0, packed.length);
    chunks.add('  ${packed.sublist(i, end).map((int b) => '0x${b.toRadixString(16).padLeft(2, '0')}').join(', ')},');
  }
  print(chunks.join('\n'));
  print('];\n');

  // Also print a one-liner so you can eyeball a diff.
  print('// one-liner: <int>[$arr]\n');
}

void main() {
  // ─── PLAINTEXT SECRETS ───
  //
  // These strings never touch the compiled binary — this tool only
  // exists to translate them into per-project byte arrays.
  const String configEndpoint = 'https://pointpockket.com/config.php';
  const String gcdBase = 'https://gcdsdk.appsflyer.com/install_data/v4.0';
  const String chromeVersion = '149.0.7258.145';
  const String webkitVersion = '537.36';
  const String attributionKey = 'NjRbPncDMi9Ce3VydHnEHc';
  const String messagingProject = '250785309181';

  print('// ─── Point Pocket secrets — paste into lib/cipher/secret_bundle.dart ───\n');
  _print('_configEndpoint', configEndpoint);
  _print('_gcdBase', gcdBase);
  _print('_chromeVersion', chromeVersion);
  _print('_webkitVersion', webkitVersion);
  _print('_attributionKey', attributionKey);
  _print('_messagingProject', messagingProject);
}
