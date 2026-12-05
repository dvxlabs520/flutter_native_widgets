import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_native_widgets/flutter_native_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'generated/order_controller.dart';
import 'order_preparation.dart';

/// Controlador tipado generado por `fnw` desde `order_widget_definition.dart`:
/// fija el id, el rango y el valor inicial del progreso del pedido.
const orderController = OrderWidgetController();

/// Integración HTTP OPTATIVA: la demo es autónoma y no necesita servidor.
/// Solo si se compila con `--dart-define=ORDER_SERVER_URL=http://<host>:<port>`
/// la app sincroniza además contra ese endpoint explícito (ver README).
const serverUrl = String.fromEnvironment('ORDER_SERVER_URL', defaultValue: '');

/// true solo cuando la integración HTTP se configuró explícitamente.
final serverConfigured = serverUrl.isNotEmpty;

final class BridgeIntStore implements IntStore {
  const BridgeIntStore();

  @override
  Future<void> write(String key, int value) =>
      CounterWidgets.update(key, value, max: 99);

  @override
  Future<int?> read(String key) => CounterWidgets.read(key);
}

/// Caché del último pedido conocido en un archivo privado de la app,
/// resuelto solo con dart:io (sin plugins: en este Mac xcode-select apunta a
/// las Command Line Tools y cualquier plugin con assets nativos rompe la
/// fase de scripts de xcodebuild; ver example/order/README.md).
final class FileOrderCache implements OrderCache {
  /// Home del sandbox en iOS resuelto con NSHomeDirectory() de Foundation
  /// llamado por dart:ffi. Platform.environment['HOME'] NO es una API
  /// garantizada en iOS — ausente en runtimes recientes, con lo que la ruta
  /// quedaba 'null/Documents/...' y la caché rompía el arranque — mientras
  /// que NSHomeDirectory es la API soportada por la plataforma. dart:ffi es
  /// parte del SDK de Dart: no añade plugins, hooks nativos ni pasos de
  /// compilación (el motivo por el que la caché no usa path_provider, ver
  /// README); Foundation y libobjc ya están enlazadas en todo proceso iOS.
  static String? _nsHomeDirectoryFfi() {
    try {
      final process = DynamicLibrary.process();
      final nsHomeDirectory = process
          .lookupFunction<Pointer Function(), Pointer Function()>(
            'NSHomeDirectory',
          );
      final selRegisterName = process
          .lookupFunction<Pointer Function(Pointer), Pointer Function(Pointer)>(
            'sel_registerName',
          );
      // objc_msgSend es variadica; en arm64/x86_64 se invoca correctamente a
      // través del puntero a función con la signatura exacta de esta llamada.
      final objcMsgSend = process
          .lookupFunction<
            Pointer Function(Pointer, Pointer),
            Pointer Function(Pointer, Pointer)
          >('objc_msgSend');
      final malloc = process
          .lookupFunction<Pointer Function(IntPtr), Pointer Function(int)>(
            'malloc',
          );
      final free = process
          .lookupFunction<Void Function(Pointer), void Function(Pointer)>(
            'free',
          );

      // selector "UTF8String" como cstring en memoria nativa
      final name = malloc(11);
      final nameBytes = name.cast<Uint8>().asTypedList(11);
      nameBytes.setAll(0, 'UTF8String'.codeUnits);
      nameBytes[10] = 0;
      final sel = selRegisterName(name);
      free(name);

      final home = nsHomeDirectory();
      if (home.address == 0) {
        return null;
      }
      final cstr = objcMsgSend(home, sel); // const char* UTF8, sin copia
      if (cstr.address == 0) {
        return null;
      }
      final mem = cstr.cast<Uint8>();
      final out = <int>[];
      for (var i = 0; ; i++) {
        final b = mem[i];
        if (b == 0) {
          break;
        }
        out.add(b);
      }
      return utf8.decode(out);
    } catch (_) {
      return null;
    }
  }

  static String _iosSandboxHome() {
    final ffiHome = _nsHomeDirectoryFfi();
    if (ffiHome != null) {
      return ffiHome;
    }
    final envHome = Platform.environment['HOME'];
    if (envHome != null && envHome.isNotEmpty) {
      return envHome;
    }
    throw StateError(
      'no se pudo resolver el directorio Documents del sandbox de iOS',
    );
  }

  static Future<String> _path() async {
    if (Platform.isIOS) {
      return '${_iosSandboxHome()}/Documents/order_cache.json';
    }
    if (Platform.isAndroid) {
      // En Android el nombre de proceso (/proc/self/cmdline) es el package
      // name; el files dir privado cuelga de él.
      final cmdline = await File('/proc/self/cmdline').readAsString();
      final pkg = cmdline.split('\x00').first.trim();
      return '/data/data/$pkg/files/order_cache.json';
    }
    return '${Directory.systemTemp.path}/order_cache.json';
  }

  Future<File> get _file async => File(await _path());

  @override
  Future<String?> read() async {
    try {
      return await (await _file).readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String json) async =>
      (await _file).writeAsString(json, flush: true);
}

/// GET /order del endpoint configurado explícitamente (integración optativa,
/// ver example/order/README.md y example/order/server/).
Future<String> fetchOrder() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.getUrl(Uri.parse('$serverUrl/order'));
    final response = await request.close().timeout(const Duration(seconds: 4));
    if (response.statusCode != 200) {
      throw HttpException('estado ${response.statusCode}');
    }
    return utf8.decode(await response.expand((c) => c).toList());
  } finally {
    client.close();
  }
}

void main() {
  runApp(const OrderApp());
}

/// App de demostración: preparación offline de un pedido de librería.
/// TODOS los datos son ficticios y de ejemplo.
class OrderApp extends StatefulWidget {
  const OrderApp({super.key, this.cache});

