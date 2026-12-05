/// Lógica de preparación offline del pedido de librería de demostración
/// (DATOS DE EJEMPLO: contenido ficticio).
///
/// - Detalle y progreso persisten en el almacén nativo del plugin y en una
///   caché local del último pedido conocido: la app reabre con el detalle.
/// - La demo es autónoma: no necesita red, servidor ni herramientas extra.
///   [applySampleSeed] y [applySampleUpdate] aplican los datos de muestra
///   versionados (2/6 inicial, 4/6 al pulsar la acción) por la misma ruta de
///   sincronización/controlador que una respuesta del servidor.
/// - [refresh] es la integración optativa con un servidor HTTP explícito;
///   un fallo de red conserva íntegro el último estado válido.
/// - Toda operación se serializa en cola: ni pulsaciones rápidas ni
///   restauración pierden ni duplican unidades.
library;

// ignore_for_file: prefer_initializing_formals
// Los campos privados no pueden ser initializing formals con nombre público.

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'generated/order_controller.dart';
import 'order_model.dart';

export 'order_model.dart';

/// Almacén entero clave-valor (en la app: el puente del plugin).
abstract interface class IntStore {
  Future<void> write(String key, int value);
  Future<int?> read(String key);
}

/// Caché local del último pedido conocido (en la app: archivo en documents).
abstract interface class OrderCache {
  Future<String?> read();
  Future<void> write(String json);
}

/// Fuente del pedido remoto (en la app: GET /order del servidor de ejemplo).
typedef OrderFetcher = Future<String> Function();

/// Resultado de un [OrderPreparation.refresh].
enum OrderSyncResult {
  /// Versión nueva aplicada (detalle/progreso/widget actualizados).
  applied,

  /// Respuesta válida pero sin nada que aplicar: la versión era igual o
  /// anterior a la actual. NO es un error: la sincronización funcionó.
  upToDate,

  /// El servidor respondió pero el contenido es inválido (json malformado o
  /// total fuera del rango del widget): no se aplicó nada.
  invalidResponse,

  /// Sin conexión con el servidor (caído, red, timeout).
  networkError,
}

/// Preparación offline del pedido por línea.
///
/// Semántica exacta:
/// - [prepare] suma 1 a la línea; [StateError] si ya está completa.
/// - [correct] resta 1; [StateError] si la línea está a 0.
/// - [restore] recupera detalle y progreso tras cerrar la app; el agregado
///   del widget se recalcula desde las líneas (fuente de verdad).
/// - La sincronización aplicada (muestra o servidor) conserva lo preparado
///   por id de línea recortando a la nueva cantidad, descarta líneas
///   eliminadas y estrena las nuevas a 0; el `prepared` de una línea es
///   autoritativo para ella. Ante fallo de red o respuesta inválida no toca
///   nada.
final class OrderPreparation extends ChangeNotifier {
  OrderPreparation({
    required OrderWidgetController widgetController,
    required IntStore store,
    required OrderCache cache,
    OrderFetcher? fetcher,
  }) : _widget = widgetController,
       _store = store,
       _cache = cache,
       _fetcher = fetcher;

  final OrderWidgetController _widget;
  final IntStore _store;
  final OrderCache _cache;
  final OrderFetcher? _fetcher;

  Order order = demoOrder;
  final Map<String, int> prepared = {};

  bool _restored = false;
  Future<void> _tail = Future.value();

  bool _isDisposed = false;

  /// Operaciones en cola pueden terminar después de que la UI desaparezca:
  /// las escrituras de persistencia conviene que completen, pero notificar
  /// a listeners ya desmontados rompería ChangeNotifier.
  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  int get total => prepared.values.fold(0, (a, b) => a + b);
  int get totalUnits => order.lines.fold(0, (a, l) => a + l.quantity);
  bool get complete => totalUnits > 0 && total == totalUnits;

  int preparedAt(int index) => prepared[order.lines[index].id] ?? 0;

  String _lineKey(String lineId) =>
      '${OrderWidgetController.widgetId}.line.$lineId';

  Future<void> _enqueue(Future<void> Function() op) {
    final run = _tail.then((_) => op());
    _tail = run.catchError((_) {});
    return run;
  }

  /// Restaura detalle (caché del último pedido) y progreso por línea.
  Future<void> restore() => _enqueue(() async {
    final cached = await _cache.read();
    if (cached != null) {
      try {
        order = Order.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        order = demoOrder; // caché corrupta: vuelta al juego de ejemplo
      }
    }
    await _readProgress();
    _restored = true;
    notifyListeners();
  });

  Future<void> _readProgress() async {
    prepared.clear();
    for (final line in order.lines) {
      final stored = await _store.read(_lineKey(line.id));
      prepared[line.id] = (stored ?? 0).clamp(0, line.quantity);
    }
    final storedTotal = await _widget.read();
    if (storedTotal != total) {
      await _widget.update(total);
    }
  }

  /// Suma una unidad a la línea [index]. [StateError] si está completa.
  Future<void> prepare(int index) => _enqueue(() async {
    _checkRestored();
    final line = order.lines[index];
    final current = prepared[line.id] ?? 0;
    if (current >= line.quantity) {
      throw StateError(
        "la línea '${line.title}' ya está completa (${line.quantity})",
      );
    }
    prepared[line.id] = current + 1;
    notifyListeners();
    await _persistLine(line.id);
  });

