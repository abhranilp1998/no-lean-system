import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Intent has independent Android identity and no recovery components',
    () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('applicationId = "dev.abhranilpaul.intent"'));
      final original = File('../../android/app/build.gradle.kts')
          .readAsStringSync();
      expect(original, contains('applicationId = "com.nolean.no_lean"'));
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:label="Intent"'));
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:name=".FocusRestrictionService"'));
      expect(manifest, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
      expect(manifest, isNot(contains('BIND_ACCESSIBILITY_SERVICE')));
      expect(manifest, isNot(contains('com.nolean')));
      expect(manifest, isNot(contains('<receiver')));
      final sources = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      for (final file in sources) {
        final source = file.readAsStringSync();
        expect(source, isNot(contains('package:no_lean/')), reason: file.path);
        expect(
          source,
          isNot(contains("MethodChannel('no_lean/")),
          reason: file.path,
        );
        expect(
          source,
          isNot(contains('recovery/current.json')),
          reason: file.path,
        );
      }
    },
  );
}
