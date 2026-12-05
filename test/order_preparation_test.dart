// ignore_for_file: avoid_relative_lib_imports
// Las fuentes del ejemplo no son parte del paquete publicado; el test las
// ejercita en su ubicación real del repo.
import 'package:flutter_native_widgets/flutter_native_widgets_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

import '../example/order/lib/generated/order_controller.dart';
import '../example/order/lib/order_preparation.dart';

class FakeBridge extends FlutterNativeWidgetsPlatform {
  final values = <String, int>{};
  final updates = <String>[];

  @override
  Future<int?> readCounter(String id) async => values[id];

  @override
  Future<void> updateCounter(String id, int value) async {
    values[id] = value;
    updates.add('$id=$value');
  }
}

class MemCache implements OrderCache {
  String? content;
  bool writeThrows = false;
  @override
  Future<String?> read() async => content;
  @override
  Future<void> write(String json) async {
    if (writeThrows) {
      throw StateError('caché no escribible');
    }
    content = json;
  }
}

class _StoreAdapter implements IntStore {
  _StoreAdapter(this.bridge);
  final FakeBridge bridge;
  @override
  Future<void> write(String key, int value) => bridge.updateCounter(key, value);
  @override
  Future<int?> read(String key) => bridge.readCounter(key);
}

OrderPreparation build(
  FakeBridge bridge,
  MemCache cache, {
  OrderFetcher? fetcher,
}) => OrderPreparation(
  widgetController: const OrderWidgetController(),
  store: _StoreAdapter(bridge),
  cache: cache,
  fetcher: fetcher,
);

