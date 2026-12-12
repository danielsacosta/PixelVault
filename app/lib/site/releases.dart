import 'dart:convert';

/// The project's GitHub Releases, as the landing shows them.
///
/// They are read once, when the site is built (`site.yml` asks the GitHub
/// API and passes the answer as `PV_RELEASES`), so a visitor's browser never
/// calls GitHub just to open the page.
class SiteRelease {
  const SiteRelease({
    required this.tag,
    required this.name,
    required this.published,
    required this.page,
    required this.commit,
    this.notes = '',
    this.files = const [],
    this.prerelease = false,
  });

  final String tag;
  final String name;
  final DateTime published;
  final Uri page;

  /// Full commit id the release was built from ('' if unknown).
  final String commit;
  final String notes;
  final List<ReleaseFile> files;

  /// A test build ("apk"), not a version: the landing leaves it out.
  final bool prerelease;

  /// "1.0.0" for a numbered tag (`v1.0.0`), else the commit, else the tag.
  String get version {
    final m = RegExp(r'^v?(\d+\.\d+\.\d+\S*)$').firstMatch(tag);
    if (m != null) return m.group(1)!;
    return shortCommit.isNotEmpty ? shortCommit : tag;
  }

  String get shortCommit => commit.length >= 7 ? commit.substring(0, 7) : commit;

  /// The Android package, if the release has one.
  ReleaseFile? get apk => files.where((f) => f.name.toLowerCase().endsWith('.apk')).firstOrNull;

  /// Parses one entry of `GET /repos/{owner}/{repo}/releases`.
  static SiteRelease? fromGitHub(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final tag = json['tag_name'], url = json['html_url'], at = json['published_at'];
    if (tag is! String || url is! String || at is! String) return null;
    final published = DateTime.tryParse(at), page = Uri.tryParse(url);
    if (published == null || page == null) return null;
    final assets = json['assets'];
    final commit = json['target_commitish'];
    return SiteRelease(
      tag: tag,
      name: json['name'] is String && (json['name']! as String).isNotEmpty ? json['name']! as String : tag,
      published: published.toUtc(),
      page: page,
      commit: commit is String && RegExp(r'^[0-9a-f]{7,40}$').hasMatch(commit) ? commit : '',
      notes: json['body'] is String ? json['body']! as String : '',
      files: [if (assets is List) ...assets.map(ReleaseFile.fromGitHub).nonNulls],
      prerelease: json['prerelease'] == true,
    );
  }

  /// Parses the whole list, newest first. Drafts, test builds (prereleases)
  /// and anything unreadable are left out; bad JSON gives an empty list.
  static List<SiteRelease> parseAll(String source) {
    if (source.trim().isEmpty) return const [];
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    final out = [
      for (final r in json)
        if (!(r is Map && (r['draft'] == true || r['prerelease'] == true))) ?fromGitHub(r),
    ]..sort((a, b) => b.published.compareTo(a.published));
    return out;
  }
}

class ReleaseFile {
  const ReleaseFile({required this.name, required this.bytes, required this.url, this.downloads = 0});

  final String name;
  final int bytes;
  final Uri url;
  final int downloads;

  static ReleaseFile? fromGitHub(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final name = json['name'], size = json['size'], url = json['browser_download_url'];
    if (name is! String || size is! int || url is! String) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final n = json['download_count'];
    return ReleaseFile(name: name, bytes: size, url: uri, downloads: n is int ? n : 0);
  }

  /// "83 MB", "640 KB".
  String get size => bytes >= 1 << 20 ? '${(bytes / (1 << 20)).round()} MB' : '${(bytes / 1024).ceil()} KB';
}

const _months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// "11 dic 2026".
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
