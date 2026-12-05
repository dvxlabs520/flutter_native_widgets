/// Contrato de referencia para el hito 1 de `PLAN-0.1.0.md`.
///
/// QA lo usa como ejemplo válido e inválido compartido entre los equipos.
/// El generador (hito 2) y la API de actualización definitiva son la fuente
/// oficial; este archivo fija la forma mínima acordada: identificador, valor
/// inicial, tipo, rango y llamada de actualización.
library;

/// Tipo de dato admitido por el contador en 0.1.0.
enum CounterValueType { integer }

/// Definición tipada de un contador de pantalla de inicio.
class CounterDefinition {
  const CounterDefinition({
    required this.id,
    required this.initialValue,
    required this.type,
    this.min = 0,
    this.max = 99,
  });

  /// Identificador único del widget. En iOS es la clave del App Group;
  /// en Android, la clave del almacenamiento persistido por la app.
  final String id;

  /// Valor que se muestra cuando el almacén nativo está vacío.
  final int initialValue;

  /// Tipo de dato del contador. En 0.1.0 solo se admite entero.
  final CounterValueType type;

  /// Límite inferior del rango del contador.
  final int min;

  /// Límite superior del rango del contador.
  final int max;
}

/// Llamada de actualización que expone la app Flutter al puente nativo.
abstract class CounterUpdateApi {
  /// Escribe [value] en el almacén nativo y solicita el refresco del widget
  /// con identificador [id]. Rechaza valores fuera del tipo y rango acordado.
  Future<void> update(String id, int value);
}