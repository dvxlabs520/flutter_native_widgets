/// Reference contract for milestone 1 of `PLAN-0.1.0.md`. QA uses it to specify the
/// ID, initial value, type, range, and update call for valid and invalid fixtures.
/// The package generator and runtime define the shipping API.
library;

/// Counter data type supported in 0.1.0.
enum CounterValueType { integer }

/// Typed definition of a home screen counter.
class CounterDefinition {
  const CounterDefinition({
    required this.id,
    required this.initialValue,
    required this.type,
    this.min = 0,
    this.max = 99,
  });

  /// Unique widget identifier and native storage key on both platforms.
  final String id;

  /// Value shown when native storage is empty.
  final int initialValue;

  /// Counter data type. Version 0.1.0 supports integers.
  final CounterValueType type;

  /// Inclusive lower bound.
  final int min;

  /// Inclusive upper bound.
  final int max;
}

/// Update operation exposed to the Flutter app by the native bridge.
abstract class CounterUpdateApi {
  /// Persists [value] and requests a refresh for widget [id]. Rejects values outside
  /// the agreed type or range.
  Future<void> update(String id, int value);
}