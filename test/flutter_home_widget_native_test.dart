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

  String? lastStatus;
  bool stateUsed = false;

  @override
  Future<void> updateWidgetState(String id, int? value, String? status) {
    stateUsed = true;
    lastId = id;
    lastValue = value;
    lastStatus = status;
    return Future.value();
  }

  @override
  Future<String?> readWidgetStatus(String id) => Future.value('en marcha');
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

  test('update with status writes both atomically through updateState', () async {
    final fakePlatform = MockFlutterNativeWidgetsPlatform();
    FlutterNativeWidgetsPlatform.instance = fakePlatform;

    await CounterWidgets.update('app.counter', 4, status: 'casi listo');

    expect(fakePlatform.stateUsed, isTrue);
    expect(fakePlatform.lastValue, 4);
    expect(fakePlatform.lastStatus, 'casi listo');
  });

  test('update without status keeps the legacy counter channel', () async {
    final fakePlatform = MockFlutterNativeWidgetsPlatform();
    FlutterNativeWidgetsPlatform.instance = fakePlatform;

    await CounterWidgets.update('app.counter', 4);

    expect(fakePlatform.stateUsed, isFalse);
  });

  test('updateStatus writes only the status piece', () async {
    final fakePlatform = MockFlutterNativeWidgetsPlatform();
    FlutterNativeWidgetsPlatform.instance = fakePlatform;

    await CounterWidgets.updateStatus('app.counter', 'listo');

    expect(fakePlatform.stateUsed, isTrue);
    expect(fakePlatform.lastValue, isNull);
    expect(fakePlatform.lastStatus, 'listo');
  });

  test('readStatus delegates to the platform', () async {
    final fakePlatform = MockFlutterNativeWidgetsPlatform();
    FlutterNativeWidgetsPlatform.instance = fakePlatform;

    expect(await CounterWidgets.readStatus('app.counter'), 'en marcha');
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
