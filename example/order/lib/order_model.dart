/// Modelo del pedido de demostración y sincronización con el servidor local
/// de ejemplo. DATOS DE EJEMPLO: todo el contenido es ficticio.
library;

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
