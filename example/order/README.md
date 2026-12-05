# Preparar un pedido de librería

Esta demo incluye un pedido de tres títulos y seis ejemplares. La app y el
widget funcionan sin conexión. Puedes abrirlos directamente tras instalar la
APK. La preparación del proyecto utiliza Dart, incluido en Flutter.

## Probar la demo

1. Abre **Preparar pedido**. En una instalación nueva aparecen dos ejemplares preparados de seis. Si ya hay un pedido guardado, la app lo recupera.
2. Añade el widget del pedido a la pantalla de inicio desde la galería de widgets del teléfono.
3. En la app, pulsa **Aplicar actualización de muestra (4/6)**. Dos títulos pasan a tener dos ejemplares preparados cada uno. Vuelve al inicio para consultar el total en el widget.
4. Usa **+** y **−** para preparar o corregir unidades por título. Cierra y vuelve a abrir la app para comprobar que conserva el pedido.

El botón carga una revisión incluida en la app. Esa revisión recorre la misma
validación, persistencia y actualización del controlador que los datos de una API.

## Ejecutar desde el código fuente

Con Flutter y las herramientas de tu plataforma configuradas, ejecuta desde
la raíz del repositorio y selecciona tu dispositivo si Flutter te lo pide.

```bash
pedido_host="$(mktemp -d)/fnw_order_host"
tool/reproduce_host.sh --example=order "$pedido_host"
cd "$pedido_host"
flutter run
```

El comando genera las fuentes de WidgetKit y Glance e integra el widget en
el proyecto de ejemplo. También ejecuta el análisis y las pruebas de la app.
Para compilar la APK desde ese proyecto, usa `flutter build apk --release`.

## Usar los datos de tu app

Cuando tu app recibe un cambio de su fuente de datos, pasa el total al
controlador generado. El controlador guarda el entero en el almacenamiento
nativo y solicita el refresco del widget. El sistema decide cuándo mostrarlo.

```dart
import 'generated/order_controller.dart';

Future<void> actualizarPedido(Iterable<int> unidadesPreparadas) async {
  final total = unidadesPreparadas.fold<int>(0, (suma, unidades) => suma + unidades);
  await const OrderWidgetController().update(total);
}
```

El ejemplo define un rango de 0 a 6 y la plantilla `{value}/6`.
`update` rechaza valores fuera de rango y `read` recupera el último total
guardado. [Definición del widget](lib/order_widget_definition.dart)

### Integración opcional con una API existente

Si ya tienes una API compatible, puedes apuntar una compilación del ejemplo
a tu URL base HTTPS. Desde la raíz, define `ORDER_SERVER_URL` con tu URL y
ejecuta lo siguiente.

```bash
pedido_host="$(mktemp -d)/fnw_order_host"
ORDER_SERVER_URL="$ORDER_SERVER_URL" tool/reproduce_host.sh --example=order "$pedido_host"
cd "$pedido_host"
flutter run --dart-define="ORDER_SERVER_URL=$ORDER_SERVER_URL"
```

En este modo la app lee `GET /order` al arrancar, al volver a primer plano
y al pulsar el botón de refresco. Un ejemplo de respuesta para cuatro
ejemplares preparados es:

```json
{
  "version": 3,
  "lines": [
    {"id": "l1", "title": "El nombre de la rosa", "quantity": 2, "prepared": 2},
    {"id": "l2", "title": "Cien años de soledad", "quantity": 1, "prepared": 0},
    {"id": "l3", "title": "La sombra del viento", "quantity": 3, "prepared": 2}
  ]
}
```

La app aplica las versiones más recientes. Cuando una línea trae
`prepared`, adopta ese valor. Cuando se omite, conserva el progreso local
de esa línea hasta el límite de la nueva cantidad. Un fallo de conexión o
una respuesta inválida conserva el último pedido válido. La caché guarda
el detalle y el almacenamiento nativo conserva el progreso por título y el total.
[Implementación de la sincronización](lib/order_preparation.dart)
