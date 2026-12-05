#!/usr/bin/env bash
# reproduce_host.sh — ejemplo reproducible de Flutter Native Widgets 0.1.0.
#
# Monta una app host Flutter temporal FUERA del repositorio, genera con la
# CLI fnw el IR, el controlador Dart tipado y las fuentes nativas, y deja el
# host listo para compilar y probar el contador de pantalla de inicio.
#
# Uso:
#   tool/reproduce_host.sh [--build] [directorio-host]
#     --build   intenta `flutter build apk --debug` (Android SDK presente)
#               e `flutter build ios` solo si hay Xcode completo.
#     directorio-host  destino del host temporal (por defecto mktemp -d).
#
# Verificación en esta máquina: creación del host, generación determinista,
# pub get, dart analyze y flutter test del host. La compilación y la prueba
# E2E del widget siguen qa/e2e/ en una máquina con las toolchains.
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

echo "== Host temporal: $HOST_DIR"
if [ -e "$HOST_DIR" ]; then echo "error: $HOST_DIR ya existe" >&2; exit 2; fi

echo "== flutter create"
flutter create --org dev.openbot.fnwexample --project-name "$PROJECT" \
  --platforms android,ios "$HOST_DIR" >/dev/null

echo "== pubspec del host (dependencia path al plugin + material_ui)"
cat > "$HOST_DIR/pubspec.yaml" <<PUBSPEC
name: $PROJECT
description: Host temporal reproducible del contador flutter_native_widgets 0.1.0.
publish_to: none
version: 0.1.0

environment:
  sdk: ^3.14.0

dependencies:
  flutter:
    sdk: flutter
  material_ui: ^1.1.0
  cupertino_icons: ^1.0.8
  flutter_native_widgets:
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

echo "== fuentes Dart del ejemplo"
cp "$REPO_ROOT/$SRC_DIR/main.dart" "$HOST_DIR/lib/main.dart"
cp "$REPO_ROOT/$DEF_SRC" "$HOST_DIR/lib/$DEF_NAME"
if [ "$EXAMPLE" = "order" ]; then
  cp "$REPO_ROOT/example/order/lib/order_preparation.dart" "$HOST_DIR/lib/order_preparation.dart"
  cp "$REPO_ROOT/example/order/lib/order_model.dart" "$HOST_DIR/lib/order_model.dart"
fi
mkdir -p "$HOST_DIR/test" "$HOST_DIR/integration_test"
# Elimina la plantilla de test que crea flutter create (referencia MyApp);
# en el contador el cp la sobrescribe, en otros ejemplos debe quitarse.
rm -f "$HOST_DIR/test/widget_test.dart"
cp "$REPO_ROOT/$TEST_SRC" "$HOST_DIR/test/$TEST_NAME"
cp "$REPO_ROOT/$IT_SRC" "$HOST_DIR/integration_test/"
# En el repo son plantillas con imports relativos (agnósticas del host); en el
# host se reescriben a package-imports para un análisis sin infos.
for f in "$HOST_DIR/test/"*.dart "$HOST_DIR/integration_test/"*.dart; do
  sed -i '' "s|import '../lib/|import 'package:$PROJECT/|g" "$f"
done

echo "== fnw generate (IR + controlador tipado + fuentes nativas)"
(cd "$REPO_ROOT" && dart run bin/fnw.dart generate "$HOST_DIR/lib/$DEF_NAME" \
  --app-group "$APP_GROUP" --android-package "$ANDROID_PKG")

NATIVE_DIR="$HOST_DIR/lib/generated/native"

echo "== integrando fuentes nativas Android en el host"
cp -R "$NATIVE_DIR/android/app/src/main/kotlin/"* "$HOST_DIR/android/app/src/main/kotlin/"
cp -R "$NATIVE_DIR/android/app/src/main/res/"* "$HOST_DIR/android/app/src/main/res/"
python3 - "$HOST_DIR" <<PYX

