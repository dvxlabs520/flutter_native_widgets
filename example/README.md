# Ejemplos de Flutter Native Widgets

Para probar el widget con datos incluidos en la app, abre el
[ejemplo de preparación de un pedido de librería](order/README.md).

## Contador

Contenido del ejemplo de Flutter Native Widgets. Tras la consolidación de
manifiestos este directorio ya no es un paquete propio: sus fuentes son
plantillas que `tool/reproduce_host.sh` copia a un host Flutter temporal
fuera del repositorio, donde se analizan, compilan y prueban.

| Ruta | Qué es |
|---|---|
| `lib/counter_widget_definition.dart` | declaración canónica del contador |
| `lib/main.dart` | app Flutter que usa el controlador tipado generado |
| `lib/generated/` | salida de `fnw generate` (IR + controlador) |
| `test/widget_test.dart` | prueba de widgets (plantilla, imports relativos a propósito) |
| `integration_test/` | prueba de integración del puente nativo (plantilla) |
| `android/`, `ios/` | scaffold de referencia del wiring nativo (Glance/WidgetKit) |

## Ejecutar

```bash
# desde la raíz del repo
tool/reproduce_host.sh            # host temporal verificado con analyze+test
tool/reproduce_host.sh --build    # además intenta compilar el APK
```

La prueba E2E del widget (valor inicial, 0→1→2, persistencia) sigue
`qa/e2e/` en una máquina con las toolchains de iOS/Android.
