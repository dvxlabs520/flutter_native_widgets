# flutter_native_widgets

Declara widgets de pantalla de inicio para iOS (WidgetKit) y Android
(Jetpack Glance) desde una única definición Dart. Un solo paquete con:

- **API de definición declarativa** (`flutter_native_widgets_definition.dart`,
  Dart puro): en 0.1.0, `CounterWidgetDefinition`.
- **CLI propia `fnw`** (`dart run flutter_native_widgets:fnw`), sin
  build_runner: `analyze` valida referencias a campos, parámetros y rangos;
  `generate` emite el IR (`<base>.ir.json`, contrato de los generadores
  Swift/Kotlin) y un **controlador Dart tipado** (`<base>_controller.dart`).
- **Runtime** (`CounterWidgets`, vía pigeon `CounterHostApi`): persiste el
  valor en el almacenamiento nativo compartido y solicita el refresco.
  No requiere `home_widget`.

Ver `CONTRACT-0.1.0.md` (contrato de generación y runtime),
`example/lib/counter_widget_definition.dart` (declaración canónica) y
`PLAN-0.1.0.md` (hitos y prueba de aceptación).

## Uso rápido

```bash
dart run flutter_native_widgets:fnw analyze  example/lib/counter_widget_definition.dart
dart run flutter_native_widgets:fnw generate example/lib/counter_widget_definition.dart
```
