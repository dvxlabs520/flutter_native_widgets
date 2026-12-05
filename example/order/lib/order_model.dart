/// Book order models for the offline demo and optional server integration. All order
/// data is fictional.
library;

import 'dart:convert';

/// An order line with a stable [id] from the server or sample data, a display
/// [title], and the requested [quantity].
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

  /// Optional remote progress from zero to [quantity]. A newer version that includes
  /// this field overrides local progress for this line.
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

/// A versioned order. The sample server returns `{"version": N, "lines": [...]}`
/// from GET /order.
final class Order {
  const Order({required this.version, required this.lines, this.note});

  final int version;
  final List<OrderLine> lines;

  /// Optional status note independent of the prepared count — e.g.
  /// "casi listo". It is written to the widget status text during sync.
  final String? note;

  factory Order.fromJson(Map<String, dynamic> json) => Order(
    version: json['version'] as int,
    lines: [
      for (final l in (json['lines'] as List).cast<Map<String, dynamic>>())
        OrderLine.fromJson(l),
    ],
    note: json['note'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'version': version,
    'lines': [for (final l in lines) l.toJson()],
    if (note != null) 'note': note,
  };
}

/// Built-in order with six copies across three titles. Used before first contact
/// with the server and as an offline fallback.
const demoOrder = Order(
  version: 0,
  lines: [
    OrderLine(id: 'l1', title: 'El nombre de la rosa (ejemplo)', quantity: 2),
    OrderLine(id: 'l2', title: 'Cien años de soledad (ejemplo)', quantity: 1),
    OrderLine(id: 'l3', title: 'La sombra del viento (ejemplo)', quantity: 3),
  ],
);

/// Per-line sample progress. The initial counts add up to 2/6 and the update adds up
/// to 4/6. Explicit prepared counts override earlier local edits.
const _seedPrepared = {'l1': 1, 'l2': 0, 'l3': 1};
const _updatePrepared = {'l1': 2, 'l2': 0, 'l3': 2};

String _sampleJson(int version, Map<String, int> prepared, String note) =>
    jsonEncode(
  Order(
    version: version,
    note: note,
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

/// Initial versioned sample with the same catalog as [demoOrder] and 2/6 copies
/// ready. On a fresh installation the app applies it through the server
/// synchronization path.
String sampleSeedJson(int version) =>
    _sampleJson(version, _seedPrepared, 'en preparación');

/// Versioned offline update with 4/6 copies ready. The sample button applies it
/// through the same controller path as a server response.
String sampleUpdateJson(int version) =>
    _sampleJson(version, _updatePrepared, 'casi listo');
