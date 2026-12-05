import '../ir/widget_ir.dart';

/// Value type admitted by a counter widget in 0.1.0.
enum CounterValueType { integer }

/// Declarative definition of a home-screen counter widget.
///
/// This is the declarative DSL: one `const` object declares the whole widget. The
/// `fnw` CLI reads the declaration statically (without executing it), emits
/// the IR consumed by the native generators and a typed Dart controller.
/// See CONTRACT-0.1.0.md and its additive extension CONTRACT-0.2.0.md.
///
/// References to fields are checked by the type system itself — reading a
/// getter that does not exist (for example `definition.foo`) is a
/// compile-time error that names the field — and `fnw analyze` reports the
/// same class of diagnostic inside declaration files.
final class CounterWidgetDefinition {
  const CounterWidgetDefinition({
    required this.id,
    required this.initialValue,
    required this.type,
    this.min = 0,
    this.max = 99,
    this.title = 'Counter',
    this.displayTemplate,
    this.initialStatus,
  });

  /// Unique widget identifier. On iOS it is the storage key inside the App
  /// Group `UserDefaults`; on Android, the key inside the shared store
  /// persisted by the app.
  final String id;

  /// Value shown when the native store is still empty.
  final int initialValue;

  /// Counter data type. Only [CounterValueType.integer] exists in 0.1.0.
  final CounterValueType type;

  /// Lower bound of the counter range.
  final int min;

  /// Upper bound of the counter range.
  final int max;

  /// Human-readable name rendered under the value and used natively as the
  /// widget display name.
  final String title;

  /// Optional template for the main display text, with `{value}` as the
  /// counter placeholder — e.g. `'Order (demo): {value}/6'`. When null the
  /// widget renders the bare value. References in the template are validated
  /// against the declared fields by `fnw analyze`.
  ///
  /// A real newline in the template splits the widget layout into
  /// independent lines: the first keeps the display style and the rest are
  /// rendered as adaptive captions — e.g. `'{value}/6\n{status}'` shows the
  /// counter large with the status text below it.
  final String? displayTemplate;

  /// Optional status text independent of the counter value — e.g.
  /// `'on time'` or `'2 items left'`. It is persisted natively beside the
  /// value and can be interpolated in [displayTemplate] as `{status}`.
  /// Updating only the value preserves the stored status and vice versa.
  final String? initialStatus;

  /// IR handed to the native (Swift/Kotlin) generators.
  WidgetIr toIr() => WidgetIr.counter(
    id: id,
    displayName: title,
    initialValue: initialValue,
    min: min,
    max: max,
    initialStatus: initialStatus,
  );
}
