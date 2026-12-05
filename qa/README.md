# QA — Flutter Native Widgets 0.1.0

Casos de prueba QA del canal Flutter Open Source, siguiendo `PLAN-0.1.0.md` (hito 1: ejemplo válido e inválido compartidos por los equipos).

## Contenido

| Artefacto | Qué cubre |
|---|---|
| `definition_api/native_widget_definition.dart` | Contrato de referencia: id, valor inicial, tipo, rango y API de actualización |
| `definitions/counter_valid.dart` | Definición válida del contador |
| `definitions/counter_invalid_missing_field.dart` | Caso inválido: referencia al campo inexistente `valorActual` |
| `run_definition_checks.sh` | Ejecuta ambos casos de definición y comprueba los diagnósticos |
| `e2e/ios_widgetkit_counter.md` | Prueba E2E del contador en WidgetKit (iOS) |
| `e2e/android_glance_counter.md` | Prueba E2E del contador en Jetpack Glance (Android) |

## Ejecutar los casos de definición

```bash
cd qa
./run_definition_checks.sh
```

Tras la consolidación de manifiestos, `qa/` ya no tiene `pubspec.yaml`
propio: los archivos se analizan en el contexto del paquete raíz. El caso
inválido está excluido del análisis global en `analysis_options.yaml` y se
analiza de forma explícita desde el script, que sigue produciendo el
diagnóstico `undefined_getter` esperado.

Esperado: el caso válido analiza sin errores; el inválido falla con un diagnóstico que nombra `valorActual` (`undefined_getter`).

## Ejecutar las pruebas E2E

Siguiendo los documentos de `e2e/`. Cubren la secuencia de aceptación del plan: valor inicial 0, actualización 0 → 1 → 2, persistencia tras reiniciar la app (con lectura nativa que distingue persistencia real de captura en pantalla), diagnóstico de la definición inválida y rechazo de tipo incorrecto en el puente nativo.

## Estado

- Casos de definición: preparados y pasando (verificado el 2026-12-05 con Flutter 3.50.1 en esta máquina).
- E2E en dispositivo o simulador: las toolchains ya están en esta máquina — Xcode completo en /Applications/Xcode.app y Android SDK en ~/Library/Android/sdk. Gradle necesita un JDK 17+; no hay Java de sistema, pero hay un JDK 21 portátil usable vía JAVA_HOME (ver README raíz). El ejemplo reproducible end-to-end es `tool/reproduce_host.sh --build` (APK Android y build iOS de simulador con la extensión embebida).