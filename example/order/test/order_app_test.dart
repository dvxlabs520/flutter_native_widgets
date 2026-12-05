// Smoke de la demo autónoma: instalación limpia sin red, acción de muestra
// desde la UI y reapertura conservando el progreso. Nacido como reproducción
// de QA (setState tras dispose, versión v0 al tocar enseguida); ver
// example/order/README.md. La red está bloqueada: cualquier intento de
// conexión hace fallar el test — la demo no necesita servidor.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_native_widgets/flutter_native_widgets_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';

class PuenteDePrueba extends FlutterNativeWidgetsPlatform {
  final valores = <String, int>{};
  @override
  Future<int?> readCounter(String key) async => valores[key];
  @override
  Future<void> updateCounter(String key, int value) async {
    valores[key] = value;
  }
}

void main() {
  testWidgets(
    'instalación limpia sin red, actualización desde la UI y reapertura',
    (tester) async {
      final cache = await tester.runAsync(
        () => Directory.systemTemp.createTemp('fnw-pedido-cache-'),
      );
      final puente = PuenteDePrueba();
      FlutterNativeWidgetsPlatform.instance = puente;
      var conexiones = 0;
      Future<void> espera(String texto) async {
        final limite = DateTime.now().add(const Duration(seconds: 5));
        while (find.text(texto).evaluate().isEmpty &&
            DateTime.now().isBefore(limite)) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        expect(find.text(texto), findsOneWidget);
      }

      await IOOverrides.runZoned(
        () => HttpOverrides.runZoned(
          () async {
            // arranque autónomo: siembra 2/6 sin red y persiste el agregado
            await tester.pumpWidget(const OrderApp());
            await espera('2/6 preparado');
            expect(puente.valores['flutter_native_widgets.order'], 2);

            // acción de muestra desde la UI: 4/6 sin preparar manualmente
            await tester.tap(find.byKey(const Key('sample-update')));
            await espera('4/6 preparado');
            expect(puente.valores['flutter_native_widgets.order'], 4);

            // reapertura inmediata: conserva 4/6 y no rompe tras dispose
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(const OrderApp());
            await espera('4/6 preparado');
            expect(puente.valores['flutter_native_widgets.order'], 4);
            expect(conexiones, 0);
          },
          createHttpClient: (_) {
            conexiones++;
            throw StateError('La demo intentó usar la red');
          },
        ),
        getSystemTempDirectory: () => cache!,
      );
    },
  );
}
