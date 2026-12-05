#!/usr/bin/env bash
# Create a temporary Flutter host outside the repository. Generate the intermediate
# representation, typed controller, and native widget sources, then analyze and test
# the host.
#
# tool/reproduce_host.sh [--build] [--example=counter
# --example=order] [host-directory]
#
# The default host directory is a new temporary directory. With --build, build the
# debug APK when the Android SDK is available and the simulator app when Xcode is
# available. See qa/e2e/ for home screen tests.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD=0
if [ "${1:-}" = "--build" ]; then BUILD=1; shift; fi
EXAMPLE="counter"
for arg in "$@"; do
  case "$arg" in --example=*) EXAMPLE="${arg#--example=}" ;; esac
done
ARGS=(); for a in "$@"; do case "$a" in --*) ;; *) ARGS+=("$a");; esac; done

if [ "$EXAMPLE" = "order" ]; then
  PROJECT="fnw_order_host"
  APP_GROUP="group.dev.openbot.fnwOrderHost"
  ANDROID_PKG="dev.openbot.fnwexample.fnw_order_host"
  DEF_SRC="example/order/lib/order_widget_definition.dart"
  DEF_NAME="order_widget_definition.dart"
  SRC_DIR="example/order/lib"
  TEST_SRC="example/order/test/order_app_test.dart"
  TEST_NAME="order_app_test.dart"
  IT_SRC="example/order/integration_test/order_integration_test.dart"
else
  PROJECT="fnw_counter_host"
  APP_GROUP="group.dev.openbot.fnwCounterHost"
  ANDROID_PKG="dev.openbot.fnwexample.fnw_counter_host"
  DEF_SRC="example/lib/counter_widget_definition.dart"
  DEF_NAME="counter_widget_definition.dart"
  SRC_DIR="example/lib"
  TEST_SRC="example/test/widget_test.dart"
  TEST_NAME="widget_test.dart"
  IT_SRC="example/integration_test/plugin_integration_test.dart"
fi
HOST_DIR="${ARGS[0]:-$(mktemp -d)/$PROJECT}"

echo "== Temporary host: $HOST_DIR"
if [ -e "$HOST_DIR" ]; then echo "error: $HOST_DIR already exists" >&2; exit 2; fi

echo "== flutter create"
flutter create --org dev.openbot.fnwexample --project-name "$PROJECT" \
  --platforms android,ios "$HOST_DIR" >/dev/null

echo "== Host pubspec (local plugin dependency and material_ui)"
cat > "$HOST_DIR/pubspec.yaml" <<PUBSPEC
name: $PROJECT
description: Temporary host for the flutter_home_widget_native 0.1.0 example.
publish_to: none
version: 0.1.0

environment:
  sdk: ^3.14.0

dependencies:
  flutter:
    sdk: flutter
  material_ui: ^1.1.0
  cupertino_icons: ^1.0.8
  flutter_home_widget_native:
    path: $REPO_ROOT

dev_dependencies:
  flutter_test:
    sdk: flutter
  integration_test:
    sdk: flutter
  flutter_lints: ^6.0.0

flutter:
  uses-material-design: true
PUBSPEC

echo "== Copy example Dart sources"
# Copy top-level Dart files from the example. The generated subdirectory is populated
# separately.
for f in "$REPO_ROOT/$SRC_DIR/"*.dart; do
  cp "$f" "$HOST_DIR/lib/"
done
mkdir -p "$HOST_DIR/test" "$HOST_DIR/integration_test"
# Remove the default flutter create test, which expects MyApp. Each example supplies
# its own test.
rm -f "$HOST_DIR/test/widget_test.dart"
cp "$REPO_ROOT/$TEST_SRC" "$HOST_DIR/test/$TEST_NAME"
cp "$REPO_ROOT/$IT_SRC" "$HOST_DIR/integration_test/"
# Rewrite the templates’ relative imports to package imports inside the temporary
# host.
for f in "$HOST_DIR/test/"*.dart "$HOST_DIR/integration_test/"*.dart; do
  sed -i '' "s|import '../lib/|import 'package:$PROJECT/|g" "$f"
done

echo "== fnw generate (IR, typed controller, and native sources)"
(cd "$REPO_ROOT" && dart run bin/fnw.dart generate "$HOST_DIR/lib/$DEF_NAME" \
  --app-group "$APP_GROUP" --android-package "$ANDROID_PKG")

NATIVE_DIR="$HOST_DIR/lib/generated/native"

echo "== Integrate generated Android sources"
cp -R "$NATIVE_DIR/android/app/src/main/kotlin/"* "$HOST_DIR/android/app/src/main/kotlin/"
cp -R "$NATIVE_DIR/android/app/src/main/res/"* "$HOST_DIR/android/app/src/main/res/"
dart "$REPO_ROOT/tool/host_patch.dart" android "$HOST_DIR"


