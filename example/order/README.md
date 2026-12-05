# Ejemplo `order` — preparación offline de un pedido de librería (datos de ejemplo)

Segundo ejemplo de flutter_native_widgets. Todos los datos son **ficticios y de
demostración**. Un pedido de librería de 3 líneas (cantidades 2 + 1 + 3 = 6
unidades) se prepara sin conexión, por línea, y un widget nativo **generado
desde Dart** muestra el progreso `X/6` con contexto de pedido. No hay código
nativo manual: todo el widget sale de `fnw generate`.

## Reproducir

```sh
# host temporal fuera del repo, APK Android + app iOS de simulador con el widget
JAVA_HOME=<jdk-21> bash tool/reproduce_host.sh --build --example=order [dir]

# servidor local de ejemplo (control externo del pedido)
python3 example/order/server/order_server.py        # escucha en :8737
```

La app contacta al servidor en `http://localhost:8737` (en emulador Android
usa `10.0.2.2:8737` automáticamente). Sobrescribible en compilación con
`--dart-define=ORDER_SERVER_URL=http://<host>:<puerto>`.

### Teléfono físico Android (el usuario instala la APK)

1. Arranca el servidor accesible en la LAN (solo desarrollo, sin auth):
   `python3 example/order/server/order_server.py 8737 0.0.0.0`
2. Compila la APK con la IP del Mac en la red local, p. ej.:
   `ORDER_SERVER_URL=http://192.168.144.129:8737 bash tool/reproduce_host.sh --build --example=order`
   El script pasa la URL por dart-define y añade esa IP al domain-config
   cleartext (acotado: solo esa IP, 10.0.2.2 y localhost; el resto sigue
   denegado). Teléfono y Mac deben estar en la misma red.
3. La APK queda en `<host>/build/app/outputs/flutter-apk/app-debug.apk`.

### Nota sobre persistencia local sin plugins

La caché del pedido se implementa solo con dart:io (HOME/Documents en iOS,
files dir vía /proc/self/cmdline en Android) a propósito: cualquier plugin con
assets nativos (path_provider/shared_preferences → objective_c) exige xcrun en
las fases de script de xcodebuild, que no heredan DEVELOPER_DIR; en un Mac con
xcode-select apuntando a Command Line Tools eso rompe `flutter build ios`.
Sin plugins no hay hooks y la compilación es autocontenida.

## Servidor local de ejemplo (control externo)

`example/order/server/order_server.py` — solo stdlib de python3, desarrollo
local en `127.0.0.1`. Estado persistente versionado en
`example/order/server/order_state.json` (editable a mano con el servidor
parado). Android accede por `http://10.0.2.2:8737` con una excepción cleartext
**acotada por dominio** (solo `10.0.2.2`/`localhost`, resto denegado) que el
script de reproducción inyecta en el host temporal; iOS usa `localhost`, exento
de ATS. No se abre cleartext global ni se añade servicio de producción.

| Endpoint | Método | Payload | Respuesta |
|---|---|---|---|
| `/order` | GET | — | `200 {"version": N, "lines": [{"id","title","quantity"}…]}` |
| `/order` | POST | `{"lines": [{"id"?,"title","quantity": 1..99,"prepared"?: 0..quantity}…]}` | `200` nuevo estado, `version+1`; `400` si inválido |
| `/version` | GET | — | `200 {"version": N}` sondeo ligero |

Ejemplo de control externo (QA):

```sh
curl -s http://localhost:8737/order
curl -s -X POST http://localhost:8737/order -d '{"lines":[
  {"id":"l1","title":"El nombre de la rosa (ejemplo)","quantity":4},
  {"id":"l9","title":"Título nuevo (ejemplo)","quantity":2}]}'
```

Cada POST incrementa `version`: la respuesta es evidencia completa y
versionada del cambio.

### Edición manual del estado y resolución frente a ediciones locales

- Con el servidor parado se puede editar `order_state.json` a mano: sube el
  campo `version` por encima del último servido o la app la ignorará como
  anticuada. Para reiniciar el experimento, borra `order_state.json` y los
  datos de la app (reinstalar), porque la versión volvería a 1.
- **Edición local vs respuesta remota**: lo preparado offline nunca lo
  sobrescribe el servidor. La sincronización solo cambia el catálogo (líneas,
  títulos, cantidades); el progreso se conserva por `id` de línea recortado a
  la nueva cantidad. El agregado del widget siempre se recalcula desde las
  líneas, que son la fuente de verdad local.

## Semántica de sincronización (reanudar/refrescar)

- La app refresca el pedido del servidor al **arrancar**, al **reanudarse**
  (`AppLifecycleState.resumed`) y con el **botón de refresco** — nunca toca lo
  preparado ni el widget directamente.
- Al aplicar un pedido nuevo: lo preparado se conserva **por `id` de línea**
  recortado a la nueva cantidad; líneas eliminadas se descartan; líneas nuevas
  arrancan a 0. El agregado del widget se recalcula y persiste en el mismo
  paso, por lo que el widget corresponde exactamente al detalle.

