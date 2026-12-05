import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_home_widget_native/flutter_home_widget_native.dart';
import 'package:flutter_home_widget_native/flutter_home_widget_native_pigeon.dart';
import 'package:flutter_home_widget_native/flutter_home_widget_native_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockFlutterNativeWidgetsPlatform
    with MockPlatformInterfaceMixin
    implements FlutterNativeWidgetsPlatform {
  String? lastId;
  int? lastValue;

  @override
  Future<void> updateCounter(String id, int value) {
    lastId = id;
    lastValue = value;
    return Future.value();
  }

  @override
  Future<int?> readCounter(String id) => Future.value(7);
}

void main() {
  final initialPlatform = FlutterNativeWidgetsPlatform.instance;

  test('PigeonFlutterNativeWidgets is the default instance', () {
    expect(initialPlatform, isInstanceOf<PigeonFlutterNativeWidgets>());
  });

  test('update delegates to the platform', () async {
    final fakePlatform = MockFlutterNativeWidgetsPlatform();
    FlutterNativeWidgetsPlatform.instance = fakePlatform;

    await CounterWidgets.update('flutter_native_widgets.counter', 3);

    expect(fakePlatform.lastId, 'flutter_native_widgets.counter');
    expect(fakePlatform.lastValue, 3);
  });

  test('update rejects values outside the agreed range', () {
    expectLater(
      CounterWidgets.update('flutter_native_widgets.counter', 100),
      throwsA(isA<RangeError>()),
    );
  });

  test('read returns the persisted value', () async {
    FlutterNativeWidgetsPlatform.instance = MockFlutterNativeWidgetsPlatform();
    expect(await CounterWidgets.read('flutter_native_widgets.counter'), 7);
  });
}
