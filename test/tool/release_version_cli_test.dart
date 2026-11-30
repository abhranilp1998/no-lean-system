import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final script = File('tool/release_version.dart').absolute.path;
  final sdk = Platform.environment['FLUTTER_ROOT'];
  final dartName = Platform.isWindows ? 'dart.exe' : 'dart';
  final dart = sdk == null ? dartName : '$sdk/bin/cache/dart-sdk/bin/$dartName';
  late Directory repo;

  Future<void> git(List<String> args) async {
    final result = await Process.run('git', args, workingDirectory: repo.path);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  }

  Future<void> writeVersion(String version) => File(
    '${repo.path}/pubspec.yaml',
  ).writeAsString('name: fixture\nversion: $version\n');

  Future<ProcessResult> run(List<String> args) =>
      Process.run(dart, [script, ...args], workingDirectory: repo.path);

  setUp(() async {
    repo = await Directory.systemTemp.createTemp('no-lean-release-test-');
    await git(['init', '--quiet']);
    await writeVersion('1.8.0-beta.1+22700');
    await git(['add', 'pubspec.yaml']);
    await git([
      '-c',
      'user.name=Release test',
      '-c',
      'user.email=release-test@example.invalid',
      'commit',
      '--quiet',
      '-m',
      'Synthetic beta source',
    ]);
    await git(['tag', 'v1.8.0-beta.1']);
  });
  tearDown(() => repo.delete(recursive: true));

  test('an older main cannot pass after the buildless beta tag', () async {
    await writeVersion('1.6.1+14401');
    final result = await run(['check']);
    expect(result.exitCode, 1);
    expect(result.stderr, contains('22700'));
  });

  test('checks an existing legacy tag against its source and commit', () async {
    expect((await run(['check', '--tag=v1.8.0-beta.1'])).exitCode, 0);
    await writeVersion('1.8.0-beta.2+26701');
    final result = await run(['check', '--tag=v1.8.0-beta.1']);
    expect(result.exitCode, 1);
    expect(result.stderr, contains('must contain pubspec'));
  });

  test(
    'reserves the next beta above an actual distributed code floor',
    () async {
      final bumped = await run([
        'bump',
        'prerelease',
        '--highest-distributed-build=26700',
      ]);
      expect(bumped.exitCode, 0, reason: '${bumped.stderr}');
      expect(
        await File('${repo.path}/pubspec.yaml').readAsString(),
        contains('version: 1.8.0-beta.2+26701'),
      );
      final checked = await run([
        'check',
        '--base-ref=HEAD',
        '--highest-distributed-build=26700',
      ]);
      expect(checked.exitCode, 0, reason: '${checked.stderr}');
    },
  );

  test(
    'a source-newer build still cannot undercut a distributed ABI',
    () async {
      await writeVersion('1.8.0-beta.2+22701');
      final result = await run(['check', '--highest-distributed-build=26700']);
      expect(result.exitCode, 1);
      expect(result.stderr, contains('distributed APK code 26700'));
    },
  );

  test(
    'invalid options and distribution floors cannot mutate pubspec',
    () async {
      final original = await File('${repo.path}/pubspec.yaml').readAsString();
      for (final options in [
        ['--highest-distributed-build=0'],
        ['--highest-distributed-build=-1'],
        ['--highest-distributed-build=2100000001'],
        [
          '--highest-distributed-build=26700',
          '--highest-distributed-build=26700',
        ],
        ['--unexpected'],
      ]) {
        final result = await run(['bump', 'prerelease', ...options]);
        expect(result.exitCode, 1);
        expect(
          await File('${repo.path}/pubspec.yaml').readAsString(),
          original,
        );
      }
    },
  );

  test(
    'a canonical tag disagreeing with its source stops allocation',
    () async {
      await git(['tag', 'v1.8.0+22700']);
      final result = await run(['bump', 'prerelease']);
      expect(result.exitCode, 1);
      expect(result.stderr, contains('disagrees with its pubspec'));
    },
  );
}
