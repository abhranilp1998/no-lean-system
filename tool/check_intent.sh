#!/usr/bin/env bash
set -euo pipefail

# Run from any directory; all generated state belongs to apps/intent.
cd "$(dirname "${BASH_SOURCE[0]}")/../apps/intent"
flutter_bin="${INTENT_FLUTTER_BIN:-flutter}"
flutter_path="$(command -v "$flutter_bin")"
dart_bin="${INTENT_DART_BIN:-$(dirname "$flutter_path")/dart}"

"$flutter_bin" pub get
"$dart_bin" format --output=none --set-exit-if-changed lib test
"$flutter_bin" analyze --no-pub
"$flutter_bin" test --no-pub
# Keep Flutter tests and Android builds sequential.
"$flutter_bin" build apk --debug --no-pub
if [[ -z "${JAVA_HOME:-}" && -d "/Applications/Android Studio.app/Contents/jbr/Contents/Home" ]]; then
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
fi
(cd android && ./gradlew :app:testDebugUnitTest)