  /// Resta una unidad a la línea [index]. [StateError] si está a 0.
  Future<void> correct(int index) => _enqueue(() async {
    _checkRestored();
    final line = order.lines[index];
    final current = prepared[line.id] ?? 0;
    if (current <= 0) {
      throw StateError(
        "la línea '${line.title}' no tiene unidades que corregir",
      );
    }
    prepared[line.id] = current - 1;
    notifyListeners();
    await _persistLine(line.id);
  });

  /// Integración optativa: recarga el pedido desde el servidor configurado
  /// explícitamente. Distingue sincronización
  /// correcta sin cambios ([OrderSyncResult.upToDate]) de fallo de red
  /// ([OrderSyncResult.networkError]) y respuesta inválida
  /// ([OrderSyncResult.invalidResponse]); en los casos sin aplicar nada se
  /// conserva íntegro el último estado válido.
  Future<OrderSyncResult> refresh() async {
    final fetcher = _fetcher;
    if (fetcher == null) {
      return OrderSyncResult.networkError;
    }
    return _syncWith(fetcher);
  }

  /// Aplica el pedido de muestra inicial (progreso remoto 2/6) por la misma
  /// ruta de sincronización/controlador. La app lo usa en la primera
  /// ejecución —sin caché previa— para arrancar la demo autónoma con progreso
  /// visible; la versión se deriva de la restaurada, así que nunca retrocede
  /// un pedido más nuevo.
  Future<OrderSyncResult> applySampleSeed() =>
      _syncWith(() async => sampleSeedJson(order.version + 1));

  /// Acción de la demo autónoma: aplica la actualización de muestra
  /// versionada (progreso remoto 4/6, mismo catálogo) exactamente por la
  /// misma ruta de sincronización/controlador que una respuesta del
  /// servidor — validación, guarda de versión, persistencia y widget — pero
  /// sin red, servidor ni configuración alguna. La versión se deriva del
  /// pedido actual (`version + 1`), de modo que también funciona sobre una
  /// instalación anterior cuya caché traiga una versión remota alta, sin
  /// desinstalar ni borrar datos. Es idempotente en contenido.
  Future<OrderSyncResult> applySampleUpdate() =>
      _syncWith(() async => sampleUpdateJson(order.version + 1));

  /// Ruta única de sincronización: descarga/datos → validación → guarda de
  /// versión → aplicación atómica (agregado del widget antes que las líneas)
  /// → caché. La usan tanto la integración HTTP optativa como las acciones
  /// de muestra autónomas.
  Future<OrderSyncResult> _syncWith(OrderFetcher fetcher) async {
    String body;
    try {
      body = await fetcher();
    } catch (_) {
      return OrderSyncResult.networkError; // último estado válido intacto
    }
    Order remote;
    try {
      remote = Order.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } catch (_) {
      return OrderSyncResult.invalidResponse;
    }
    var outcome = OrderSyncResult.upToDate;
    await _enqueue(() async {
      _checkRestored();
      // Respuestas antiguas o repetidas (versión no mayor) se ignoran: el
      // último estado válido no se retrocede ni se pierde. La cola serializa
      // las aplicaciones, así que dos respuestas concurrentes no se pisan.
      if (remote.version <= order.version) {
        return;
      }
      // Resuelve el progreso por línea: si la respuesta trae `prepared` es
      // autoritativo para esa línea (corrección o avance remoto, p. ej. pasar
      // de 2/6 a 4/6 sin tocar la app); si no, conserva lo preparado local
      // recortado a la nueva cantidad.
      final next = <String, int>{};
      for (final line in remote.lines) {
        next[line.id] = (line.prepared ?? prepared[line.id] ?? 0).clamp(
          0,
          line.quantity,
        );
      }
      final projected = next.values.fold(0, (a, b) => a + b);
      if (projected < OrderWidgetController.minValue ||
          projected > OrderWidgetController.maxValue) {
        // total fuera del rango del widget: respuesta inválida, no se aplica
        // nada y se conserva íntegro el último estado válido.
        outcome = OrderSyncResult.invalidResponse;
        return;
      }
      outcome = OrderSyncResult.applied;
      order = remote;
      prepared
        ..clear()
        ..addAll(next);
      // El agregado se persiste antes que las líneas: cada escritura al
      // puente dispara una recarga del widget y el sistema las coalesce;
      // con las líneas primero, un render a mitad de ráfaga muestra el
      // total de la versión anterior (desfase observado en iOS).
      await _widget.update(total);
      for (final line in remote.lines) {
        await _store.write(_lineKey(line.id), next[line.id]!);
      }
      await _cache.write(body);
      notifyListeners();
    });
    return outcome;
  }

  Future<void> _persistLine(String lineId) async {
    await _widget.update(total);
    await _store.write(_lineKey(lineId), prepared[lineId]!);
  }

  void _checkRestored() {
    if (!_restored) {
      throw StateError('restore() debe completarse antes de operar');
    }
  }
}