import re, sys
host = sys.argv[1]
manifest = f"{host}/android/app/src/main/AndroidManifest.xml"
snippet = open(f"{host}/lib/generated/native/android/AndroidManifest.snippet.xml").read()
# De la etiqueta generada nos interesan solo el receiver y el meta-data.
body = re.sub(r"<!--.*?-->", "", snippet, flags=re.DOTALL).strip()
text = open(manifest).read()
if "APPWIDGET_UPDATE" not in text:
    indented = "\n".join("    " + line for line in body.splitlines())
    text = text.replace("</application>", indented + "\n    </application>")
    open(manifest, "w").write(text)
gradle = f"{host}/android/app/build.gradle.kts"
dep = open(f"{host}/lib/generated/native/android/build.gradle.snippet.kts").read()
line = next(l.strip() for l in dep.splitlines() if l.strip().startswith("implementation"))
text = open(gradle).read()
if "glance-appwidget" not in text:
    if "dependencies" in text:
        text = re.sub(r"dependencies\s*\{", lambda m: m.group(0) + "\n    " + line, text, count=1)
    else:
        text += "\ndependencies {\n    " + line + "\n}\n"
# Sin el Compose Compiler las lambdas @Composable de Glance se compilan como
# Function0 y el widget falla en runtime (NoSuchMethodError provideContent).
# Se declara en settings.gradle.kts con la versión del plugin Kotlin del host
# y se aplica en el módulo app.
settings = f"{host}/android/settings.gradle.kts"
stext = open(settings).read()
m = re.search(r'id\("org\.jetbrains\.kotlin\.android"\) version "([^"]+)"( apply false)?', stext)
if m and "kotlin.plugin.compose" not in stext:
    stext = stext.replace(
        m.group(0),
        m.group(0) + f'\n    id("org.jetbrains.kotlin.plugin.compose") version "{m.group(1)}" apply false',
    )
    open(settings, "w").write(stext)
if "kotlin.plugin.compose" not in text:
    text = re.sub(
        r'plugins\s*\{',
        lambda mm: mm.group(0) + '\n    id("org.jetbrains.kotlin.plugin.compose")',
        text,
        count=1,
    )
open(gradle, "w").write(text)
print("snippets Android aplicados")
PYX

# Ejemplo de pedido: cleartext de desarrollo acotado a 10.0.2.2/localhost.
if [ "$EXAMPLE" = "order" ]; then
  mkdir -p "$HOST_DIR/android/app/src/main/res/xml"
  cat > "$HOST_DIR/android/app/src/main/res/xml/network_security_config.xml" <<'NSC'
<?xml version="1.0" encoding="utf-8"?>
<!-- Solo desarrollo local del ejemplo de pedido: permite HTTP hacia el host
     del emulador y localhost. No abre cleartext para ningún otro destino. -->
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">10.0.2.2</domain>
        <domain includeSubdomains="false">localhost</domain>
    </domain-config>
</network-security-config>
NSC
  if [ -n "${ORDER_SERVER_URL:-}" ]; then
    # Añade el host del servidor LAN (p. ej. la IP del Mac) al domain-config,
    # manteniendo el cleartext acotado solo a desarrollo local.
    SERVER_HOST=$(printf '%s' "$ORDER_SERVER_URL" | sed -E 's|^https?://([^:/]+).*|\1|')
    python3 - "$HOST_DIR" "$SERVER_HOST" <<'PYIP'
import sys
x = f"{sys.argv[1]}/android/app/src/main/res/xml/network_security_config.xml"
t = open(x).read()
host = sys.argv[2]
if host not in t:
    t = t.replace('<domain includeSubdomains="false">localhost</domain>',
                  f'<domain includeSubdomains="false">localhost</domain>\n        <domain includeSubdomains="false">{host}</domain>')
    open(x, "w").write(t)
print(f"cleartext de desarrollo incluye {host}")
PYIP
  fi
  python3 - "$HOST_DIR" <<'PYNSC'
import sys
m = f"{sys.argv[1]}/android/app/src/main/AndroidManifest.xml"
t = open(m).read()
if "networkSecurityConfig" not in t:
    t = t.replace("<application", '<application android:networkSecurityConfig="@xml/network_security_config"', 1)
    open(m, "w").write(t)
