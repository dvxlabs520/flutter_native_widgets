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
    // Keep the snapshot coherent when a 0.1.0-style update lands after a
    // combined state exists; otherwise the widget would keep showing the
    // snapshot's older value.
    let snapshotKey = "\(id)__snapshot"
    if var snapshot = defaults.object(forKey: snapshotKey) as? [String: Any] {
      snapshot["value"] = value
      defaults.set(snapshot, forKey: snapshotKey)
    }
    guard defaults.synchronize() else {
      throw PigeonError(
        code: "write_failed",
        message: "No se pudo persistir el valor \(value) para \(id) en el App Group.",
        details: id
      )
    }
    // Request the WidgetKit reload immediately after each write. The system can
    // process it after the app is backgrounded or terminated. The widget only reads
    // the total, which is stored before the internal line keys.
    if let widgetKind {
      WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
  }

  /// Persists only the non-null components so value and status can update
  /// independently. Both writes land in one synchronized batch before the reload,
  /// so the widget never renders a value/status mix from different versions.
  public func updateState(id: String, value: Int64?, status: String?) async throws {
    if value == nil && status == nil {
      throw PigeonError(
        code: "empty_update",
        message: "updateState requiere al menos value o status no nulo.",
        details: id
      )
    }
    let defaults = try sharedDefaults()
    // Read-modify-write inside one synchronized batch. The widget reads the
    // snapshot key first, so it never mixes a value and a status written by
    // different updates even if a write lands between its two reads. The legacy
    // keys stay for 0.1.0 readers and the read/readStatus channel methods.
    let snapshotKey = "\(id)__snapshot"
    var snapshot = defaults.object(forKey: snapshotKey) as? [String: Any] ?? [:]
    // Seed missing components from the legacy keys so the first 0.2.0 update
    // after 0.1.0 data captures the existing value/status in the snapshot.
    if snapshot["value"] == nil, let legacy = defaults.object(forKey: id) as? NSNumber {
      snapshot["value"] = legacy.int64Value
    }
    if snapshot["status"] == nil, let legacyStatus = defaults.object(forKey: "\(id)__status") as? String {
      snapshot["status"] = legacyStatus
    }
    if let value {
      defaults.set(value, forKey: id)
      snapshot["value"] = value
    }
    if let status {
      defaults.set(status, forKey: "\(id)__status")
      snapshot["status"] = status
    }
    if !snapshot.isEmpty {
      defaults.set(snapshot, forKey: snapshotKey)
    }
    guard defaults.synchronize() else {
      throw PigeonError(
        code: "write_failed",
        message: "No se pudo persistir el estado para \(id) en el App Group.",
        details: id
      )
    }
    if let widgetKind {
      WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
  }

  public func readStatus(id: String) throws -> String? {
    let defaults = try sharedDefaults()
    return defaults.object(forKey: "\(id)__status") as? String
  }

  public func read(id: String) throws -> Int64? {
    let defaults = try sharedDefaults()
    guard let stored = defaults.object(forKey: id) as? NSNumber else {
      return nil
    }
    return stored.int64Value
  }
}
