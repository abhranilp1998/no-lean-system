import 'dart:io';

/// App releases are independent of recovery-state and backup schema versions.
class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(
    this.major,
    this.minor,
    this.patch,
    this.build, {
    this.prerelease,
  });

  final int major;
  final int minor;
  final int patch;
  final int build;
  final String? prerelease;
  static const maxBuild = 2100000000;

  factory ReleaseVersion.parse(String input) {
    final match = RegExp(
      r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?\+([1-9]\d*)$',
    ).firstMatch(input);
    if (match == null) {
      throw FormatException(
        'Expected MAJOR.MINOR.PATCH[-PRERELEASE]+BUILD, got $input.',
      );
    }
    final prerelease = match.group(4);
    if (prerelease != null &&
        prerelease
            .split('.')
            .any(
              (part) =>
                  _numeric(part) && part.length > 1 && part.startsWith('0'),
            )) {
      throw const FormatException(
        'Numeric prerelease identifiers cannot have leading zeroes.',
      );
    }
    final build = int.parse(match.group(5)!);
    if (build > maxBuild) {
      throw const FormatException('Build number exceeds the Android limit.');
    }
    return ReleaseVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      build,
      prerelease: prerelease,
    );
  }

  factory ReleaseVersion.fromPubspec(String content) {
    final matches = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).allMatches(content);
    if (matches.length != 1) {
      throw const FormatException('pubspec.yaml needs exactly one version.');
    }
    return ReleaseVersion.parse(matches.single.group(1)!);
  }

  String get _coreName => '$major.$minor.$patch';
  String get name => '$_coreName${prerelease == null ? '' : '-$prerelease'}';
  String get tag => 'v$this';

  @override
  String toString() => '$name+$build';

  /// Compare the public version; build ordering is checked separately.
  @override
  int compareTo(ReleaseVersion other) {
    for (final pair in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
    ]) {
      final difference = pair.$1.compareTo(pair.$2);
      if (difference != 0) return difference;
    }
    final own = prerelease;
    final prior = other.prerelease;
    if (own == prior) return 0;
    if (own == null) return 1;
    if (prior == null) return -1;
    final left = own.split('.');
    final right = prior.split('.');
    for (var i = 0; i < left.length && i < right.length; i++) {
      final a = left[i];
      final b = right[i];
      if (a == b) continue;
      final aNumeric = _numeric(a);
      final bNumeric = _numeric(b);
      if (aNumeric && bNumeric) {
        return BigInt.parse(a).compareTo(BigInt.parse(b));
      }
      if (aNumeric != bNumeric) return aNumeric ? -1 : 1;
      return a.compareTo(b);
    }
    return left.length.compareTo(right.length);
  }

  void requireNewerThan(ReleaseVersion previous) {
    if (compareTo(previous) < 0 || build <= previous.build) {
      throw StateError(
        '$this must not lower the app version and must use a build number '
        'greater than ${previous.build} (previous: $previous).',
      );
    }
  }

  ReleaseVersion bump(String part, {required int highestBuild}) {
    final nextBuild = (highestBuild > build ? highestBuild : build) + 1;
    final nextName = switch (part) {
      'build' => name,
      'patch' => '$major.$minor.${patch + 1}',
      'minor' => '$major.${minor + 1}.0',
      'major' => '${major + 1}.0.0',
      'prerelease' => _nextPrerelease(),
      'release' when prerelease != null => _coreName,
      _ => throw ArgumentError(
        'Choose build, patch, minor, major, prerelease, or release '
        '(promotion requires a prerelease).',
      ),
    };
    return ReleaseVersion.parse('$nextName+$nextBuild');
  }

  String _nextPrerelease() {
    final current = prerelease;
    if (current == null) {
      throw StateError('Set a prerelease version before incrementing it.');
    }
    final parts = current.split('.');
    if (_numeric(parts.last)) {
      parts[parts.length - 1] = '${BigInt.parse(parts.last) + BigInt.one}';
    } else {
      parts.add('1');
    }
    return '$_coreName-${parts.join('.')}';
  }

  static bool _numeric(String value) => RegExp(r'^\d+$').hasMatch(value);
}

class TaggedRelease {
  const TaggedRelease(this.tag, this.version);

  final String tag;
  final ReleaseVersion version;
}

/// Legacy tags often omit BUILD, or name a test release differently from its
/// pubspec. Read the immutable source rather than silently ignoring those APKs.
/// A broken/mismatched source tag fails closed so a candidate cannot undercut it.
Future<List<TaggedRelease>> readTaggedReleases(
  Future<String> Function(List<String>) git,
) async {
  final tags = await git(['tag', '--list', 'v*']);
  final releases = <TaggedRelease>[];
  for (final tag in tags.split('\n').where((tag) => tag.isNotEmpty)) {
    final version = ReleaseVersion.fromPubspec(
      await git(['show', '$tag:pubspec.yaml']),
    );
    if (tag.contains('+') &&
        ReleaseVersion.parse(tag.substring(1)).toString() !=
            version.toString()) {
      throw StateError('Tag $tag disagrees with its pubspec version $version.');
    }
    releases.add(TaggedRelease(tag, version));
  }
  return releases;
}