PYNSC
fi

echo "== copiando fuentes nativas iOS al host"
EXT_NAME="$(ls "$NATIVE_DIR/ios" | grep -v -e '\.entitlements' -e 'INTEGRATION' | head -1)"
mkdir -p "$HOST_DIR/ios/$EXT_NAME"
cp "$NATIVE_DIR/ios/$EXT_NAME/"* "$HOST_DIR/ios/$EXT_NAME/"
cp "$NATIVE_DIR/ios/App.entitlements" "$HOST_DIR/ios/App.entitlements"

echo "== wiring del target Xcode (tool/ios_wire_widget_extension.rb)"
if ruby -e 'require "xcodeproj"; require "plist"' 2>/dev/null; then
  ruby "$REPO_ROOT/tool/ios_wire_widget_extension.rb" "$HOST_DIR/ios" "$EXT_NAME" "$APP_GROUP"
else
  echo "aviso: faltan las gemas xcodeproj/plist; el wiring del target queda"
  echo "       para los pasos de generated/native/ios/INTEGRATION.md."
fi

echo "== verificación del host: pub get, analyze, test"
(cd "$HOST_DIR" && flutter pub get >/dev/null && dart analyze && flutter test)

if [ "$BUILD" = "1" ]; then
  # /usr/bin/java de macOS es un stub sin JVM: si no hay JDK usable, recurre
  # al openjdk de Homebrew (no enlazado en /Library/Java por falta de sudo).
  if ! java -version >/dev/null 2>&1; then
    BREW_JDK="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
    if [ -z "${JAVA_HOME:-}" ] && [ -x "$BREW_JDK/bin/java" ]; then
      export JAVA_HOME="$BREW_JDK"
    fi
  fi
  if ! java -version >/dev/null 2>&1 && [ -z "${JAVA_HOME:-}" ]; then
    echo "aviso: Gradle necesita un JDK 17+ (JAVA_HOME o java en PATH);"
    echo "       sin él se omite la compilación del APK."
  elif ls "$HOME/Library/Android/sdk/platform-tools/adb" >/dev/null 2>&1; then
    echo "== flutter build apk --debug"
    if [ "$EXAMPLE" = "order" ] && [ -n "${ORDER_SERVER_URL:-}" ]; then
    (cd "$HOST_DIR" && flutter build apk --debug --dart-define=ORDER_SERVER_URL="$ORDER_SERVER_URL")
  else
    (cd "$HOST_DIR" && flutter build apk --debug)
  fi
  fi
  # Xcode completo se detecta por /Applications/Xcode.app y se usa con
  # DEVELOPER_DIR local al proceso: no hace falta xcode-select del sistema.
  XCODE_DIR="/Applications/Xcode.app/Contents/Developer"
  if [ -d "$XCODE_DIR" ]; then
    echo "== flutter build ios --simulator --no-codesign (DEVELOPER_DIR local)"
    (cd "$HOST_DIR" && DEVELOPER_DIR="$XCODE_DIR" flutter build ios --simulator --no-codesign)
    APPEX="$(find "$HOST_DIR/build/ios" -path "*Runner.app/PlugIns/$EXT_NAME.appex" -maxdepth 4 -print -quit 2>/dev/null)"
    if [ -d "$APPEX" ]; then
      echo "verificado: extensión embebida en $APPEX"
    else
      echo "error: no se encontró Runner.app/PlugIns/$EXT_NAME.appex tras el build" >&2
      exit 1
    fi
  else
    echo "aviso: no hay Xcode completo en /Applications/Xcode.app;"
    echo "       se omite la compilación iOS. El wiring del target ya quedó hecho"
    echo "       y los pasos manuales están en generated/native/ios/INTEGRATION.md."
  fi
fi

echo
echo "HOST LISTO: $HOST_DIR"
echo "  - app Flutter: flutter run (en la máquina con toolchain)"
echo "  - E2E del widget: qa/e2e/ del repo"
