# Prueba E2E — contador en Jetpack Glance (Android)

Caso QA de Flutter Native Widgets 0.1.0 (hito 5 de `PLAN-0.1.0.md`). Misma secuencia que iOS; ver `ios_widgetkit_counter.md`.

## Preparación

- Máquina con Android SDK (o la máquina de Integración nativa); emulador o dispositivo con la versión que se registre.
- App de ejemplo con el receptor Glance generado desde `qa/definitions/counter_valid.dart` (hitos 2/4).
- Registrar el comando de generación/compilación y la revisión probada.

## Caso 1 — valor inicial

1. Vaciar el almacén de la app: `adb shell pm clear <paquete>`.
2. Añadir el widget a la pantalla de inicio.
3. Esperado: muestra **0** (`initialValue` de la definición).
4. Capturar el widget en la pantalla de inicio, en el tamaño que el lanzador le da al añadirlo. Registrar dispositivo y tamaño en celdas. La cifra y la palabra «Contador» deben verse completas a tamaño normal, incluida la parte inferior de las letras.
5. Repetir en el tamaño compacto admitido si difiere del inicial. Un recorte, texto superpuesto o una etiqueta ilegible deja abierta la aceptación visual, aunque el valor guardado sea correcto. Al verificar un arreglo, comparar capturas con el mismo lanzador y tamaño.

## Caso 2 — actualización 0 → 1 → 2

1. Abrir la app Flutter y pulsar **incrementar**.
2. Volver a la pantalla de inicio. Cuando Glance refresque, esperado: muestra **1**.
3. Registrar el resultado de la llamada de actualización y lo que muestra el widget.
4. Repetir la pulsación: esperado **2**.
5. Evidencia: capturas de cada transición.

## Caso 3 — persistencia tras reiniciar la app

1. Forzar el cierre de la app: `adb shell am force-stop <paquete>`.
2. Leer de forma nativa el valor persistido (build de depuración, ejemplo con SharedPreferences; ajustar si el hito 3 usa DataStore):
   `adb shell run-as <paquete> cat /data/data/<paquete>/shared_prefs/<archivo>.xml`
   Esperado: **2**.
3. Pedir una lectura nueva al widget sin abrir Flutter (refresco del widget). Esperado: muestra **2**. Esta lectura distingue la persistencia real de una captura que el sistema conserve en pantalla.
4. Reiniciar la app Flutter. Volver a la pantalla de inicio: el widget sigue mostrando **2**.
5. Opcional — reinicio del dispositivo: reiniciar emulador o dispositivo y repetir la lectura nativa y la del widget.

## Caso 4 — diagnóstico de definición inválida

Igual que el caso 4 de iOS, usando `qa/definitions/counter_invalid_missing_field.dart`. Esperado: diagnóstico que identifica `valorActual` y la causa.

## Caso 5 — rechazo de tipo incorrecto en el puente nativo

Igual que el caso 5 de iOS: enviar un valor de texto a la API de actualización. Esperado: rechazo del valor y el almacén sigue conteniendo **2**.

## Registro por plataforma

Dispositivo o emulador, versión de Android, resultado de cada paso, capturas de las transiciones y evidencia de la lectura nativa. Si falla un paso, devolverlo al responsable del hito con el procedimiento para reproducirlo.
