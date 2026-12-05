import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'flutter_home_widget_native_pigeon.dart';

abstract class FlutterNativeWidgetsPlatform extends PlatformInterface {
  /// Constructs a FlutterNativeWidgetsPlatform.
  FlutterNativeWidgetsPlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterNativeWidgetsPlatform _instance = PigeonFlutterNativeWidgets();

  /// The instance of [FlutterNativeWidgetsPlatform] to use.
  ///
  /// Defaults to [PigeonFlutterNativeWidgets].
  static FlutterNativeWidgetsPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [FlutterNativeWidgetsPlatform] when
  /// they register themselves.
  static set instance(FlutterNativeWidgetsPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<void> updateCounter(String id, int value) {
    throw UnimplementedError('updateCounter() has not been implemented.');
  }

  Future<int?> readCounter(String id) {
    throw UnimplementedError('readCounter() has not been implemented.');
  }

  Future<void> updateWidgetState(String id, int? value, String? status) {
    throw UnimplementedError('updateWidgetState() has not been implemented.');
  }

  Future<String?> readWidgetStatus(String id) {
    throw UnimplementedError('readWidgetStatus() has not been implemented.');
  }
}
