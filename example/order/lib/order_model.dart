/// Modelo del pedido de demostración y sincronización con el servidor local
/// de ejemplo. DATOS DE EJEMPLO: todo el contenido es ficticio.
library;

import 'dart:convert';

/// Una línea del pedido: [id] estable (la asigna el servidor o el juego de
/// datos de ejemplo), [title] visible y [quantity] total pedida.
final class OrderLine {
  const OrderLine({
    required this.id,
    required this.title,
    required this.quantity,
    this.prepared,
  });

  final String id;
  final String title;
  final int quantity;

  /// Progreso remoto opcional (0..[quantity]): cuando el servidor lo incluye,
  /// es autoritativo para esta línea al aplicar una versión nueva.
  final int? prepared;

  factory OrderLine.fromJson(Map<String, dynamic> json) => OrderLine(
    id: json['id'] as String,
    title: json['title'] as String,
    quantity: json['quantity'] as int,
    prepared: (json['prepared'] as int?)?.clamp(0, json['quantity'] as int),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'quantity': quantity,
    if (prepared != null) 'prepared': prepared,
  };
}

/// Pedido versionado tal como lo expone el servidor de ejemplo:
/// `GET /order` responde `{"version": N, "lines": [...]}`.
final class Order {
  const Order({required this.version, required this.lines});

  final int version;
  final List<OrderLine> lines;

  factory Order.fromJson(Map<String, dynamic> json) => Order(
    version: json['version'] as int,
    lines: [
      for (final l in (json['lines'] as List).cast<Map<String, dynamic>>())
        OrderLine.fromJson(l),
    ],
  );

  Map<String, dynamic> toJson() => {
    'version': version,
    'lines': [for (final l in lines) l.toJson()],
  };
}

/// Juego de datos de demostración incorporado: 2 + 1 + 3 = 6 unidades.
/// Se usa antes del primer contacto con el servidor y como respaldo offline.
const demoOrder = Order(
  version: 0,
  lines: [
    OrderLine(id: 'l1', title: 'El nombre de la rosa (ejemplo)', quantity: 2),
    OrderLine(id: 'l2', title: 'Cien años de soledad (ejemplo)', quantity: 1),
    OrderLine(id: 'l3', title: 'La sombra del viento (ejemplo)', quantity: 3),
  ],
);

/// Progreso de muestra por línea para la demo autónoma (sin servidor):
/// siembra 1+0+1 = 2/6; actualización 2+0+2 = 4/6. Todas las líneas llevan
/// `prepared` explícito — el resultado es determinista sea cual sea la
/// edición local previa (el progreso remoto es autoritativo en su línea).
const _seedPrepared = {'l1': 1, 'l2': 0, 'l3': 1};
const _updatePrepared = {'l1': 2, 'l2': 0, 'l3': 2};

String _sampleJson(int version, Map<String, int> prepared) => jsonEncode(
  Order(
    version: version,
    lines: [
      for (final line in demoOrder.lines)
        OrderLine(
          id: line.id,
          title: line.title,
          quantity: line.quantity,
          prepared: prepared[line.id] ?? 0,
        ),
    ],
  ).toJson(),
);

/// Pedido de muestra inicial de la demo autónoma, versionado: el mismo
/// catálogo de [demoOrder] con el progreso remoto ya avanzado a 2/6. La app
/// lo aplica en la primera ejecución (sin caché previa) por la misma ruta de
/// sincronización que una respuesta del servidor.
String sampleSeedJson(int version) => _sampleJson(version, _seedPrepared);

/// Actualización de muestra de la demo autónoma, versionada: mismo catálogo
/// con el progreso remoto avanzado a 4/6. Es la «respuesta del servidor»
/// incorporada: la acción de muestra de la app la aplica por la misma ruta
/// de sincronización/controlador, sin red, servidor ni herramientas extra.
String sampleUpdateJson(int version) => _sampleJson(version, _updatePrepared);
