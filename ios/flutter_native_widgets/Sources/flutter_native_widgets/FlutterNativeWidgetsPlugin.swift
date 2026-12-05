import Flutter
import UIKit
import WidgetKit

/// Recarga de timelines con espera de asentamiento: cada escritura del puente
/// reprograma una única recarga. Sin esto, una operación que persiste varias
/// claves seguidas (p. ej. las líneas de un pedido y luego el agregado del
/// widget) pedía una recarga por clave; WidgetKit presupuesta las recargas y
/// descarta el exceso, así que la única que se ejecutaba podía leer el
/// almacén antes de la última escritura y el widget quedaba congelado en un
/// valor obsoleto sin que nada lo volviera a refrescar.
private final class WidgetReloader {
  private let queue = DispatchQueue(label: "dev.openbot.flutter_native_widgets.reloader")
  private var pending: DispatchWorkItem?

  /// Programa la recarga de `kind` cuando pasen ~0,4 s sin nuevas escrituras.
  func schedule(kind: String) {
    queue.async {
      self.pending?.cancel()
      let item = DispatchWorkItem {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
      }
      self.pending = item
      self.queue.asyncAfter(deadline: .now() + 0.4, execute: item)
    }
  }
}

public class FlutterNativeWidgetsPlugin: NSObject, FlutterPlugin, CounterHostApi {
  private let appGroup: String?
  private let widgetKind: String?
  private let reloader = WidgetReloader()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FlutterNativeWidgetsPlugin()
    CounterHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  public override init() {
    appGroup = Bundle.main.object(forInfoDictionaryKey: "FlutterNativeWidgetsAppGroup") as? String
    widgetKind = Bundle.main.object(forInfoDictionaryKey: "FlutterNativeWidgetsWidgetKind") as? String
    super.init()
  }

  private func sharedDefaults() throws -> UserDefaults {
    guard let appGroup, let defaults = UserDefaults(suiteName: appGroup) else {
      throw PigeonError(
        code: "store_unavailable",
        message: "El App Group no está disponible. Define FlutterNativeWidgetsAppGroup en el Info.plist de la app y activa la capability App Groups con el mismo identificador en la app y en la extensión del widget.",
        details: appGroup ?? "FlutterNativeWidgetsAppGroup ausente en Info.plist"
      )
    }
    return defaults
  }

  public func update(id: String, value: Int64) async throws {
    let defaults = try sharedDefaults()
    defaults.set(value, forKey: id)
    guard defaults.synchronize() else {
      throw PigeonError(
        code: "write_failed",
        message: "No se pudo persistir el valor \(value) para \(id) en el App Group.",
        details: id
      )
    }
    if let widgetKind {
      reloader.schedule(kind: widgetKind)
    }
  }

  public func read(id: String) throws -> Int64? {
    let defaults = try sharedDefaults()
    guard let stored = defaults.object(forKey: id) as? NSNumber else {
      return nil
    }
    return stored.int64Value
  }
}
