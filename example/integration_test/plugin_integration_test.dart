// This is a basic Flutter integration test.
//
// Since integration tests run in a full Flutter application, they can interact
// with the host side of a plugin implementation, unlike Dart unit tests.
//
// For more information about Flutter integration tests, please see
// https://flutter.dev/to/integration-testing

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:flutter_native_widgets_example/generated/counter_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const controller = CounterWidgetController();

  testWidgets('update persists the counter and read returns it', (
    WidgetTester tester,
  ) async {
    await controller.update(2);
    final stored = await controller.read();
    expect(stored, 2);
  });

  testWidgets('update rejects a value outside the agreed range', (
    WidgetTester tester,
  ) async {
    // Un valor fuera de 0..99 se rechaza en la capa tipada, sin tocar el
    // almacén nativo; un tipo incorrecto lo rechaza el codec Pigeon.
    await expectLater(controller.update(1000), throwsA(isA<RangeError>()));
    expect(await controller.read(), 2);
  });
}
