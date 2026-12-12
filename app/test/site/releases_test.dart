import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/site/releases.dart';

Map<String, Object?> release(String tag, String at, {List<Object?> assets = const [], Object? commit, bool draft = false, Object? name}) => {
  'tag_name': tag,
  'name': name ?? 'PixelVault $tag',
  'html_url': 'https://github.com/o/r/releases/tag/$tag',
  'published_at': at,
  'target_commitish': commit ?? '744fe91605146eeaa6024724c908dd7890a8d114',
  'body': 'Notas',
  'draft': draft,
  'assets': assets,
};

Map<String, Object?> asset(String name, int size) => {'name': name, 'size': size, 'browser_download_url': 'https://x/$name', 'download_count': 3};

void main() {
  test('reads what the GitHub API returns, newest first', () {
    final all = SiteRelease.parseAll(
      jsonEncode([
        release('v1', '2026-10-01T10:00:00Z', assets: [asset('notes.txt', 900)]),
        release('apk', '2026-12-11T17:33:10Z', assets: [asset('readme.md', 10), asset('PixelVault-744fe91.APK', 86521846)]),
        release('draft', '2026-12-12T00:00:00Z', draft: true),
      ]),
    );
    expect(all.map((r) => r.tag), ['apk', 'v1']);
    final apk = all.first.apk!;
    expect((apk.name, apk.size, apk.downloads, apk.url.toString()), ('PixelVault-744fe91.APK', '83 MB', 3, 'https://x/PixelVault-744fe91.APK'));
    expect(all.first.shortCommit, '744fe91');
    expect(all.first.notes, 'Notas');
    expect(all.first.published, DateTime.utc(2026, 12, 11, 17, 33, 10));
    expect(all.last.apk, isNull);
    expect(all.last.files.single.size, '1 KB');
  });

  test('anything unreadable is left out instead of breaking the page', () {
    expect(SiteRelease.parseAll(''), isEmpty);
    expect(SiteRelease.parseAll('not json'), isEmpty);
    expect(SiteRelease.parseAll('{"a": 1}'), isEmpty);
    expect(SiteRelease.fromGitHub('x'), isNull);
    expect(SiteRelease.fromGitHub({'tag_name': 'a'}), isNull);
    expect(SiteRelease.fromGitHub({...release('a', 'yesterday')}), isNull);
    expect(ReleaseFile.fromGitHub({'name': 'a', 'size': '1'}), isNull);
    expect(ReleaseFile.fromGitHub(1), isNull);
    // A branch name is not a commit, and an empty name falls back to the tag.
    final r = SiteRelease.fromGitHub(release('t', '2026-01-02T00:00:00Z', commit: 'main', name: '', assets: [1, asset('a.apk', 2048)]))!;
    expect((r.commit, r.shortCommit, r.name, r.files.length), ('', '', 't', 1));
  });

  test('dates are short and in Spanish', () {
    expect(shortDate(DateTime.utc(2026, 12, 11)), '11 dic 2026');
    expect(shortDate(DateTime.utc(2027, 1, 3)), '3 ene 2027');
  });
}
