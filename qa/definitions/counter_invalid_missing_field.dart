import '../definition_api/native_widget_definition.dart';

/// Definición válida de base, idéntica a `counter_valid.dart`.
const baseDefinition = CounterDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
);

/// Caso inválido acordado con QA (hito 1 de `PLAN-0.1.0.md`): la definición
/// referencia el campo `valorActual`, que no existe en [CounterDefinition].
///
/// Resultado esperado: diagnóstico que identifica el campo `valorActual` y la
/// causa (el tipo no define ese getter ni ese parámetro).
final int invalidFieldReference = baseDefinition.valorActual;