### Progreso remoto (`prepared`) y semántica de conflicto

Cada línea del payload puede incluir `prepared` (entero `0..quantity`,
validado también por el servidor). Es la vía para mover el progreso desde
fuera — p. ej. pasar de 2/6 a 4/6 con las mismas 3 líneas:

```sh
curl -s -X POST http://localhost:8737/order -d '{"lines":[
  {"id":"l1","title":"El nombre de la rosa (ejemplo)","quantity":2,"prepared":2},
  {"id":"l2","title":"Cien años de soledad (ejemplo)","quantity":1,"prepared":0},
  {"id":"l3","title":"La sombra del viento (ejemplo)","quantity":3,"prepared":2}]}'
# version+1; al reanudar/refrescar la app adopta 4/6 y el widget se actualiza
# mediante el controlador generado, sin tocar preparar en la app
```

Semántica de conflicto explícita, por línea, al aplicar una versión **más
nueva**:

- Línea **con** `prepared` remoto → el valor remoto **gana** (corrección o
  avance remoto autoritativo), aunque hubiera progreso local distinto.
- Línea **sin** `prepared` → se conserva el progreso local recortado a la
  cantidad nueva. El servidor nunca borra trabajo local que no menciona.
- Validación: si la **suma total** resultante quedara fuera del rango del
  widget (`0..6`), la respuesta entera se considera inválida y no se aplica
  nada — mismo resultado que un fallo de red: último estado válido intacto,
  sin una sola escritura.
- La edición local posterior manda: tras aplicar, `prepare`/`correct` operan
  sobre el nuevo estado como siempre.
- **Fallo de red o respuesta inválida**: nada cambia — se conserva íntegro el
  último estado válido (detalle, progreso y widget) y la app muestra aviso.
- **Respuestas antiguas, repetidas o concurrentes**: solo se aplica una
  respuesta con `version` estrictamente mayor que la del pedido actual. Una
  respuesta vieja que llega tarde nunca retrocede el estado; dos refrescos
  concurrentes aplican la versión mayor una sola vez (cola serializada).
  `refresh()` devuelve `false` cuando la respuesta no aplicó — incluido el
  caso anticuado, que no es un error.
- El último pedido conocido se cachea en `order_cache.json` (documents de la
  app): la restauración tras cerrar usa ese detalle, no el demo incorporado.

## Semántica del controlador y de la preparación

`OrderWidgetController` (generado por `fnw`, ver `lib/generated/` en el host):

- `update(int value)` — persiste el progreso agregado y refresca el widget;
  `RangeError` si fuera de `0..6` **antes** de tocar plataforma.
- `read()` — lee el agregado persistido; `increment()` suma 1 dentro del rango.

`OrderPreparation` (lógica del ejemplo, `lib/order_preparation.dart`):

- `prepare(i)` — suma 1 a la línea `i`; `StateError` si la línea está completa
  (el exceso es imposible y no persiste nada).
- `correct(i)` — resta 1; `StateError` si la línea está a 0.
- `restore()` — debe completarse antes de operar; recupera detalle y progreso
  tras cerrar la app y recalcula el agregado desde las líneas (fuente de
  verdad) si divergiera.
- `refresh()` — sincronización descrita arriba; devuelve un `OrderSyncResult`:
  `applied` (versión nueva aplicada), `upToDate` (respuesta válida sin nada
  que aplicar — versión igual o anterior; **no es un error**),
  `invalidResponse` (json malformado o total fuera del rango del widget) y
  `networkError` (servidor inalcanzable). La interfaz solo muestra aviso en
  los dos últimos, distinguiendo «sin servidor» de «respuesta inválida».
- Toda operación se serializa en cola: pulsaciones rápidas ni pierden ni
  duplican unidades (cubierto por tests).

## Qué admitía 0.1.0 y qué cambió para este ejemplo

**Ya admitido por 0.1.0 (sin cambios de contrato):**
- IR con nodos `text` de plantilla `"{campo"}` + `refs` validados — el esquema
  `contract/widget-ir.schema.json` y los emisores nativos ya lo contemplaban.
- Persistencia entera clave-valor compartida con el widget (una clave por
  línea, `<id>.line.<lineId>`) a través del puente tipado.
- Generación nativa completa sin código manual.

**Cambio mínimo introducido (compatible hacia atrás):**
- Parámetro opcional `displayTemplate` en `CounterWidgetDefinition`
  (p. ej. `'{value}/6'`). Sin él, el contador de 0.1.0 genera exactamente el
  mismo IR que antes (nodo `bind`); con él, el nodo principal pasa a
  `template` con `refs` extraídos y validados por `fnw analyze`. No cambia el
  esquema del IR, ni el runtime, ni el contador original.

## Datos de ejemplo

Los títulos, cantidades y el propio pedido son ficticios, solo de demostración,
y así se marcan en la app («Preparar pedido — datos de ejemplo») y en los
nombres de línea (`(ejemplo)`).