Future<String> _git(List<String> arguments) async {
  final result = await Process.run('git', arguments);
  if (result.exitCode != 0) {
    throw StateError('git ${arguments.join(' ')} failed: ${result.stderr}');
  }
  return (result.stdout as String).trim();
}

Future<void> main(List<String> arguments) async {
  try {
    if (arguments.isEmpty ||
        !['check', 'bump', 'tag'].contains(arguments.first)) {
      throw ArgumentError(
        'Usage: dart tool/release_version.dart '
        'check [--base-ref=REF] [--tag=TAG] | '
        'bump build|patch|minor|major|prerelease|release | tag '
        '[--highest-distributed-build=CODE]',
      );
    }
    var distributedBuild = 0;
    final args = <String>[];
    for (final argument in arguments) {
      if (argument.startsWith('--highest-distributed-build=')) {
        final raw = argument.substring('--highest-distributed-build='.length);
        if (distributedBuild != 0 || !RegExp(r'^[1-9]\d*$').hasMatch(raw)) {
          throw ArgumentError('Provide one positive distributed APK build.');
        }
        distributedBuild = int.parse(raw);
        if (distributedBuild > ReleaseVersion.maxBuild) {
          throw ArgumentError(
            'Distributed APK build exceeds the Android limit.',
          );
        }
      } else {
        args.add(argument);
      }
    }
    final pubspec = File('pubspec.yaml');
    final content = await pubspec.readAsString();
    var version = ReleaseVersion.fromPubspec(content);
    final releases = await readTaggedReleases(_git);
    final command = args.first;

    if (command == 'bump') {
      if (args.length != 2) throw ArgumentError('Specify a bump level.');
      final highest = releases.fold<int>(
        distributedBuild > version.build ? distributedBuild : version.build,
        (best, release) =>
            release.version.build > best ? release.version.build : best,
      );
      version = version.bump(args[1], highestBuild: highest);
      for (final release in releases) {
        version.requireNewerThan(release.version);
      }
      await pubspec.writeAsString(
        content.replaceFirst(
          RegExp(r'^version:[^\r\n]*', multiLine: true),
          'version: $version',
        ),
      );
      stdout.writeln('Prepared $version in pubspec.yaml; no tag was created.');
      return;
    }

    String? checkedTag;
    for (final argument in args.skip(1)) {
      if (command == 'check' && argument.startsWith('--base-ref=')) {
        final ref = argument.substring('--base-ref='.length);
        final commit = await _git([
          'rev-parse',
          '--verify',
          '--end-of-options',
          '$ref^{commit}',
        ]);
        final previous = ReleaseVersion.fromPubspec(
          await _git(['show', '$commit:pubspec.yaml']),
        );
        version.requireNewerThan(previous);
      } else if (command == 'check' && argument.startsWith('--tag=')) {
        checkedTag = argument.substring('--tag='.length);
        final tagged = releases.where((r) => r.tag == checkedTag).firstOrNull;
        if (tagged == null || tagged.version.toString() != version.toString()) {
          throw StateError('Tag $checkedTag must contain pubspec $version.');
        }
        final tagCommit = await _git(['rev-parse', '$checkedTag^{commit}']);
        if (tagCommit != await _git(['rev-parse', 'HEAD'])) {
          throw StateError('The tag must identify the checked-out commit.');
        }
      } else {
        throw ArgumentError('Unsupported argument: $argument');
      }
    }
    for (final release in releases) {
      if (release.tag == checkedTag) continue;
      version.requireNewerThan(release.version);
    }
    if (version.build <= distributedBuild) {
      throw StateError(
        '$version must use a build greater than distributed APK code '
        '$distributedBuild (including ABI offsets and manual overrides).',
      );
    }

    if (command == 'tag') {
      if (await _git(['branch', '--show-current']) != 'main') {
        throw StateError('Create release tags from reviewed main only.');
      }
      if ((await _git(['status', '--porcelain'])).isNotEmpty) {
        throw StateError('Commit the release changes before creating a tag.');
      }
      await _git(['tag', '-a', version.tag, '-m', 'NO LEAN $version']);
      stdout.writeln('Created ${version.tag} locally. Nothing was pushed.');
    } else {
      stdout.writeln('Release version OK: $version (${version.tag}).');
    }
  } catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
