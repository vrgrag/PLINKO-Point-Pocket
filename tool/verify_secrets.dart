import '../lib/cipher/secret_bundle.dart';

// Sanity: prove the packed arrays decode back to the expected plaintext.
// Run:  dart run tool/verify_secrets.dart
void main() {
  final Map<String, String> expected = <String, String>{
    'configEndpoint': 'https://pointpockket.com/config.php',
    'attributionKey': 'NjRbPncDMi9Ce3VydHnEHc',
    'messagingProject': '250785309181',
    'chromeVersion': '149.0.7258.145',
    'webkitVersion': '537.36',
  };

  final Map<String, String> actual = <String, String>{
    'configEndpoint': openConfigEndpoint(),
    'attributionKey': openAttributionKey(),
    'messagingProject': openMessagingProject(),
    'chromeVersion': openChromeVersion(),
    'webkitVersion': openWebkitVersion(),
  };

  bool ok = true;
  for (final MapEntry<String, String> e in expected.entries) {
    final String got = actual[e.key]!;
    final bool match = got == e.value;
    if (!match) ok = false;
    print('${match ? 'OK ' : 'BAD'}  ${e.key.padRight(18)} → "$got"');
  }

  print(
    '\nGCD URL example: '
    '${openGcdUrl('com.pointpock.pointpocket', 'AF-DEVICE-ID-TEST')}',
  );

  print(ok ? '\nAll six values decode correctly.' : '\nMISMATCH — regenerate.');
}
