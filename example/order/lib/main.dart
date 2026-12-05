import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_native_widgets/flutter_native_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'generated/order_controller.dart';
import 'order_preparation.dart';

/// Controlador tipado generado por `fnw` desde `order_widget_definition.dart`:
/// fija el id, el rango y el valor inicial del progreso del pedido.
const orderController = OrderWidgetController();

/// URL del servidor local de ejemplo. En emulador Android, `10.0.2.2` alcanza
/// el localhost del Mac. Sobrescribible con:
/// `--dart-define=ORDER_SERVER_URL=http://<host>:<port>`
final serverUrl =
    const String.fromEnvironment(
      'ORDER_SERVER_URL',
      defaultValue: '',
    ).isNotEmpty
    ? const String.fromEnvironment('ORDER_SERVER_URL')
    : (Platform.isAndroid ? 'http://10.0.2.2:8737' : 'http://localhost:8737');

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
  static Future<String> _path() async {
    if (Platform.isIOS) {
      // En iOS HOME apunta al sandbox de la app; Documents existe siempre.
      return '${Platform.environment['HOME']}/Documents/order_cache.json';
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

/// GET /order del servidor local de ejemplo (ver example/order/server/).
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
  const OrderApp({super.key});

  @override
  State<OrderApp> createState() => _OrderAppState();
}

class _OrderAppState extends State<OrderApp> with WidgetsBindingObserver {
  late final OrderPreparation preparation = OrderPreparation(
    widgetController: orderController,
    store: const BridgeIntStore(),
    cache: FileOrderCache(),
    fetcher: fetchOrder,
  );
  String? error;
  bool refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(preparation.restore().then((_) => refresh()));
    preparation.addListener(_onChange);
  }

  /// Al reanudar la app se recarga el pedido del servidor de ejemplo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    }
  }

  Future<void> refresh() async {
    setState(() => refreshing = true);
    final result = await preparation.refresh();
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

  void _onChange() => setState(() {});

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
            IconButton(
              key: const Key('refresh'),
              icon: const Icon(Icons.refresh),
              tooltip: 'Recargar pedido del servidor de ejemplo',
              onPressed: refresh,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${preparation.total}/${preparation.totalUnits} preparado',
              key: const Key('progress'),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            ),
            Text(
              'pedido v${preparation.order.version}',
              key: const Key('order-version'),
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
                    style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 18),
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
