# Integración Android — CounterWidget

Generado por flutter_native_widgets fnw. Widget: `flutter_native_widgets.counter`.

1. Copia `app/src/main/kotlin/` y `app/src/main/res/` dentro del módulo
   `app` del host (fusionando con lo existente).
2. Copia el contenido de `AndroidManifest.snippet.xml` dentro del elemento
   `<application>` del `AndroidManifest.xml` del host.
3. Añade la dependencia de `build.gradle.snippet.kts` al módulo app y
   asegúrate de que `google()` y `mavenCentral()` están en
   `dependencyResolutionManagement` de `settings.gradle.kts`.
4. El valor se persiste con `CounterHostApi.update` (plugin
   flutter_native_widgets) en `SharedPreferences` ANTES de solicitar el
   refresco por broadcast al receiver; el widget lo lee aunque la app esté
   cerrada.
