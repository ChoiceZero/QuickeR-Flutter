// Looks for a newer stable release on GitHub.
import 'dart:convert';
import 'dart:io';

import 'app_info.dart';

/// 'v1.2.3' (or '1.2.3.4') as a list of ints, or null if it isn't a version.
List<int>? parseVersion(String version) {
  final m = RegExp(r'^v?(\d+(?:\.\d+)*)').firstMatch(version.trim());
  if (m == null) return null;
  return m.group(1)!.split('.').map(int.parse).toList();
}

/// Compares versions the way Python compares tuples.
int compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return a.length.compareTo(b.length);
}

class Release {
  const Release(this.name, this.version, this.url);
  final String name;
  final String version;
  final String url;
}

/// The newest stable release (no drafts, pre-releases or releases with
/// "Beta" in the name) out of a GitHub releases API response.
Release? latestStableRelease(List<dynamic> releases) {
  List<int>? bestVersion;
  Release? best;
  for (final r in releases.whereType<Map>()) {
    final tag = (r['tag_name'] as String?) ?? '';
    final name = (r['name'] as String?)?.isNotEmpty == true
        ? r['name'] as String
        : tag;
    if (r['draft'] == true ||
        r['prerelease'] == true ||
        name.toLowerCase().contains('beta')) {
      continue;
    }
    final v = parseVersion(tag);
    if (v == null) continue;
    if (bestVersion == null || compareVersions(v, bestVersion) > 0) {
      bestVersion = v;
      best = Release(
        name,
        tag.startsWith('v') ? tag.substring(1) : tag,
        (r['html_url'] as String?) ?? '',
      );
    }
  }
  return best;
}

Future<Release?> fetchLatestStableRelease() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.getUrl(Uri.parse(releasesApiUrl));
    req.headers
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.userAgentHeader, 'QuickeR-update-check');
    final res = await req.close().timeout(const Duration(seconds: 10));
    final body = await res.transform(utf8.decoder).join();
    return latestStableRelease(jsonDecode(body) as List<dynamic>);
  } finally {
    client.close(force: true);
  }
}

/// The newer release to offer, or null when this build is current, is a
/// development build, or the check failed.
Future<Release?> availableUpdate() async {
  final current = parseVersion(appVersion);
  if (current == null) return null; // dev build
  try {
    final latest = await fetchLatestStableRelease();
    if (latest == null || latest.url.isEmpty) return null;
    final v = parseVersion(latest.version);
    if (v == null || compareVersions(v, current) <= 0) return null;
    return latest;
  } catch (_) {
    return null;
  }
}
