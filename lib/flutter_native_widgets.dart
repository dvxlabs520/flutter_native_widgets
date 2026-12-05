import 'flutter_native_widgets_platform_interface.dart';

export 'flutter_native_widgets_definition.dart';

/// API tipada del contrato 0.1.0 para contadores de pantalla de inicio.
///
/// Ver CONTRACT-0.1.0.md: el valor se persiste en el almacenamiento nativo
/// compartido antes de solicitar el refresco del widget.
abstract final class CounterWidgets {
  /// Persiste [value] para el widget [id] y solicita el refresco.
  ///
  /// Lanza [RangeError] si [value] queda fuera de [min]..[max] (por defecto
  /// el rango acordado del contador del ejemplo: 0..99). Un valor de tipo
  /// incorrecto llega al puente nativo ya tipado y lo rechaza el codec.
  static Future<void> update(String id, int value, {int min = 0, int max = 99}) async {
    RangeError.checkValueInInterval(value, min, max, 'value');
    return FlutterNativeWidgetsPlatform.instance.updateCounter(id, value);
  }

  /// Devuelve el valor persistido para [id], o null si el almacén nativo
  /// todavía no lo contiene.
  static Future<int?> read(String id) {
    return FlutterNativeWidgetsPlatform.instance.readCounter(id);
  }
}
