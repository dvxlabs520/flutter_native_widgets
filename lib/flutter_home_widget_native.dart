import 'flutter_home_widget_native_platform_interface.dart';

export 'flutter_home_widget_native_definition.dart';

/// Typed API for home screen counters in version 0.1.0.
///
/// The runtime writes to shared native storage before requesting a widget refresh.
/// See CONTRACT-0.1.0.md and CONTRACT-0.2.0.md.
abstract final class CounterWidgets {
  /// Persists [value] for widget [id] and requests a refresh.
  ///
  /// Throws [RangeError] outside the inclusive bounds [min] and [max], which default
  /// to 0 and 99. The native codec rejects incorrectly typed values.
  static Future<void> update(String id, int value, {int min = 0, int max = 99, String? status}) async {
    RangeError.checkValueInInterval(value, min, max, 'value');
    if (status != null) {
      // Atomic write of both pieces in one channel call and one refresh.
      return FlutterNativeWidgetsPlatform.instance
          .updateWidgetState(id, value, status);
    }
    return FlutterNativeWidgetsPlatform.instance.updateCounter(id, value);
  }

  /// Returns the stored value for [id], or null if the widget has no stored value.
  static Future<int?> read(String id) {
    return FlutterNativeWidgetsPlatform.instance.readCounter(id);
  }

  /// Persists [status] for widget [id] without touching the stored value,
  /// and requests a refresh. Use [update] with the `status` parameter to
  /// write both atomically.
  static Future<void> updateStatus(String id, String status) {
    return FlutterNativeWidgetsPlatform.instance
        .updateWidgetState(id, null, status);
  }

  /// Returns the stored status text for [id], or null if none is stored.
  static Future<String?> readStatus(String id) {
    return FlutterNativeWidgetsPlatform.instance.readWidgetStatus(id);
  }
}
