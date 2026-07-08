// ============================================================
// LEGAL BINDING — public, non-sensitive URLs
// ============================================================
// These strings ship as plaintext in the APK on purpose:
//   • The native game menu shows a Privacy Policy button that opens
//     the URL directly — reviewers expect this and encoded values
//     would look evasive.
//   • Google Play policies require a public Support URL.
//
// Each URL must:
//   • be reachable (returning 200) at review time,
//   • match the value entered in the Play Console listing,
//   • live on THIS project's own domain — never share a legal
//     domain between two apps in the same developer account.
// ============================================================

class LegalBinding {
  LegalBinding._();

  static const String homeUrl = 'https://pointpockket.com';
  static const String privacyUrl =
      'https://pointpockket.com/privacy-policy.html';
  static const String supportUrl = 'https://pointpockket.com/support.html';
}
