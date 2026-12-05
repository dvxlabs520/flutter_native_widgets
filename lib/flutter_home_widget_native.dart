import 'flutter_home_widget_native_platform_interface.dart';

export 'flutter_home_widget_native_definition.dart';

/// Typed API for home screen counters in version 0.1.0.
///
/// The runtime writes to shared native storage before requesting a widget refresh.
/// See CONTRACT-0.1.0.md.
abstract final class CounterWidgets {
  /// Persists [value] for widget [id] and requests a refresh.
  ///
  /// Throws [RangeError] outside the inclusive bounds [min] and [max], which default
  /// to 0 and 99. The native codec rejects incorrectly typed values.
  static Future<void> update(String id, int value, {int min = 0, int max = 99}) async {
    RangeError.checkValueInInterval(value, min, max, 'value');
    return FlutterNativeWidgetsPlatform.instance.updateCounter(id, value);
  }

  /// Returns the stored value for [id], or null if the widget has no stored value.
  static Future<int?> read(String id) {
    return FlutterNativeWidgetsPlatform.instance.readCounter(id);
  }
}
