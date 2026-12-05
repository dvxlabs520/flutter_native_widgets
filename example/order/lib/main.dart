import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_home_widget_native/flutter_home_widget_native.dart';
import 'package:material_ui/material_ui.dart';

import 'generated/order_controller.dart';
import 'order_preparation.dart';

/// Typed controller generated from `order_widget_definition.dart`. It binds the ID,
/// range, and initial order progress.
const orderController = OrderWidgetController();

/// Optional HTTP endpoint. Set `ORDER_SERVER_URL` with `--dart-define` at build time
/// to enable synchronization. The demo works offline by default.
const serverUrl = String.fromEnvironment('ORDER_SERVER_URL', defaultValue: '');

/// Whether the build explicitly configures an HTTP endpoint.
final serverConfigured = serverUrl.isNotEmpty;

final class BridgeIntStore implements IntStore {
  const BridgeIntStore();

  @override
  Future<void> write(String key, int value) =>
      CounterWidgets.update(key, value, max: 99);

  @override
  Future<int?> read(String key) => CounterWidgets.read(key);
}

/// Caches the last known order in a private app file without a storage plugin or
/// additional native build hooks.
final class FileOrderCache implements OrderCache {
  /// Resolves the iOS sandbox directory through Foundation's NSHomeDirectory via
  /// dart:ffi. Recent runtimes may omit the HOME environment variable. Using the
  /// platform API keeps the cache in Documents and avoids an extra plugin.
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
      // Call objc_msgSend through a pointer with the exact signature required on
      // arm64 and x86_64.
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

      // Allocate the UTF8String selector as a native C string.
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
      final cstr = objcMsgSend(home, sel); // const char* UTF8, without copying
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
      // On Android, /proc/self/cmdline contains the package name used to locate the
      // private files directory.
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

/// Fetches GET /order from the optional endpoint. See example/order/README.md and
/// example/order/server/.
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

/// Offline book order demo using fictional order data.
class OrderApp extends StatefulWidget {
  const OrderApp({super.key, this.cache});

  /// Injectable cache for tests. The app uses [FileOrderCache].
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

  /// Wait for restoration and initial seeding before accepting input.
  bool ready = false;

  /// Show a recoverable warning when local storage fails so the demo remains usable
  /// in memory.
  String? storageWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(() async {
      // On the first offline launch, seed the order at 2/6 through the usual
      // synchronization and controller path. Preserve any restored order and keep
      // the sample update available.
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

  /// Refresh on resume only when the build configures an HTTP endpoint.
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
          // Clear the network warning after a successful sync, including an
          // unchanged response.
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
      // The screen may close before the operation finishes.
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
                  if (preparation.statusNote != null)
                    Text(
                      'estado: ${preparation.statusNote}',
                      key: const Key('status-note'),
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
                  ElevatedButton.icon(
                    key: const Key('status-only'),
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: const Text('Listo para recoger (solo estado)'),
                    onPressed: () => _run(() async {
                      await preparation.markStatus('listo para recoger');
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