  /// Caché inyectable en tests; en la app real es [FileOrderCache].
  final OrderCache? cache;

  @override
  State<OrderApp> createState() => _OrderAppState();
}

class _OrderAppState extends State<OrderApp> with WidgetsBindingObserver {
  late final OrderCache cache = widget.cache ?? FileOrderCache();
  late final OrderPreparation preparation = OrderPreparation(
    widgetController: orderController,
    store: const BridgeIntStore(),
    cache: cache,
    fetcher: serverConfigured ? fetchOrder : null,
  );
  String? error;
  bool refreshing = false;

  /// La UI queda protegida hasta completar restore/semilla: tocar enseguida
  /// no puede operar sobre el pedido v0 ni saltar el guarda de restauración.
  bool ready = false;

  /// Aviso visible y recuperable cuando el almacenamiento local falla: la
  /// demo sigue usable en memoria en vez de quedarse cargando.
  String? storageWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(() async {
      // Modo autónomo (sin endpoint configurado): en la primera ejecución —
      // sin caché previa — siembra el pedido de muestra versionado, progreso
      // 2/6 visible desde el arranque, por la misma ruta de sincronización y
      // controlador. Con caché existente no siembra: se conserva el último
      // pedido conocido y la acción de muestra sigue funcionando porque su
      // versión se deriva de la restaurada. En modo HTTP explícito no hay
      // siembra ni muestra: la semántica es la original del servidor.
      // Un fallo de almacenamiento NO puede bloquear el arranque: la demo
      // sigue usable en memoria y el aviso queda visible en pantalla.
      try {
        final firstRun = await cache.read() == null;
        await preparation.restore();
        if (!serverConfigured && firstRun) {
          await preparation.applySampleSeed();
        }
      } catch (_) {
        storageWarning =
            'sin almacenamiento local: el pedido no se conservará al cerrar';
      }
      if (!mounted) {
        return;
      }
      setState(() => ready = true);
      if (serverConfigured) {
        await refresh();
      }
    }());
    preparation.addListener(_onChange);
  }

  /// Al reanudar la app se recarga el pedido — solo con la integración HTTP
  /// explícitamente configurada; la demo autónoma no necesita red.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && serverConfigured) {
      refresh();
    }
  }

  Future<void> refresh() async {
    setState(() => refreshing = true);
    final result = await preparation.refresh();
    if (!mounted) {
      return;
    }
    setState(() {
      refreshing = false;
      switch (result) {
        case OrderSyncResult.applied:
        case OrderSyncResult.upToDate:
          // sincronización correcta (con o sin cambios): limpia avisos de red
          if (error != null && error!.contains('servidor')) {
            error = null;
          }
        case OrderSyncResult.invalidResponse:
          error = 'respuesta inválida del servidor: se conserva el último estado válido';
        case OrderSyncResult.networkError:
          error = 'sin servidor: se conserva el último estado válido';
      }
    });
  }

  void _onChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    preparation.removeListener(_onChange);
    preparation.dispose();
    super.dispose();
  }

  void _run(Future<void> Function() op) {
    setState(() => error = null);
    op().catchError((Object e) {
      // la operación puede completar con la pantalla ya cerrada
      if (!mounted) {
        return;
      }
      setState(() => error = e is StateError ? e.message : '$e');
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pedido librería (ejemplo)',
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Preparar pedido'),
          actions: [
            if (serverConfigured)
              IconButton(
                key: const Key('refresh'),
                icon: const Icon(Icons.refresh),
                tooltip: 'Recargar pedido del servidor configurado',
                onPressed: ready ? refresh : null,
              ),
          ],
        ),
        body: !ready
            ? const Center(
                child: CircularProgressIndicator(key: Key('loading')),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '${preparation.total}/${preparation.totalUnits} preparado',
                    key: const Key('progress'),
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'pedido v${preparation.order.version}',
                    key: const Key('order-version'),
                  ),
                  const SizedBox(height: 8),
                  if (!serverConfigured)
                    ElevatedButton.icon(
                      key: const Key('sample-update'),
                      icon: const Icon(Icons.system_update_alt),
                      label: const Text(
                        'Aplicar actualización de muestra (4/6)',
                      ),
                      onPressed: () => _run(() async {
                        await preparation.applySampleUpdate();
                      }),
                    ),
                  if (refreshing) const LinearProgressIndicator(),
                  if (preparation.complete)
                    const Card(
                      color: Color(0xFF2E7D32),
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Listo: pedido completo',
                          key: Key('ready'),
                          style: TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        error!,
                        key: const Key('error'),
                        style: const TextStyle(color: Color(0xFFB00020)),
                      ),
                    ),
                  if (storageWarning != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        storageWarning!,
                        key: const Key('storage-warning'),
                        style: const TextStyle(color: Color(0xFF8A6D00)),
                      ),
                    ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < preparation.order.lines.length; i++)
                    _lineTile(i),
                ],
              ),
      ),
    );
  }

  Widget _lineTile(int i) {
    final line = preparation.order.lines[i];
    final done = preparation.preparedAt(i);
    return Card(
      child: ListTile(
        title: Text(line.title),
        subtitle: Text(
          '$done de ${line.quantity}',
          key: Key('line-progress-$i'),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: Key('correct-$i'),
              icon: const Icon(Icons.remove),
              tooltip: 'Corregir una unidad',
              onPressed: () => _run(() => preparation.correct(i)),
            ),
            IconButton(
              key: Key('prepare-$i'),
              icon: const Icon(Icons.add),
              tooltip: 'Preparar una unidad',
              onPressed: () => _run(() => preparation.prepare(i)),
            ),
          ],
        ),
      ),
    );
  }
}
