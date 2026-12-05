# Integración Android — CounterWidget

Generado por flutter_native_widgets fnw. Widget: `flutter_native_widgets.counter`.

1. Copia `app/src/main/kotlin/` y `app/src/main/res/` dentro del módulo
   `app` del host (fusionando con lo existente).
2. Copia el contenido de `AndroidManifest.snippet.xml` dentro del elemento
   `<application>` del `AndroidManifest.xml` del host.
3. Aplica `settings.gradle.snippet.kts`: el plugin
   `org.jetbrains.kotlin.plugin.compose` declarado en settings.gradle.kts
   con la MISMA versión que `org.jetbrains.kotlin.android` del host.
   Después aplica `build.gradle.snippet.kts`: ese plugin en plugins {} del
   módulo app y la dependencia de Glance en dependencies {}. Sin el Compose
   Compiler el widget compila pero NO renderiza ("Can't show content",
   NoSuchMethodError provideContent en runtime).
4. Asegúrate de que `google()` y `mavenCentral()` están en
   `dependencyResolutionManagement` de `settings.gradle.kts`.
5. El valor se persiste con `CounterHostApi.update` (plugin
   flutter_native_widgets) en `SharedPreferences` ANTES de solicitar el
   refresco por broadcast al receiver; el widget lo lee aunque la app esté
   cerrada.
