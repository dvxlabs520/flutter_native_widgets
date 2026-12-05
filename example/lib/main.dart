import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'generated/counter_controller.dart';

/// Controlador tipado generado por `fnw` desde `counter_widget_definition.dart`
/// (ver CONTRACT-0.1.0.md): fija id, rango y valor inicial del contador.
const counterController = CounterWidgetController();

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  int _counter = 0;
  String? _lastError;

  @override
  void initState() {
    super.initState();
    _restoreCounter();
  }

  /// Lee el valor persistido en el almacén nativo compartido, para que la app
  /// muestre lo último que el widget conoce aunque se haya cerrado.
  Future<void> _restoreCounter() async {
    final stored = await counterController.read();
    if (!mounted) return;
    setState(() {
      _counter = stored ?? 0;
    });
  }

  Future<void> _increment() async {
    late final int next;
    try {
      next = await counterController.increment();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _lastError = '$e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _counter = next;
      _lastError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Contador de widget')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Valor del contador del widget:'),
              Text(
                '$_counter',
                style: Theme.of(context).textTheme.displayLarge,
              ),
              if (_lastError != null) Text(_lastError!),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: _increment,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
