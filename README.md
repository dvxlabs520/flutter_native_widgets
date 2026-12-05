# flutter_native_widgets

Declara widgets de pantalla de inicio para iOS (WidgetKit) y Android
(Jetpack Glance) desde una única definición Dart. Un solo paquete, un solo
`pubspec.yaml`:

- **API de definición declarativa** (`flutter_native_widgets_definition.dart`,
  Dart puro): en 0.1.0, `CounterWidgetDefinition`.
- **CLI propia `fnw`**, sin build_runner:
  - `analyze` valida referencias a campos, parámetros, literales y rangos
    (diagnósticos FNW001–FNW008 con `archivo:línea:columna`);
  - `generate` emite por cada definición el IR (`<base>.ir.json`, contrato de
    los generadores nativos), el controlador Dart tipado
    (`<base>_controller.dart`) y las fuentes nativas Swift/Kotlin bajo
    `native/`. La generación es determinista: misma entrada, mismos bytes.
- **Runtime** (`CounterWidgets`, vía pigeon `CounterHostApi`): persiste el
  valor en el almacenamiento nativo compartido y solicita el refresco.
  No requiere `home_widget`.

Ver `CONTRACT-0.1.0.md` (contrato de generación y runtime) y `PLAN-0.1.0.md`
(hitos y prueba de aceptación).

## Probar el widget con un pedido de librería

La demo incluye un pedido de seis libros y funciona sin conexión. Si tienes
la APK de la demo, instálala, abre la app una vez y añade el widget del
pedido a la pantalla de inicio. En una instalación nueva, el pedido empieza
con dos libros preparados. Pulsa **Aplicar actualización de muestra (4/6)**
en la app y vuelve a la pantalla de inicio para ver el cambio de **2/6 a 4/6**.

Para ejecutar el ejemplo desde el código fuente, conecta tu dispositivo y
ejecuta estos comandos desde la raíz con Flutter y las herramientas de
compilación de la plataforma configuradas.

```bash
pedido_host="$(mktemp -d)/fnw_order_host"
tool/reproduce_host.sh --example=order "$pedido_host"
cd "$pedido_host"
flutter run
```

En tu propia app, cuando Flutter reciba una actualización de tu API, pasa
el nuevo total al controlador generado. El controlador guarda el valor en el
dispositivo y solicita el refresco del widget. [Ejemplo del pedido](example/order/README.md)

```dart
await const OrderWidgetController().update(4);
```

## Declarar y generar un widget

En tu propia app, la CLI se usa como ejecutable del paquete — recorrido
completo verificado paso a paso en [INTEGRATING.md](INTEGRATING.md):

```bash
# Validar una declaración (diagnósticos FNW000–FNW008 con línea y columna)
dart run flutter_native_widgets:fnw analyze lib/counter_widget_definition.dart

# Generar IR + controlador tipado + fuentes nativas en lib/generated/
dart run flutter_native_widgets:fnw generate lib/counter_widget_definition.dart \
  --app-group group.com.example.miapp --android-package com.example.miapp
```

En este repositorio, los comandos equivalentes de desarrollo usan
`dart run bin/fnw.dart` sobre `example/lib/counter_widget_definition.dart`.

Declaración mínima (ver `example/lib/counter_widget_definition.dart`):

```dart
const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);
```

La app Flutter usa el controlador generado (`update`, `increment`, `read`);
ver `example/lib/main.dart`.

## Ejemplo reproducible (host temporal fuera del repo)

```bash
tool/reproduce_host.sh            # monta el host en un directorio temporal
tool/reproduce_host.sh --build    # además compila el APK y el build iOS de simulador
```

Para compilar Android se necesita el Android SDK y un JDK 17 o posterior.
En iOS, el montaje automático usa Xcode y las gemas de Ruby `xcodeproj` y
`plist` para añadir la extensión WidgetKit al proyecto. El comando de
compilación comprueba que la app incluya la extensión.

El script crea una app Flutter temporal fuera del repositorio, copia las
fuentes del ejemplo, ejecuta `fnw generate` dentro del host, copia las
fuentes nativas generadas y verifica `pub get`, `dart analyze` y
`flutter test` del host. La prueba E2E del widget en dispositivo/simulador
sigue `qa/e2e/`.

## Estructura

| Ruta | Qué es |
|---|---|
| `lib/` | API pública, definición DSL, IR, compilador, runtime pigeon |
| `bin/fnw.dart` | CLI fnw |
| `example/lib/` | declaración canónica, app de ejemplo y `generated/` |
| `example/android`, `example/ios` | scaffold de referencia del wiring nativo |
| `qa/` | casos de definición y guías E2E de QA |
| `tool/reproduce_host.sh` | ejemplo reproducible con host temporal |
| `contract/` | schema JSON del IR |
