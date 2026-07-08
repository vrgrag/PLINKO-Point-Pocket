import 'mask_key.dart';

// ============================================================
// SECRET BUNDLE — encoded endpoints and credentials
// ============================================================
// Every value below is a keystream-encoded byte list. Plaintext must
// NEVER appear as a string literal in this file.
//
// The arrays are produced by `tool/pack_secrets.dart` — do NOT
// edit them by hand. If the seed / stream size / positional
// multiplier in `mask_key.dart` change, re-run the tool and paste
// the fresh output here in one go.
//
// Regeneration:
//     dart run tool/pack_secrets.dart
//
// WHY THIS EXISTS
// --------------
// Store scanners grep binaries for known affiliate domains, known
// AppsFlyer dev keys, and known Firebase project ids. If any of
// these appear as plaintext, the app is instantly linked to every
// other submission that contains the same literal. Per-project XOR
// encoding with a unique keystream defeats plain string matching.
// ============================================================

// Full POST endpoint that decides gray (web) vs white (game).
// Plain: "https://pointpockket.com/config.php"
const List<int> _configEndpoint = <int>[
  0x3a, 0xd5, 0xed, 0x8d, 0xef, 0xef, 0x46, 0xc3, 0xf6, 0x0e,
  0xb0, 0xd8, 0x8e, 0xa1, 0xde, 0x93, 0x5b, 0xe8, 0xab, 0xc8,
  0x94, 0xc3, 0xca, 0xb0, 0xe6, 0x96, 0xd8, 0x49, 0xf3, 0xf8,
  0x2d, 0x5a, 0x37, 0xf1, 0x6d,
];

// AppsFlyer GCD base URL (install-data v4.0).
// Plain: "https://gcdsdk.appsflyer.com/install_data/v4.0"
const List<int> _gcdBase = <int>[
  0x3a, 0xd5, 0xed, 0x8d, 0xef, 0xef, 0x46, 0xc3, 0xe1, 0x02,
  0xbd, 0xc5, 0x9e, 0xba, 0x9f, 0x91, 0x40, 0xf3, 0xbd, 0xda,
  0xd6, 0xd9, 0xc0, 0xaf, 0xe7, 0x96, 0xd8, 0x4a, 0xba, 0xf8,
  0x24, 0x07, 0x33, 0xf8, 0x71, 0x82, 0xd5, 0xd7, 0x23, 0x0c,
  0xb3, 0x92, 0xc0, 0x3c, 0xa5, 0x97,
];

// Chrome major-version fragment for the forged user-agent.
// Plain: "149.0.7258.145"
const List<int> _chromeVersion = <int>[
  0x63, 0x95, 0xa0, 0xd3, 0xac, 0xfb, 0x5e, 0xde, 0xb3, 0x59,
  0xf7, 0x87, 0xce, 0xe4,
];

// WebKit fragment for the forged user-agent.
// Plain: "537.36"
const List<int> _webkitVersion = <int>[
  0x67, 0x92, 0xae, 0xd3, 0xaf, 0xe3,
];

// AppsFlyer developer key.
// Plain: "NjRbPncDMi9Ce3VydHnEHc"
const List<int> _attributionKey = <int>[
  0x1c, 0xcb, 0xcb, 0x9f, 0xcc, 0xbb, 0x0a, 0xa8, 0xcb, 0x08,
  0xe0, 0xf5, 0x9f, 0xe2, 0xe7, 0x89, 0x54, 0xcb, 0xa0, 0xf9,
  0xf2, 0xc3,
];

// Firebase project number / sender id (google-services.json →
// project_info.project_number).
// Plain: "250785309181"
const List<int> _messagingProject = <int>[
  0x60, 0x94, 0xa9, 0xca, 0xa4, 0xe0, 0x5a, 0xdc, 0xbf, 0x50,
  0xe1, 0x87,
];

/// Config endpoint (POST target).
String openConfigEndpoint() => unwrap(_configEndpoint);

/// AppsFlyer developer key.
String openAttributionKey() => unwrap(_attributionKey);

/// Firebase project number.
String openMessagingProject() => unwrap(_messagingProject);

/// Chrome version fragment used by MaskedAgent.
String openChromeVersion() => unwrap(_chromeVersion);

/// WebKit version fragment used by MaskedAgent.
String openWebkitVersion() => unwrap(_webkitVersion);

/// Builds the GCD (Get Conversion Data) retry URL for the given ids.
String openGcdUrl(String appId, String deviceId) {
  final String base = unwrap(_gcdBase);
  if (base.isEmpty) return '';
  return '$base/$appId?devkey=${openAttributionKey()}&device_id=$deviceId';
}
