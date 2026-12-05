/// Tracks offline progress for the fictional book order.
///
/// The plugin store and cache retain progress and order details. [applySampleSeed]
/// starts at 2/6 and [applySampleUpdate] moves to 4/6 through the same code used by
/// [refresh] for the optional HTTP endpoint. A network failure preserves the last
/// valid order. Operations are queued so rapid taps and restoration cannot lose or
/// duplicate units.
library;

// ignore_for_file: prefer_initializing_formals
// Private fields cannot use public named initializing formals.

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'generated/order_controller.dart';
import 'order_model.dart';

export 'order_model.dart';

/// Integer key-value store backed by the plugin bridge in the example app.
abstract interface class IntStore {
  Future<void> write(String key, int value);
  Future<int?> read(String key);
}

/// Local cache of the last known order, backed by a file in the app’s documents
/// directory.
abstract interface class OrderCache {
  Future<String?> read();
  Future<void> write(String json);
}

/// Source of remote orders. The example app uses GET /order.
typedef OrderFetcher = Future<String> Function();

/// Outcome of [OrderPreparation.refresh].
enum OrderSyncResult {
  /// A newer version was applied to the order, progress, and widget.
  applied,

  /// The response was valid but its version was the same or older. Synchronization
  /// succeeded.
  upToDate,

  /// The response contained invalid JSON or a total outside the widget range. No
  /// changes were applied.
  invalidResponse,

  /// The server was unreachable or the request timed out.
  networkError,
}

/// Offline preparation progress for each order line.
///
/// [prepare] adds one unit and [correct] subtracts one. Both throw [StateError] at
/// the respective boundary. [restore] reloads the detail and computes the widget
/// total from line counts.
///
/// Sync preserves progress for retained IDs up to the new quantity, drops removed
/// lines, and starts new lines at zero unless the response supplies an explicit
/// prepared count. Invalid responses and network failures preserve the last valid
/// order.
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

  /// Last status note written to the widget, kept for the UI. Restored from
  /// the native store on launch.
  String? statusNote;

  bool _restored = false;
  Future<void> _tail = Future.value();

  bool _isDisposed = false;

  /// Queued writes can finish after the UI is disposed. Complete persistence without
  /// notifying disposed listeners.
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

  /// Restores the last cached order and its per-line progress.
  Future<void> restore() => _enqueue(() async {
    final cached = await _cache.read();
    if (cached != null) {
      try {
        order = Order.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        order = demoOrder; // Fall back to the sample order if the cache is corrupt.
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
    statusNote = await _widget.readStatus() ?? order.note;
  }

  /// Adds one unit to line [index]. Throws [StateError] if the line is complete.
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

  /// Subtracts one unit from line [index]. Throws [StateError] if its count is zero.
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

  /// Refreshes from the optional HTTP endpoint. [OrderSyncResult.upToDate] indicates
  /// a successful check. [OrderSyncResult.networkError] and
  /// [OrderSyncResult.invalidResponse] preserve the last valid state.
  Future<OrderSyncResult> refresh() async {
    final fetcher = _fetcher;
    if (fetcher == null) {
      return OrderSyncResult.networkError;
    }
    return _syncWith(fetcher);
  }

  /// Applies the initial 2/6 sample through the synchronization path on a fresh
  /// offline launch. Uses the restored version to avoid rolling back newer orders.
  Future<OrderSyncResult> applySampleSeed() =>
      _syncWith(() async => sampleSeedJson(order.version + 1));

  /// Applies the built-in 4/6 update through the same validation, version check,
  /// persistence, and widget controller as a server response. Its version follows
  /// the restored order, including orders saved by an earlier release.
  Future<OrderSyncResult> applySampleUpdate() =>
      _syncWith(() async => sampleUpdateJson(order.version + 1));

  /// Shared synchronization path for sample and HTTP updates. Validate the order and
  /// version, persist the total before its lines, and then update the cache.
  Future<OrderSyncResult> _syncWith(OrderFetcher fetcher) async {
    String body;
    try {
      body = await fetcher();
    } catch (_) {
      return OrderSyncResult.networkError; // Keep the last valid state.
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
      // Ignore repeated and older responses. Queuing prevents concurrent updates
      // from overwriting newer state.
      if (remote.version <= order.version) {
        return;
      }
      // An explicit prepared count overrides local progress. Otherwise keep local
      // progress up to the new quantity.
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
        // Reject the entire response if its total exceeds the widget range.
        outcome = OrderSyncResult.invalidResponse;
        return;
      }
      outcome = OrderSyncResult.applied;
      order = remote;
      prepared
        ..clear()
        ..addAll(next);
      // Persist the total first, atomically with the order note when the
      // response carries one. Each bridge write requests a reload, so a render
      // during a burst must already see the current version’s total.
      await _widget.update(total, status: remote.note);
      statusNote = remote.note ?? statusNote;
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

  /// Writes only the widget status text, keeping the stored counter — the
  /// independent-status path. The demo uses it for the pickup-ready flag.
  Future<void> markStatus(String status) => _enqueue(() async {
    _checkRestored();
    // Persist first: the visible note only changes once the write is confirmed,
    // so a failed bridge call never leaves the UI lying about the widget.
    await _widget.updateStatus(status);
    statusNote = status;
    notifyListeners();
  });

  void _checkRestored() {
    if (!_restored) {
      throw StateError('restore() debe completarse antes de operar');
    }
  }
}
