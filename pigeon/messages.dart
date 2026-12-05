import 'package:pigeon/pigeon.dart';

// Typed 0.1.0 contract (see CONTRACT-0.1.0.md). Regenerate bindings after editing:
// dart run pigeon --input pigeon/messages.dart

@ConfigurePigeon(
  PigeonOptions(
    // Keep the channel names used by existing native clients.
    dartPackageName: 'flutter_native_widgets',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/dev/openbot/flutter_native_widgets/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.openbot.flutter_native_widgets'),
    swiftOut: [
      'ios/flutter_home_widget_native/Sources/flutter_home_widget_native/Messages.g.swift',
    ],
  ),
)
@HostApi()
abstract class CounterHostApi {
  /// Persists [value] for widget [id] in shared native storage and requests a
  /// refresh.
  ///
  /// Reports an error if shared storage is unavailable or the write fails.
  @async
  void update(String id, int value);

  /// Returns the stored value for [id], or null if no value has been written.
  int? read(String id);
}
