// =====================================================================
// UPDATE_CHECKER.DART
// Fetches a public version.json from GitHub (raw.githubusercontent.com)
// on app startup and compares it against the app's own built-in version
// number. If a newer version is available, the caller shows a dialog
// pointing to the GitHub Releases page.
//
// Expected version.json shape (hosted in the PUBLIC release repo):
// {
//   "latest_version": "1.1.0",
//   "release_url": "https://github.com/USER/REPO/releases/latest"
// }
// =====================================================================

import 'dart:convert';
import 'package:http/http.dart' as http;

/// Bump this manually each time you cut a new release, to match the
/// "latest_version" you publish in version.json for that release.
const String kAppVersion = '1.3.0';

// TODO: ganti dengan URL raw GitHub repo PUBLIK Anda (tempat APK rilis).
// Contoh: https://raw.githubusercontent.com/USERNAME/REPO/main/version.json
const String kVersionCheckUrl =
    'https://raw.githubusercontent.com/princeryan87/saham-screener-releases/main/version.json';

class UpdateInfo {
  final String latestVersion;
  final String releaseUrl;

  const UpdateInfo({required this.latestVersion, required this.releaseUrl});
}

class UpdateChecker {
  final http.Client _client;

  UpdateChecker({http.Client? client}) : _client = client ?? http.Client();

  /// Returns UpdateInfo if a newer version is available, or null if
  /// already up to date / check failed (network error, malformed JSON,
  /// URL not configured, etc.) - failures are silent by design, this
  /// check should never block or annoy the user.
  Future<UpdateInfo?> checkForUpdate() async {
    if (kVersionCheckUrl.isEmpty ||
        kVersionCheckUrl == 'PASTE_RAW_GITHUB_VERSION_JSON_URL_HERE') {
      return null;
    }

    try {
      final resp = await _client
          .get(Uri.parse(kVersionCheckUrl))
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final latest = json['latest_version'] as String?;
      final releaseUrl = json['release_url'] as String?;
      if (latest == null || releaseUrl == null) return null;

      if (_isNewer(latest, kAppVersion)) {
        return UpdateInfo(latestVersion: latest, releaseUrl: releaseUrl);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Simple semantic version comparison (major.minor.patch). Falls back
  /// to string inequality if parsing fails.
  bool _isNewer(String remote, String local) {
    try {
      final r = remote.split('.').map(int.parse).toList();
      final l = local.split('.').map(int.parse).toList();
      for (var i = 0; i < 3; i++) {
        final rv = i < r.length ? r[i] : 0;
        final lv = i < l.length ? l[i] : 0;
        if (rv != lv) return rv > lv;
      }
      return false;
    } catch (_) {
      return remote != local;
    }
  }

  void close() => _client.close();
}
