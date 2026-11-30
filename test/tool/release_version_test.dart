import 'package:flutter_test/flutter_test.dart';

import '../../tool/release_version.dart';

void main() {
  test('reads one authoritative app version and derives the Git tag', () {
    final version = ReleaseVersion.fromPubspec(
      'name: no_lean\nversion: 1.1.0+2\n',
    );
    expect(version.name, '1.1.0');
    expect(version.build, 2);
    expect(version.tag, 'v1.1.0+2');
  });

  test('rejects missing, duplicate, or malformed versions', () {
    for (final text in [
      'name: no_lean\n',
      'version: 1.0.0+1\nversion: 1.1.0+2\n',
    ]) {
      expect(() => ReleaseVersion.fromPubspec(text), throwsFormatException);
    }
    for (final version in [
      '1.0.0',
      '1.0.0+0',
      '01.0.0+1',
      '1.0.0+2100000001',
      '1.8.0-beta..1+22700',
      '1.8.0-beta.01+22700',
      '1.8.0-01+22700',
      '1.8.0-beta_1+22700',
      '1.8.0-beta.+22700',
    ]) {
      expect(() => ReleaseVersion.parse(version), throwsFormatException);
    }
  });

  test(
    'reads the installed beta without changing its public name or build',
    () {
      final version = ReleaseVersion.parse('1.8.0-beta.1+22700');
      expect(version.name, '1.8.0-beta.1');
      expect(version.prerelease, 'beta.1');
      expect(version.build, 22700);
      expect(version.tag, 'v1.8.0-beta.1+22700');
    },
  );

  test('prerelease ordering follows identifiers rather than text sorting', () {
    final versions = [
      '1.8.0-alpha+1',
      '1.8.0-alpha.1+2',
      '1.8.0-alpha.beta+3',
      '1.8.0-beta+4',
      '1.8.0-beta.2+5',
      '1.8.0-beta.11+6',
      '1.8.0-rc.1+7',
      '1.8.0+8',
    ].map(ReleaseVersion.parse).toList();
    for (var i = 0; i < versions.length; i++) {
      for (var j = i + 1; j < versions.length; j++) {
        expect(versions[i].compareTo(versions[j]), lessThan(0));
        expect(versions[j].compareTo(versions[i]), greaterThan(0));
      }
    }
    expect(
      ReleaseVersion.parse(
        '1.8.0-beta.2+10',
      ).compareTo(ReleaseVersion.parse('1.8.0-beta.2+11')),
      0,
    );
  });

  test('a beta cannot replace a stable release even with a higher build', () {
    expect(
      () => ReleaseVersion.parse(
        '1.8.0-beta.3+30000',
      ).requireNewerThan(ReleaseVersion.parse('1.8.0+22700')),
      throwsStateError,
    );
  });

  test(
    'beta increments and promotion reserve codes above distributed ABIs',
    () {
      final beta = ReleaseVersion.parse('1.8.0-beta.1+22700');
      expect(
        beta.bump('prerelease', highestBuild: 26700).toString(),
        '1.8.0-beta.2+26701',
      );
      expect(
        beta.bump('build', highestBuild: 26700).toString(),
        '1.8.0-beta.1+26701',
      );
      expect(
        beta.bump('release', highestBuild: 26700).toString(),
        '1.8.0+26701',
      );
      expect(
        ReleaseVersion.parse(
          '1.8.0-beta+1',
        ).bump('prerelease', highestBuild: 1).name,
        '1.8.0-beta.1',
      );
      expect(
        () =>
            ReleaseVersion.parse('1.8.0+1').bump('prerelease', highestBuild: 1),
        throwsStateError,
      );
    },
  );

  test('legacy buildless tags read their immutable pubspecs', () async {
    final sources = {
      'v1.2.0+4': 'version: 1.2.0+4\n',
      // The historical display tag and pubspec did not always share a name.
      'v1.3.0-test.1': 'version: 1.3.0+4005\n',
      'v1.8.0-beta.1': 'version: 1.8.0-beta.1+22700\n',
    };
    final reads = <String>[];
    final releases = await readTaggedReleases((args) async {
      if (args.first == 'tag') return sources.keys.join('\n');
      expect(args.first, 'show');
      final ref = args[1].replaceFirst(':pubspec.yaml', '');
      reads.add(ref);
      return sources[ref]!;
    });
    expect(reads, sources.keys.toList());
    expect(releases.last.tag, 'v1.8.0-beta.1');
    expect(releases.last.version.build, 22700);
    expect(
      () => ReleaseVersion.parse(
        '1.6.1+14401',
      ).requireNewerThan(releases.last.version),
      throwsStateError,
    );
  });

  test('damaged or mismatched release sources fail closed', () async {
    for (final source in ['name: no_lean\n', 'version: 1.2.0+5\n']) {
      await expectLater(
        readTaggedReleases((args) async {
          if (args.first == 'tag') return 'v1.2.0+4';
          return source;
        }),
        throwsA(anyOf(isA<FormatException>(), isA<StateError>())),
      );
    }
    await expectLater(
      readTaggedReleases((args) async {
        if (args.first == 'tag') return 'v1.8.0-beta.1';
        throw StateError('Cannot read the tagged source');
      }),
      throwsStateError,
    );
  });

  test('a newer public version cannot reuse or lower the Android build', () {
    final previous = ReleaseVersion.parse('1.0.0+10');
    for (final value in ['1.1.0+9', '2.0.0+10']) {
      expect(
        () => ReleaseVersion.parse(value).requireNewerThan(previous),
        throwsStateError,
      );
    }
  });

  test('a larger build cannot lower the public version', () {
    final previous = ReleaseVersion.parse('1.10.0+10');
    expect(
      () => ReleaseVersion.parse('1.9.0+11').requireNewerThan(previous),
      throwsStateError,
    );
  });

  test('rebuilds keep the public version and advance the build', () {
    ReleaseVersion.parse(
      '1.0.0+11',
    ).requireNewerThan(ReleaseVersion.parse('1.0.0+10'));
  });

  test('all bump levels reserve a build above every known release', () {
    final previous = ReleaseVersion.parse('1.2.3+4');
    for (final entry in {
      'build': '1.2.3+13',
      'patch': '1.2.4+13',
      'minor': '1.3.0+13',
      'major': '2.0.0+13',
    }.entries) {
      expect(
        previous.bump(entry.key, highestBuild: 12).toString(),
        entry.value,
      );
    }
  });

  test('build numbers cannot wrap around the Android limit', () {
    expect(
      () => ReleaseVersion.parse(
        '1.0.0+2100000000',
      ).bump('patch', highestBuild: 1),
      throwsFormatException,
    );
  });
}