void main() {
  late FakeBridge bridge;
  late MemCache cache;
  late OrderPreparation preparation;

  setUp(() {
    bridge = FakeBridge();
    FlutterNativeWidgetsPlatform.instance = bridge;
    cache = MemCache();
    preparation = build(bridge, cache);
  });

  test('estado inicial: demo 2+1+3=6, todo a 0', () async {
    await preparation.restore();
    expect(preparation.total, 0);
    expect(preparation.totalUnits, 6);
    expect(preparation.complete, isFalse);
    expect(preparation.order.lines.map((l) => l.quantity), [2, 1, 3]);
  });

  test('preparar por línea persiste línea y agregado del widget', () async {
    await preparation.restore();
    await preparation.prepare(0);
    await preparation.prepare(0);
    await preparation.prepare(2);
    expect(preparation.total, 3);
    expect(bridge.values['flutter_native_widgets.order'], 3);
    expect(bridge.values['flutter_native_widgets.order.line.l1'], 2);
    expect(bridge.values['flutter_native_widgets.order.line.l3'], 1);
  });

  test('exceso rechazado con StateError sin persistir nada', () async {
    await preparation.restore();
    await preparation.prepare(1); // línea l2: máximo 1
    final writesBefore = bridge.updates.length;
    await expectLater(preparation.prepare(1), throwsStateError);
    expect(preparation.preparedAt(1), 1);
    expect(bridge.updates.length, writesBefore);
  });

  test('corregir resta de a una unidad y rechaza en cero', () async {
    await preparation.restore();
    await preparation.prepare(0);
    await preparation.correct(0);
    expect(preparation.preparedAt(0), 0);
    expect(bridge.values['flutter_native_widgets.order'], 0);
    await expectLater(preparation.correct(0), throwsStateError);
  });

  test('pulsaciones rápidas no pierden ni duplican unidades', () async {
    await preparation.restore();
    final results = await Future.wait([
      for (var i = 0; i < 3; i++)
        preparation.prepare(0).then((_) => true).catchError((_) => false),
      for (var i = 0; i < 2; i++)
        preparation.prepare(2).then((_) => true).catchError((_) => false),
    ]);
    expect(results.where((ok) => ok).length, 4);
    expect(preparation.preparedAt(0), 2);
    expect(preparation.preparedAt(2), 2);
    expect(preparation.total, 4);
    expect(bridge.values['flutter_native_widgets.order'], 4);
  });

  test('completar 6/6 marca listo', () async {
    await preparation.restore();
    for (var i = 0; i < preparation.order.lines.length; i++) {
      while (preparation.preparedAt(i) < preparation.order.lines[i].quantity) {
        await preparation.prepare(i);
      }
    }
    expect(preparation.total, 6);
    expect(preparation.complete, isTrue);
    expect(bridge.values['flutter_native_widgets.order'], 6);
  });

  test('restauración tras cierre recupera detalle y progreso', () async {
    await preparation.restore();
    await preparation.prepare(0);
    await preparation.prepare(2);
    await preparation.prepare(2);
    final restored = build(bridge, cache);
    await restored.restore();
    expect(restored.preparedAt(0), 1);
    expect(restored.preparedAt(2), 2);
    expect(restored.total, 3);
  });

  test('restauración recalcula agregado divergente desde las líneas', () async {
    bridge.values['flutter_native_widgets.order.line.l1'] = 2;
    bridge.values['flutter_native_widgets.order.line.l3'] = 3;
    bridge.values['flutter_native_widgets.order'] = 1; // divergente
    await preparation.restore();
    expect(preparation.total, 5);
    expect(bridge.values['flutter_native_widgets.order'], 5);
  });

  test('operar antes de restore lanza StateError', () async {
    await expectLater(preparation.prepare(0), throwsStateError);
  });

  group('sincronización con el servidor de ejemplo', () {
    const remote =
        '{"version": 2, "lines": ['
        '{"id": "l1", "title": "El nombre de la rosa (ejemplo)", "quantity": 4},'
        '{"id": "l9", "title": "Nuevo título (ejemplo)", "quantity": 2}]}';

    test(
      'refresh aplica líneas nuevas conservando progreso recortado',
      () async {
        await preparation.restore();
        preparation = build(bridge, cache, fetcher: () async => remote);
        await preparation.restore();
        await preparation.prepare(0);
        await preparation.prepare(0);
        await preparation.prepare(2); // l3 desaparecerá
        final ok = await preparation.refresh();
        expect(ok, OrderSyncResult.applied);
        expect(preparation.order.version, 2);
        expect(preparation.order.lines.map((l) => l.id), ['l1', 'l9']);
        expect(preparation.preparedAt(0), 2); // conservado
        expect(preparation.preparedAt(1), 0); // nueva a 0
        expect(preparation.prepared.containsKey('l3'), isFalse);
        expect(preparation.totalUnits, 6);
        expect(bridge.values['flutter_native_widgets.order'], 2);
        expect(cache.content, remote); // caché persistida
      },
    );

    test('refresh recorta lo preparado cuando baja la cantidad', () async {
      const shrunk =
          '{"version": 3, "lines": ['
          '{"id": "l1", "title": "t", "quantity": 1}]}';
      preparation = build(bridge, cache, fetcher: () async => shrunk);
      await preparation.restore();
      await preparation.prepare(0);
      await preparation.prepare(0);
      await preparation.refresh();
      expect(preparation.preparedAt(0), 1);
      expect(bridge.values['flutter_native_widgets.order.line.l1'], 1);
      expect(bridge.values['flutter_native_widgets.order'], 1);
    });

    test('fallo de red conserva íntegro el último estado válido', () async {
      preparation = build(
        bridge,
        cache,
        fetcher: () async => throw Exception('sin red'),
      );
      await preparation.restore();
      await preparation.prepare(0);
      final ok = await preparation.refresh();
      expect(ok, OrderSyncResult.networkError);
      expect(preparation.order.version, 0); // demo intacto
      expect(preparation.preparedAt(0), 1);
      expect(preparation.total, 1);
      expect(bridge.values['flutter_native_widgets.order'], 1);
    });

    test(
      'respuesta inválida conserva el estado igual que un fallo de red',
      () async {
        preparation = build(bridge, cache, fetcher: () async => 'no es json');
        await preparation.restore();
        await preparation.prepare(0);
        expect(await preparation.refresh(), OrderSyncResult.invalidResponse);
        expect(preparation.preparedAt(0), 1);
        expect(preparation.order.version, 0);
      },
    );

    test(
      'tras refresh, restore usa la caché del servidor y no el demo',
      () async {
        preparation = build(bridge, cache, fetcher: () async => remote);
        await preparation.restore();
        await preparation.refresh();
        await preparation.prepare(1); // l9
        final reopened = build(bridge, cache);
        await reopened.restore();
        expect(reopened.order.version, 2);
        expect(reopened.order.lines.map((l) => l.id), ['l1', 'l9']);
        expect(reopened.preparedAt(1), 1);
      },
    );

    test(
      'respuesta antigua o repetida se ignora sin retroceder el estado',
      () async {
        var responses = [remote];
        preparation = build(
          bridge,
          cache,
          fetcher: () async => responses.removeAt(0),
        );
        await preparation.restore();
        await preparation.refresh();
        expect(preparation.order.version, 2);
        // la misma respuesta otra vez: no aplica
        responses.add(remote);
        expect(await preparation.refresh(), OrderSyncResult.upToDate);
        expect(preparation.order.version, 2);
        // una versión anterior tampoco retrocede
        responses.add(
          '{"version": 1, "lines": [{"id": "l0", "title": "viejo", "quantity": 9}]}',
        );
        expect(await preparation.refresh(), OrderSyncResult.upToDate);
        expect(preparation.order.version, 2);
        expect(preparation.order.lines.map((l) => l.id), ['l1', 'l9']);
      },
    );

    test('dos refrescos concurrentes aplican solo la versión mayor una vez', () async {
      const newer =
          '{"version": 5, "lines": [{"id": "l5", "title": "nuevo", "quantity": 2}]}';
      preparation = build(bridge, cache, fetcher: () async => newer);
      await preparation.restore();
      final results = await Future.wait([
        preparation.refresh(),
        preparation.refresh(),
      ]);
      expect(
        results.where((r) => r == OrderSyncResult.applied).length,
        1,
      );
      expect(preparation.order.version, 5);
      expect(preparation.totalUnits, 2);
      expect(bridge.values['flutter_native_widgets.order'], 0);
    });

    test('progreso remoto preparado se adopta y actualiza el controlador sin edición local', () async {
      // mismo juego de líneas que el demo, pero el servidor avanza el
      // progreso: l1 2/2 y l3 2/3 -> total 4/6 sin tocar prepare()
      const advanced =
          '{"version": 2, "lines": ['
          '{"id": "l1", "title": "El nombre de la rosa (ejemplo)", "quantity": 2, "prepared": 2},'
          '{"id": "l2", "title": "Cien años de soledad (ejemplo)", "quantity": 1, "prepared": 0},'
          '{"id": "l3", "title": "La sombra del viento (ejemplo)", "quantity": 3, "prepared": 2}]}';
      preparation = build(bridge, cache, fetcher: () async => advanced);
      await preparation.restore();
      expect(preparation.total, 0);
      expect(
        bridge.values['flutter_native_widgets.order'],
        0,
      ); // restore normaliza el agregado
      final ok = await preparation.refresh();
      expect(ok, OrderSyncResult.applied);
      expect(preparation.preparedAt(0), 2);
      expect(preparation.preparedAt(1), 0);
      expect(preparation.preparedAt(2), 2);
      expect(preparation.total, 4);
      // el controlador público queda actualizado: el widget muestra 4/6
      expect(bridge.values['flutter_native_widgets.order'], 4);
      expect(bridge.values['flutter_native_widgets.order.line.l1'], 2);
      expect(bridge.values['flutter_native_widgets.order.line.l3'], 2);
    });

    test('lineas sin prepared remoto conservan el progreso local', () async {
      const mixed =
          '{"version": 2, "lines": ['
          '{"id": "l1", "title": "t", "quantity": 2, "prepared": 2},'
          '{"id": "l2", "title": "u", "quantity": 1},'
          '{"id": "l3", "title": "v", "quantity": 3}]}';
      preparation = build(bridge, cache, fetcher: () async => mixed);
      await preparation.restore();
      await preparation.prepare(1); // l2 local = 1
      await preparation.prepare(2); // l3 local = 1
      await preparation.refresh();
      expect(preparation.preparedAt(0), 2); // remoto autoritativo
      expect(preparation.preparedAt(1), 1); // local conservado
      expect(preparation.preparedAt(2), 1); // local conservado
      expect(preparation.total, 4);
    });

    test('total remoto fuera de rango invalida la respuesta entera', () async {
      // suma de prepared 7 > max 6 del widget: no se aplica nada
      const over =
          '{"version": 2, "lines": ['
          '{"id": "l1", "title": "t", "quantity": 5, "prepared": 4},'
          '{"id": "l2", "title": "u", "quantity": 5, "prepared": 3}]}';
      preparation = build(bridge, cache, fetcher: () async => over);
      await preparation.restore();
      await preparation.prepare(0);
      final before = Map<String, int>.from(bridge.values);
      expect(await preparation.refresh(), OrderSyncResult.invalidResponse);
      expect(preparation.order.version, 0); // estado intacto
      expect(preparation.preparedAt(0), 1);
      expect(bridge.values, before); // ni una escritura
    });

    test('criterio de cierre: POST cambia solo prepared de 2 a 4 con total 6 constante', () async {
      // v2: pedido completo (2+1+3=6) con progreso remoto 1+0+1 = 2/6
      const v2 =
          '{"version": 2, "lines": ['
          '{"id": "l1", "title": "El nombre de la rosa (ejemplo)", "quantity": 2, "prepared": 1},'
          '{"id": "l2", "title": "Cien años de soledad (ejemplo)", "quantity": 1, "prepared": 0},'
          '{"id": "l3", "title": "La sombra del viento (ejemplo)", "quantity": 3, "prepared": 1}]}';
      // v3: mismas líneas y cantidades; SOLO cambian las unidades preparadas
      // a 2+0+2 = 4/6
      const v3 =
          '{"version": 3, "lines": ['
          '{"id": "l1", "title": "El nombre de la rosa (ejemplo)", "quantity": 2, "prepared": 2},'
          '{"id": "l2", "title": "Cien años de soledad (ejemplo)", "quantity": 1, "prepared": 0},'
          '{"id": "l3", "title": "La sombra del viento (ejemplo)", "quantity": 3, "prepared": 2}]}';
      final responses = [v2, v3];
      preparation = build(
        bridge,
        cache,
        fetcher: () async => responses.removeAt(0),
      );
      await preparation.restore();

      // primer refresh: la app adopta 2/6 sin tocar prepare()
      expect(await preparation.refresh(), OrderSyncResult.applied);
      expect(preparation.total, 2);
      expect(preparation.totalUnits, 6);
      expect(bridge.values['flutter_native_widgets.order'], 2);

      // segundo refresh (nueva versión): el controlador generado recibe 4,
      // sin una sola preparación local en todo el flujo
      expect(await preparation.refresh(), OrderSyncResult.applied);
      expect(preparation.total, 4);
      expect(preparation.preparedAt(0), 2);
      expect(preparation.preparedAt(1), 0);
      expect(preparation.preparedAt(2), 2);
      expect(bridge.values['flutter_native_widgets.order'], 4);
      expect(bridge.values['flutter_native_widgets.order.line.l1'], 2);
      expect(bridge.values['flutter_native_widgets.order.line.l3'], 2);
      // el controlador generado lee exactamente lo que verá el widget
      expect(await const OrderWidgetController().read(), 4);
    });

    test(
      '200 correcto sin cambios de versión es upToDate, no error de red',
      () async {
        // el servidor responde 200 con la misma versión ya aplicada: la
        // sincronización funcionó y no hay nada que aplicar — no es fallo.
        const v2 =
            '{"version": 2, "lines": ['
            '{"id": "l1", "title": "t", "quantity": 2, "prepared": 1}]}';
        final responses = [v2, v2];
        preparation = build(
          bridge,
          cache,
          fetcher: () async => responses.removeAt(0),
        );
        await preparation.restore();
        expect(await preparation.refresh(), OrderSyncResult.applied);
        expect(preparation.order.version, 2);
        // misma respuesta otra vez: servidor accesible, sin cambios
        expect(await preparation.refresh(), OrderSyncResult.upToDate);
        expect(preparation.total, 1);
        expect(bridge.values['flutter_native_widgets.order'], 1);
      },
    );

    test(
      'regresión iOS: el agregado se persiste antes que las líneas',
      () async {
        // cada escritura al puente dispara una recarga del widget y el
        // sistema coalesce la ráfaga: si una línea se escribiera antes que
        // el agregado, un render a mitad de operación mostraría el total de
        // la versión anterior (desfase de una versión observado por QA).
        const advanced =
            '{"version": 2, "lines": ['
            '{"id": "l1", "title": "t", "quantity": 2, "prepared": 2},'
            '{"id": "l2", "title": "u", "quantity": 1, "prepared": 0},'
            '{"id": "l3", "title": "v", "quantity": 3, "prepared": 2}]}';
        preparation = build(bridge, cache, fetcher: () async => advanced);
        await preparation.restore();

        void expectAggregateFirst(String aggEntry) {
          final aggIndex = bridge.updates.indexOf(aggEntry);
          final firstLine = bridge.updates.indexWhere(
            (u) => u.contains('.line.'),
          );
          expect(aggIndex, isNonNegative, reason: 'falta el agregado');
          expect(firstLine, isNonNegative, reason: 'faltan las líneas');
          expect(aggIndex, lessThan(firstLine));
        }

        // refresco con progreso remoto: agregado 4 antes que las líneas
        bridge.updates.clear();
        await preparation.refresh();
        expectAggregateFirst('flutter_native_widgets.order=4');

        // prepare local: agregado 5 antes que la línea
        bridge.updates.clear();
        await preparation.prepare(1);
        expectAggregateFirst('flutter_native_widgets.order=5');
      },
    );
  });

  group('demo autónoma de muestra (sin servidor)', () {
    test(
      'primera ejecución: la siembra deja 2/6 por la ruta de sincronización',
      () async {
        // arranque de la app sin caché previa: restore + applySampleSeed
        await preparation.restore();
        final result = await preparation.applySampleSeed();
        expect(result, OrderSyncResult.applied);
        expect(preparation.total, 2);
        expect(preparation.preparedAt(0), 1);
        expect(preparation.preparedAt(1), 0);
        expect(preparation.preparedAt(2), 1);
        expect(preparation.order.version, 1);
        // el controlador generado queda actualizado: el widget muestra 2/6
        expect(await const OrderWidgetController().read(), 2);
      },
    );

    test(
      'acción de muestra: 2/6 → 4/6 sin preparar localmente, versión derivada',
      () async {
        await preparation.restore();
        await preparation.applySampleSeed();
        final result = await preparation.applySampleUpdate();
        expect(result, OrderSyncResult.applied);
        expect(preparation.order.version, 2);
        expect(preparation.preparedAt(0), 2);
        expect(preparation.preparedAt(1), 0);
        expect(preparation.preparedAt(2), 2);
        expect(preparation.total, 4);
        // el controlador generado lee exactamente lo que verá el widget: 4/6
        expect(await const OrderWidgetController().read(), 4);
        expect(bridge.values['flutter_native_widgets.order.line.l1'], 2);
        expect(bridge.values['flutter_native_widgets.order.line.l3'], 2);
        // persistió la versión aplicada en la caché
        expect(cache.content, contains('"version":2'));
      },
    );

    test(
      'la acción funciona sobre una instalación con versión remota alta',
      () async {
        // APK anterior del usuario: caché v50 con líneas ajenas al demo.
        // Sin desinstalar ni borrar datos, la acción deriva v51 y converge
        // al juego de muestra canónico.
        cache.content =
            '{"version": 50, "lines": [{"id": "x9", "title": "ajeno", "quantity": 9}]}';
        await preparation.restore();
        expect(preparation.order.version, 50);
        final result = await preparation.applySampleUpdate();
        expect(result, OrderSyncResult.applied);
        expect(preparation.order.version, 51);
        expect(preparation.order.lines.map((l) => l.id), ['l1', 'l2', 'l3']);
        expect(preparation.total, 4);
        expect(await const OrderWidgetController().read(), 4);
      },
    );

    test(
      'la actualización de muestra es determinista: el progreso remoto corrige ediciones locales',
      () async {
        await preparation.restore();
        await preparation.applySampleSeed();
        await preparation.correct(0); // l1 1→0 local
        await preparation.prepare(1); // l2 0→1 local
        expect(preparation.total, 2);
        await preparation.applySampleUpdate();
        expect(preparation.preparedAt(0), 2); // la muestra gana en su línea
        expect(preparation.preparedAt(1), 0); // prepared explícito 0
        expect(preparation.preparedAt(2), 2);
        expect(preparation.total, 4);
      },
    );

    test(
      'recorrido tras reinicio: la muestra aplicada se conserva al reabrir',
      () async {
        await preparation.restore();
        await preparation.applySampleSeed();
        await preparation.applySampleUpdate();
        expect(preparation.total, 4);
        // “cierra” y “reabre”: nueva instancia sobre el mismo puente y caché
        final reopened = build(bridge, cache);
        await reopened.restore();
        expect(reopened.order.version, 2);
        expect(reopened.preparedAt(0), 2);
        expect(reopened.preparedAt(1), 0);
        expect(reopened.preparedAt(2), 2);
        expect(reopened.total, 4);
        expect(await const OrderWidgetController().read(), 4);
      },
    );

    test(
      'sin endpoint configurado no hay red y la demo funciona offline',
      () async {
        // build() sin fetcher: refresh es networkError sin tocar nada y la
        // acción de muestra no lo necesita.
        await preparation.restore();
        expect(await preparation.refresh(), OrderSyncResult.networkError);
        expect(preparation.total, 0); // intacto, sin escrituras espurias
        expect(await preparation.applySampleUpdate(), OrderSyncResult.applied);
        expect(preparation.total, 4);
      },
    );

    test(
      'la siembra nunca retrocede un pedido más nuevo restaurado',
      () async {
        // reinstalación con caché: aunque main.dart no siembra en ese caso,
        // la propia operación es inocua sobre una versión mayor
        cache.content =
            '{"version": 7, "lines": [{"id": "l1", "title": "t", "quantity": 2, "prepared": 2}]}';
        await preparation.restore();
        // una siembra derivada sí aplica (v8) — la guarda de versión manda
        final result = await preparation.applySampleSeed();
        expect(result, OrderSyncResult.applied);
        expect(preparation.order.version, 8);
        expect(preparation.total, 2); // contenido de siembra 2/6
      },
    );

    test(
      'fallo de caché al aplicar no corrompe el estado en memoria y el error propaga',
      () async {
        // la escritura de caché es el último paso de la aplicación: si falla
        // (Documents no escribible), el pedido queda íntegro en memoria y en
        // el puente del widget, y el error propaga para mostrarse — no hay
        // estado a medias silencioso.
        cache.writeThrows = true;
        await preparation.restore();
        await expectLater(preparation.applySampleSeed(), throwsStateError);
        expect(preparation.total, 2);
        expect(preparation.order.version, 1);
        expect(await const OrderWidgetController().read(), 2);
        expect(bridge.values['flutter_native_widgets.order.line.l1'], 1);
      },
    );
  });
}
