// Exercise a fresh offline install, the sample update button, and reopening the app.
// Block network connections and check that early taps and disposal leave progress
// consistent.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_home_widget_native/flutter_home_widget_native_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';
import '../lib/order_preparation.dart';

class PuenteDePrueba extends FlutterNativeWidgetsPlatform {
  final valores = <String, int>{};
  final estados = <String, String>{};
  @override
  Future<int?> readCounter(String key) async => valores[key];
  @override
  Future<void> updateCounter(String key, int value) async {
    valores[key] = value;
  }

  @override
  Future<void> updateWidgetState(String key, int? value, String? status) async {
    if (value != null) valores[key] = value;
    if (status != null) estados[key] = status;
  }

  @override
  Future<String?> readWidgetStatus(String key) async => estados[key];
}

/// Reproduce an unwritable iOS Documents directory. An absent HOME previously
/// produced a null/Documents path and a startup exception.
class CacheRota implements OrderCache {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String json) async =>
      throw const FileSystemException('Cannot open file', 'null/Documents/order_cache.json');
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
            // A fresh offline launch seeds 2/6 and persists the total.
            await tester.pumpWidget(const OrderApp());
            await espera('2/6 preparado');
            expect(puente.valores['flutter_native_widgets.order'], 2);

            // The sample button moves to 4/6 without manual preparation.
            await tester.tap(find.byKey(const Key('sample-update')));
            await espera('4/6 preparado');
            expect(puente.valores['flutter_native_widgets.order'], 4);

            // Reopening immediately preserves 4/6 and handles disposal.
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

  testWidgets(
    'fallo realista de caché no bloquea el arranque: aviso visible y demo usable',
    (tester) async {
      final puente = PuenteDePrueba();
      FlutterNativeWidgetsPlatform.instance = puente;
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

      await tester.pumpWidget(OrderApp(cache: CacheRota()));
      // Storage failure leaves the demo usable in memory with a visible warning.
      await espera('2/6 preparado');
      expect(
        find.text(
          'sin almacenamiento local: el pedido no se conservará al cerrar',
        ),
        findsOneWidget,
      );
      // The widget bridge receives the total and the UI remains usable.
      expect(puente.valores['flutter_native_widgets.order'], 2);
      await tester.tap(find.byKey(const Key('sample-update')));
      await espera('4/6 preparado');
      expect(puente.valores['flutter_native_widgets.order'], 4);
    },
  );
}
