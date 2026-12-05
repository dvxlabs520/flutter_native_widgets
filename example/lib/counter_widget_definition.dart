/// Canonical 0.1.0 counter declaration (CONTRACT-0.1.0.md).
///
/// Compile it with:
///   dart run flutter_native_widgets:fnw generate example/lib/counter_widget_definition.dart
/// which writes `generated/counter.ir.json` (input of the Swift/Kotlin
/// generators) and `generated/counter_controller.dart` (the typed API used
/// by `main.dart`).
library;

import 'package:flutter_native_widgets/flutter_native_widgets.dart';

const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);
