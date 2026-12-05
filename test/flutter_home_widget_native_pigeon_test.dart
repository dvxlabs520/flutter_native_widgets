import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_home_widget_native/flutter_home_widget_native_pigeon.dart';
import 'package:flutter_home_widget_native/src/messages.g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('updateCounter calls update on the host api', () async {
    final api = FakeCounterHostApi();
    final plugin = PigeonFlutterNativeWidgets(api: api);

    await plugin.updateCounter('flutter_native_widgets.counter', 2);

    expect(api.lastId, 'flutter_native_widgets.counter');
    expect(api.lastValue, 2);
  });

  test('readCounter returns the stored value', () async {
    final api = FakeCounterHostApi()..storedValue = 9;
    final plugin = PigeonFlutterNativeWidgets(api: api);

    expect(await plugin.readCounter('flutter_native_widgets.counter'), 9);
  });
}

/// Fake implementation of the Pigeon API that records calls.
class FakeCounterHostApi implements CounterHostApi {
  String? lastId;
  int? lastValue;
  int? storedValue;

  @override
  Future<void> update(String id, int value) async {
    lastId = id;
    lastValue = value;
  }

  @override
  Future<int?> read(String id) async => storedValue;

  @override
  Future<void> updateState(String id, int? value, String? status) async {
    lastId = id;
    lastValue = value;
    lastStatus = status;
  }

  @override
  Future<String?> readStatus(String id) async => storedStatus;

  String? lastStatus;
  String? storedStatus;

  @override
  // ignore: non_constant_identifier_names
  BinaryMessenger? get pigeonVar_binaryMessenger => null;

  @override
  // ignore: non_constant_identifier_names
  String get pigeonVar_messageChannelSuffix => '';
}
