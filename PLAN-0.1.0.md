# Flutter Native Widgets 0.1.0

**Objetivo de la entrega.** Desde una única definición Dart, generar un contador de pantalla de inicio para WidgetKit en iOS y Jetpack Glance en Android. Una app Flutter de ejemplo actualiza el contador mediante una API tipada. Cada widget puede leer el último valor desde almacenamiento nativo con la app cerrada.

**Estado.** Plan propuesto. La entrega tendrá un único paquete Flutter y un único `pubspec.yaml`, en la raíz del repositorio. La revisión inicial encontró dos manifiestos adicionales en `example/` y `qa/`.

## Hitos y reparto

| Hito | Responsable | Depende de | Entregable y criterio de cierre |
|---|---|---|---|
| 1. Acordar el contrato | Coordinación, con Flutter/Dart, Integración nativa y QA | — | Fijar el identificador, el valor inicial, el tipo y rango del contador, la llamada de actualización y los diagnósticos. Los tres equipos comparten un ejemplo válido y otro inválido con sus resultados esperados. |
| 2. Generar el contador | Flutter/Dart | 1 | La definición Dart produce las fuentes de WidgetKit y Glance y la API de actualización para el ejemplo. Repetir la generación con la misma entrada produce los mismos archivos. Una definición inválida da un diagnóstico que identifica el campo y la causa. |
| 3. Conectar almacenamiento y refresco | Integración nativa | 1 para empezar, 2 para integrar | En iOS, la app y la extensión WidgetKit comparten el valor mediante un App Group. En Android, el receptor Glance lee el valor persistido por la app. Cada plataforma guarda el valor antes de solicitar el refresco. Se compilan los dos destinos con las fuentes generadas. |
| 4. Integrar la app de ejemplo | Flutter/Dart, con Integración nativa | 2 y 3 | Una acción en Flutter llama a la API tipada. El ejemplo documenta cómo generar, compilar, añadir el widget y repetir la prueba en cada plataforma. |
| 5. Aceptar la versión | QA ejecuta, Coordinación revisa | 4 | QA registra el resultado por plataforma y vincula las evidencias a la revisión probada. Coordinación da el visto bueno cuando ambas plataformas pasan todos los casos. |

Flutter/Dart mantiene la definición, el generador y sus plantillas. Integración nativa valida las plantillas en los proyectos anfitriones y mantiene el puente con el almacenamiento y el mecanismo de refresco. QA puede preparar los casos desde el hito 1.

En el hito 4, Flutter/Dart integrará el ejemplo bajo el manifiesto raíz y QA conservará ambos casos de prueba. Si para ejecutarlos hace falta un proyecto anfitrión con manifiesto propio, se preparará en un directorio temporal fuera del repositorio. En el hito 5, QA verificará que el árbol de entrega contiene solo el manifiesto raíz, que el ejemplo sigue siendo ejecutable y que ambos casos pasan con esa estructura.

**Entorno local comprobado.** Para el hito 3, `xcodebuild -version` responde con `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` y `/Users/dvx/Library/Android/sdk/platform-tools/adb version` responde desde el SDK de Android. La compilación y la ejecución en simulador o dispositivo siguen pendientes de verificación.

## Prueba de aceptación

Ejecutar la misma secuencia en iOS y Android. Se proponen 0, 1 y 2 para que cada transición sea visible.

1. Partir de la definición Dart del ejemplo, ejecutar el generador y compilar la app y el widget. Registrar el comando y la revisión probada.
2. Con el almacenamiento del ejemplo vacío, añadir el widget a la pantalla de inicio. Debe mostrar **0**.
3. Pulsar incrementar en Flutter y volver a la pantalla de inicio. Cuando el sistema refresque el widget, debe mostrar **1**. Repetir y verificar **2**. Registrar lo que muestra el widget, además del resultado de la llamada.
4. Cerrar la app. Verificar por lectura nativa que el almacén contiene **2**. Pedir una nueva lectura desde el widget y comprobar que muestra **2** sin abrir Flutter. Esta lectura distingue la persistencia de una captura que el sistema conserve en pantalla.
5. Ejecutar el generador con la entrada inválida acordada. Adjuntar el diagnóstico con el campo y la causa. Enviar además un valor de tipo incorrecto en una prueba del puente nativo y verificar que se rechaza y el valor guardado sigue siendo **2**.

QA adjuntará por plataforma el dispositivo o simulador, la versión del sistema, el resultado de cada paso, las capturas de las transiciones y la evidencia de la lectura nativa. Si falla un paso, lo devolverá al responsable del hito con el procedimiento para reproducirlo.
