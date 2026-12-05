import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../lib/generated/order_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('actualización tipada persiste y se lee de vuelta en el almacén nativo', (tester) async {
    const controller = OrderWidgetController();
    await controller.update(3);
    expect(await controller.read(), 3);
    await controller.update(6);
    expect(await controller.read(), 6);
    await controller.update(0);
    expect(await controller.read(), 0);
  });

  testWidgets('el rango 0..6 se impone antes de tocar la plataforma', (tester) async {
    const controller = OrderWidgetController();
    expect(() => controller.update(7), throwsRangeError);
    expect(() => controller.update(-1), throwsRangeError);
  });
}
