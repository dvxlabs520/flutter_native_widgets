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

## Uso

```bash
# Validar la declaración canónica del contador
dart run bin/fnw.dart analyze example/lib/counter_widget_definition.dart

# Generar IR + controlador tipado (+ fuentes nativas) en lib/generated/
dart run bin/fnw.dart generate example/lib/counter_widget_definition.dart
```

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

Requisitos del build: Android SDK para el APK con un JDK 17+ en `JAVA_HOME`
(Gradle no trae Java), y Xcode completo en `/Applications/Xcode.app` para el
build iOS — el script lo usa con `DEVELOPER_DIR` local al proceso, sin
cambiar el `xcode-select` del sistema, y verifica que la extensión
`CounterWidget.appex` queda embebida en `Runner.app/PlugIns`.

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
