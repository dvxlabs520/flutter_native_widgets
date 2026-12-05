import Flutter
import UIKit
import WidgetKit

public class FlutterNativeWidgetsPlugin: NSObject, FlutterPlugin, CounterHostApi {
  private let appGroup: String?
  private let widgetKind: String?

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
    // Recarga inmediata en cada escritura: la llamada es un IPC barato al
    // demonio de WidgetKit que sobrevive a que la app pase a fondo o muera
    // (un temporizador en proceso no lo haría). La corrección de las ráfagas
    // no depende de coalescing: el agregado del widget se persiste antes que
    // las claves internas y el widget solo lee el agregado, así cualquier
    // render, incluso el más temprano, ya muestra el valor correcto.
    if let widgetKind {
      WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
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
