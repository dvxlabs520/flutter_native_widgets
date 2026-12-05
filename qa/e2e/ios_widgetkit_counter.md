# Prueba E2E — contador en WidgetKit (iOS)

Caso QA de Flutter Native Widgets 0.1.0 (hito 5 de `PLAN-0.1.0.md`). La misma secuencia se ejecuta en Android; ver `android_glance_counter.md`.

## Preparación

- Mac con Xcode; simulador iOS o dispositivo con la versión que se registre.
- App Group acordado entre la app y la extensión WidgetKit (p. ej. `group.flutter_native_widgets`).
- Generación y compilación de los hitos 2/4 listas: app Flutter + extensión WidgetKit generadas desde `qa/definitions/counter_valid.dart`.
- Registrar el comando de generación/compilación y la revisión probada.

## Caso 1 — valor inicial

1. Dejar el almacén del App Group vacío.
2. Añadir el widget a la pantalla de inicio.
3. Esperado: muestra **0** (`initialValue` de la definición).
4. Evidencia: captura con fecha y dispositivo.

## Caso 2 — actualización 0 → 1 → 2

1. Abrir la app Flutter y pulsar **incrementar**.
2. Volver a la pantalla de inicio. Cuando el sistema refresque el widget, esperado: muestra **1**.
3. Registrar el resultado de la llamada de actualización y lo que muestra el widget.
4. Repetir la pulsación: esperado **2**.
5. Evidencia: capturas de cada transición.

## Caso 3 — persistencia tras reiniciar la app

1. Cerrar la app por completo (matar el proceso).
2. Verificar por lectura nativa que el almacén del App Group contiene **2**:
   - en el simulador, leer la plist dentro de `Containers/Shared/AppGroup/<app-group>` del dispositivo simulado;
   - o exponer la lectura en un target de pruebas en Swift.
3. Pedir una lectura nueva al widget sin abrir Flutter (refresco del sistema o `WidgetCenter.reloadTimelines`). Esperado: muestra **2**. Esta lectura distingue la persistencia real de una captura que el sistema conserve en pantalla.
4. Reiniciar la app Flutter. Volver a la pantalla de inicio: el widget sigue mostrando **2**.
5. Opcional — reinicio del dispositivo: reiniciar simulador o dispositivo y repetir la lectura nativa y la del widget.

## Caso 4 — diagnóstico de definición inválida

1. Ejecutar el generador con `qa/definitions/counter_invalid_missing_field.dart`.
2. Esperado: diagnóstico que identifica el campo `valorActual` y la causa.
3. Evidencia: salida completa del generador.

## Caso 5 — rechazo de tipo incorrecto en el puente nativo

1. Enviar un valor de tipo incorrecto (p. ej. un texto) a la API de actualización del puente nativo.
2. Esperado: el valor se rechaza y el almacén sigue conteniendo **2**.
3. Evidencia: salida del rechazo y lectura nativa.

## Registro por plataforma

Dispositivo o simulador, versión de iOS, resultado de cada paso, capturas de las transiciones y evidencia de la lectura nativa. Si falla un paso, devolverlo al responsable del hito con el procedimiento para reproducirlo.