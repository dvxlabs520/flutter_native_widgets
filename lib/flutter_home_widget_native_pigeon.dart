import 'package:flutter/foundation.dart';

import 'flutter_home_widget_native_platform_interface.dart';
import 'src/messages.g.dart';

/// An implementation of [FlutterNativeWidgetsPlatform] that uses Pigeon, for
/// non-web platforms.
class PigeonFlutterNativeWidgets extends FlutterNativeWidgetsPlatform {
  /// Creates a new plugin implementation instance.
  PigeonFlutterNativeWidgets({@visibleForTesting CounterHostApi? api})
    : _hostApi = api ?? CounterHostApi();

  final CounterHostApi _hostApi;

  @override
  Future<void> updateCounter(String id, int value) {
    return _hostApi.update(id, value);
  }

  @override
  Future<int?> readCounter(String id) {
    return _hostApi.read(id);
  }

  @override
  Future<void> updateWidgetState(String id, int? value, String? status) {
    return _hostApi.updateState(id, value, status);
  }

  @override
  Future<String?> readWidgetStatus(String id) {
    return _hostApi.readStatus(id);
  }
}
