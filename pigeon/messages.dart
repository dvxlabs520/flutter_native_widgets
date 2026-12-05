import 'package:pigeon/pigeon.dart';

// Contrato tipado 0.1.0 (ver CONTRACT-0.1.0.md). Tras editarlo, ejecutar
//   dart run pigeon --input pigeon/messages.dart
// para regenerar los archivos de salida.

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'flutter_native_widgets',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/dev/openbot/flutter_native_widgets/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.openbot.flutter_native_widgets'),
    swiftOut: [
      'ios/flutter_native_widgets/Sources/flutter_native_widgets/Messages.g.swift',
    ],
  ),
)
@HostApi()
abstract class CounterHostApi {
  /// Persiste [value] para el widget [id] en el almacenamiento nativo
  /// compartido y después solicita el refresco del widget.
  ///
  /// Rechaza con error si el valor no puede persistirse o el almacenamiento
  /// compartido no está disponible.
  @async
  void update(String id, int value);

  /// Devuelve el valor persistido para [id], o null cuando el almacén
  /// nativo todavía no lo contiene.
  int? read(String id);
}
