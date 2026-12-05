import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

/// Valid example using the package’s [CounterWidgetDefinition]. Expect clean Dart
/// analysis and successful generation of the JSON representation, typed controller,
/// and native WidgetKit and Glance sources.
const counterDefinition = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);