# The offline example needs no cleartext exception. For an explicit ORDER_SERVER_URL,
# HTTPS requires INTERNET in release builds. HTTP also needs a network security
# configuration scoped to the endpoint host.
if [ "$EXAMPLE" = "order" ] && [ -n "${ORDER_SERVER_URL:-}" ]; then
  SERVER_HOST=$(printf '%s' "$ORDER_SERVER_URL" | sed -E 's|^https?://([^:/]+).*|\1|')
  SCHEME=$(printf '%s' "$ORDER_SERVER_URL" | sed -E 's|^([A-Za-z]+)://.*|\1|')
  dart "$REPO_ROOT/tool/host_patch.dart" internet "$HOST_DIR"
  if [ "$SCHEME" = "http" ]; then
    mkdir -p "$HOST_DIR/android/app/src/main/res/xml"
    cat > "$HOST_DIR/android/app/src/main/res/xml/network_security_config.xml" <<NSC
<?xml version="1.0" encoding="utf-8"?>
<!-- Development-only HTTP for the order example. Allow cleartext
     only for the host explicitly configured in ORDER_SERVER_URL. -->
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">$SERVER_HOST</domain>
    </domain-config>
</network-security-config>
NSC
    dart "$REPO_ROOT/tool/host_patch.dart" nsc-manifest "$HOST_DIR"
  fi
fi

echo "== Copy generated iOS sources"
EXT_NAME="$(ls "$NATIVE_DIR/ios" | grep -v -e '\.entitlements' -e 'INTEGRATION' | head -1)"
mkdir -p "$HOST_DIR/ios/$EXT_NAME"
cp "$NATIVE_DIR/ios/$EXT_NAME/"* "$HOST_DIR/ios/$EXT_NAME/"
cp "$NATIVE_DIR/ios/App.entitlements" "$HOST_DIR/ios/App.entitlements"

echo "== Set up the Xcode target (tool/ios_wire_widget_extension.rb)"
if ruby -e 'require "xcodeproj"; require "plist"' 2>/dev/null; then
  ruby "$REPO_ROOT/tool/ios_wire_widget_extension.rb" "$HOST_DIR/ios" "$EXT_NAME" "$APP_GROUP"
else
  echo "Warning: xcodeproj or plist is missing. Complete the target setup"
  echo "       using generated/native/ios/INTEGRATION.md."
fi

echo "== Check the host: pub get, analyze, test"
(cd "$HOST_DIR" && flutter pub get >/dev/null && dart analyze && flutter test)

if [ "$BUILD" = "1" ]; then
  # The macOS java stub may have no JVM. Fall back to Homebrew OpenJDK when no
  # working JDK is available.
  if ! java -version >/dev/null 2>&1; then
    BREW_JDK="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
    if [ -z "${JAVA_HOME:-}" ] && [ -x "$BREW_JDK/bin/java" ]; then
      export JAVA_HOME="$BREW_JDK"
    fi
  fi
  if ! java -version >/dev/null 2>&1 && [ -z "${JAVA_HOME:-}" ]; then
    echo "Warning: Gradle requires JDK 17+ (JAVA_HOME or java on PATH)."
    echo "       Skipping the APK build."
  elif ls "$HOME/Library/Android/sdk/platform-tools/adb" >/dev/null 2>&1; then
    echo "== flutter build apk --debug"
    if [ "$EXAMPLE" = "order" ] && [ -n "${ORDER_SERVER_URL:-}" ]; then
    (cd "$HOST_DIR" && flutter build apk --debug --dart-define=ORDER_SERVER_URL="$ORDER_SERVER_URL")
  else
    (cd "$HOST_DIR" && flutter build apk --debug)
  fi
  fi
  # Use a process-local DEVELOPER_DIR when Xcode is installed under
  # /Applications/Xcode.app.
  XCODE_DIR="/Applications/Xcode.app/Contents/Developer"
  if [ -d "$XCODE_DIR" ]; then
    echo "== flutter build ios --simulator --no-codesign (process-local DEVELOPER_DIR)"
    if [ "$EXAMPLE" = "order" ] && [ -n "${ORDER_SERVER_URL:-}" ]; then
      (cd "$HOST_DIR" && DEVELOPER_DIR="$XCODE_DIR" flutter build ios --simulator --no-codesign --dart-define=ORDER_SERVER_URL="$ORDER_SERVER_URL")
    else
      (cd "$HOST_DIR" && DEVELOPER_DIR="$XCODE_DIR" flutter build ios --simulator --no-codesign)
    fi
    APPEX="$(find "$HOST_DIR/build/ios" -path "*Runner.app/PlugIns/$EXT_NAME.appex" -maxdepth 4 -print -quit 2>/dev/null)"
    if [ -d "$APPEX" ]; then
      echo "Verified embedded extension at $APPEX"
    else
      echo "error: Runner.app/PlugIns/$EXT_NAME.appex missing after build" >&2
      exit 1
    fi
  else
    echo "Warning: Xcode not found at /Applications/Xcode.app."
    echo "       Skipping the iOS build. For manual extension setup, see"
    echo "       generated/native/ios/INTEGRATION.md."
  fi
fi

echo
echo "HOST READY: $HOST_DIR"
echo "  - Flutter app: flutter run (with the platform toolchain installed)"
echo "  - Widget acceptance tests: qa/e2e/ in the repository"
