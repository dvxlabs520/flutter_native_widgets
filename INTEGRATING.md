# Integrar flutter_native_widgets en tu app (0.1.0)

Recorrido verificado desde la raíz de una app Flutter independiente, tal como
la recorrería un desarrollador externo. Mientras el paquete esté inédito se
consume como dependencia local; cuando se publique bastará cambiar la
dependencia a la versión hospedada — los comandos son idénticos.

Todo el recorrido de abajo se verificó el 2026-12-05 en una app creada con
`flutter create` sin modificar nada más: la APK Android compila y la app iOS
de simulador compila con la extensión WidgetKit embebida.

## 1. Dependencia

```yaml
# pubspec.yaml de tu app
dependencies:
  flutter_native_widgets:
    path: /ruta/a/flutter_native_widgets   # mientras esté inédito
```

```bash
flutter pub get
```

## 2. Tu definición de widget

Crea un archivo Dart en `lib/`, por ejemplo `lib/steps_widget_definition.dart`:

```dart
import 'package:flutter_native_widgets/flutter_native_widgets_definition.dart';

const stepsWidget = CounterWidgetDefinition(
  id: 'com.example.miapp.steps',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 20000,
  title: 'Pasos de hoy',
  displayTemplate: '{value} pasos',   // opcional; sin él se muestra el número
);
```

## 3. Validar y generar con la CLI del paquete

La CLI se ejecuta como ejecutable del paquete — sin build_runner:

```bash
# validar (diagnósticos FNW000–FNW008 con archivo:línea:columna)
dart run flutter_native_widgets:fnw analyze lib/steps_widget_definition.dart

# generar IR + controlador tipado + fuentes nativas
dart run flutter_native_widgets:fnw generate lib/steps_widget_definition.dart \
  --app-group group.com.example.miapp \
  --android-package com.example.miapp
```

- `--android-package` debe ser el `applicationId` de tu app: las fuentes
  Kotlin se generan bajo ese paquete. `--app-group` es el App Group de iOS
  que compartirán la app y la extensión. La CLI muestra la configuración
  efectiva y avisa si usas los valores por defecto.
- Salida en `lib/generated/`: `<base>.ir.json`, `<base>_controller.dart` y
  `native/{android,ios}/` con las fuentes y guías `INTEGRATION.md` por
  plataforma. La generación es determinista: misma entrada, mismos bytes.

## 4. Usar el controlador generado

```dart
import 'generated/steps_controller.dart';

await const StepsWidgetController().increment(500);  // persiste y refresca el widget
await const StepsWidgetController().update(4200);
final actual = await const StepsWidgetController().read();
```

`update`/`increment` persisten en el almacenamiento nativo compartido y
solicitan el refresco del widget; valores fuera de `min..max` lanzan
`RangeError` antes de tocar plataforma.

## 5. Conexión nativa Android

Verificado con la plantilla actual de `flutter create`:

```bash
cp -r lib/generated/native/android/app/src/main/kotlin/* android/app/src/main/kotlin/
cp -r lib/generated/native/android/app/src/main/res/* android/app/src/main/res/
```

1. Copia el contenido de `lib/generated/native/android/AndroidManifest.snippet.xml`
   dentro del elemento `<application>` de `android/app/src/main/AndroidManifest.xml`.
2. En `android/settings.gradle.kts`, bloque `plugins {}`, añade el Compose
   Compiler con la MISMA versión que `org.jetbrains.kotlin.android`:
   `id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false`
3. En `android/app/build.gradle.kts`: añade `id("org.jetbrains.kotlin.plugin.compose")`
   al bloque `plugins {}` y `implementation("androidx.glance:glance-appwidget:1.1.1")`
   a `dependencies {}` (si la plantilla no trae bloque `dependencies {}`, créalo
   al final del archivo). Sin el Compose Compiler el widget compila pero no
   renderiza en runtime.
4. Compila y verifica:

```bash
flutter build apk --debug   # ✓ Built build/app/outputs/flutter-apk/app-debug.apk
```

## 6. Conexión nativa iOS

Estos comandos parten de una app creada con la plantilla estándar de Flutter
y una extensión nueva. Si tu app ya usa una extensión del mismo nombre o
archivos de permisos distintos por configuración de firma, sigue la guía
manual generada y fusiona los recursos para conservar tus ajustes.

```bash
cp -r lib/generated/native/ios/StepsWidget ios/     # tu extensión, nombre según widget
ruby /ruta/a/flutter_native_widgets/tool/ios_wire_widget_extension.rb \
  ios StepsWidget group.com.example.miapp
```

El script (idempotente, requiere las gemas `xcodeproj` y `plist`) crea el
target de extensión en `Runner.xcodeproj`, inyecta `FlutterNativeWidgetsAppGroup`
y `FlutterNativeWidgetsWidgetKind` en el `Info.plist` de la app, configura los
entitlements de App Group en ambos targets y ordena la fase "Embed App
Extensions" antes de "Thin Binary". También puedes crear el target a mano en
Xcode siguiendo `lib/generated/native/ios/INTEGRATION.md`. Compila y verifica
que la extensión queda embebida:

```bash
flutter build ios --simulator --no-codesign
ls build/ios/Debug-iphonesimulator/Runner.app/PlugIns/StepsWidget.appex
```

## 7. Comprobación final

- `flutter analyze` sin errores en tu app.
- Widget en pantalla de inicio: añádelo desde el selector de widgets del
  sistema; muestra la plantilla con el valor persistido aunque la app esté
  cerrada, y se actualiza al cambiarlo desde la app con el controlador.

## Notas

- Los diagnósticos de `analyze` bloquean la generación cuando hay errores;
  referencias `{campo}` desconocidas en la plantilla se reportan con
  posición exacta (FNW001).
- La CLI escribe los archivos generados en `lib/generated/`. La integración
  nativa modifica los proyectos de Android y de Xcode.
- En iOS el App Group debe existir con el mismo identificador en ambos
  targets; en desarrollo sin codesign basta el montaje anterior — para
  distribución, registra el grupo en el portal de desarrollador de Apple.
