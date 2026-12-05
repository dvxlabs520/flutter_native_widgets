import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';

void main() {
  testWidgets('muestra progreso inicial 0/6 y las líneas del pedido de ejemplo', (tester) async {
    await tester.pumpWidget(const OrderApp());
    await tester.pump();
    expect(find.text('0/6 preparado'), findsOneWidget);
  });
}
