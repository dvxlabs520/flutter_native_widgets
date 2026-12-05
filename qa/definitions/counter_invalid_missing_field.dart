import 'package:flutter_native_widgets/flutter_native_widgets_definition.dart';

/// Definición válida de base, idéntica a `counter_valid.dart`.
const baseDefinition = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);

/// Caso inválido acordado con QA (hito 1 de `PLAN-0.1.0.md`): la definición
/// referencia el campo `valorActual`, que no existe en
/// [CounterWidgetDefinition].
///
/// Resultado esperado: diagnóstico que identifica el campo `valorActual` y la
/// causa — `dart analyze` lo rechaza con `undefined_getter` y
/// `fnw analyze` con FNW001, ambos nombrando el campo.
final int invalidFieldReference = baseDefinition.valorActual;
