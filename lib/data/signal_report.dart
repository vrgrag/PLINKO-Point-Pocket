/// Parsed response from the config gate.
///
/// Wire format from the backend: `{ ok, url, expires, message }`.
/// The fields are renamed on the Dart side but the JSON keys are
/// mapped verbatim — do not change the wire names.
class SignalReport {
  const SignalReport({
    required this.ok,
    this.target,
    this.note,
    this.expiresAt,
  });

  /// Backend `ok` — when true and [target] is non-empty, the WebView
  /// should be shown with [target].
  final bool ok;

  /// Backend `url` — the content URL to load into the WebView.
  final String? target;

  /// Backend `message` — diagnostic note (e.g. "No data").
  final String? note;

  /// Backend `expires` — unix seconds after which [target] must be
  /// refetched.
  final int? expiresAt;

  factory SignalReport.fromJson(Map<String, dynamic> map) {
    return SignalReport(
      ok: map['ok'] == true,
      target: (map['url'] is String) ? map['url'] as String : null,
      note: (map['message'] is String) ? map['message'] as String : null,
      expiresAt: (map['expires'] is int) ? map['expires'] as int : null,
    );
  }

  factory SignalReport.miss(String note) =>
      SignalReport(ok: false, note: note);

  bool get hasTarget => target != null && target!.isNotEmpty;
}
