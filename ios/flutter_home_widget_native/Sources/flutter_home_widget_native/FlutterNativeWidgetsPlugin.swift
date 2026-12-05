import Flutter
import UIKit
import WidgetKit

public class FlutterNativeWidgetsPlugin: NSObject, FlutterPlugin, CounterHostApi {
  private let appGroup: String?
  private let widgetKind: String?

  /// Serializes every read-modify-write across all plugin instances in this
  /// process sharing the app group. Without it, two concurrent partial updates
  /// (for example value-only and status-only) lose one another's component.
  private static let writeQueue = DispatchQueue(label: "dev.openbot.flutter_home_widget_native.writes")

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FlutterNativeWidgetsPlugin()
    CounterHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  public override init() {
    appGroup = Bundle.main.object(forInfoDictionaryKey: "FlutterNativeWidgetsAppGroup") as? String
    widgetKind = Bundle.main.object(forInfoDictionaryKey: "FlutterNativeWidgetsWidgetKind") as? String
    super.init()
  }

  // Auxiliary keys use a colon, which widget IDs cannot contain, so they can
  // never collide with the storage key of a real widget.
  private func statusKey(_ id: String) -> String { "fnw:status:\(id)" }
  private func snapshotKey(_ id: String) -> String { "fnw:snapshot:\(id)" }

  // FNW-COHERENCE-WRITER-BEGIN
  /// Ordered domain mutations for a combined update. The complete snapshot is
  /// published BEFORE the legacy mirror keys: even if the system persists the
  /// domain between two setters, every visible generation is coherent for a
  /// reader that prefers the snapshot — either it exists (and dominates) or the
  /// legacy keys still show the pre-migration world.
  static func applyStateWrite(defaults: UserDefaults, id: String, value: Int64?, status: String?) {
    let snapshotKey = "fnw:snapshot:\(id)"
    var snapshot = defaults.object(forKey: snapshotKey) as? [String: Any] ?? [:]
    if snapshot["value"] == nil, let legacy = defaults.object(forKey: id) as? NSNumber {
      snapshot["value"] = legacy.int64Value
    }
    if snapshot["status"] == nil, let legacyStatus = defaults.object(forKey: "fnw:status:\(id)") as? String {
      snapshot["status"] = legacyStatus
    }
    if let value { snapshot["value"] = value }
    if let status { snapshot["status"] = status }
    if !snapshot.isEmpty {
      defaults.set(snapshot, forKey: snapshotKey)
    }
    if let status {
      defaults.set(status, forKey: "fnw:status:\(id)")
    }
    if let value {
      defaults.set(value, forKey: id)
    }
  }

  /// Ordered mutations for a legacy 0.1.0-style update: refresh the snapshot's
  /// value component first so it never lags behind the legacy mirror.
  static func applyLegacyWrite(defaults: UserDefaults, id: String, value: Int64) {
    let snapshotKey = "fnw:snapshot:\(id)"
    if var snapshot = defaults.object(forKey: snapshotKey) as? [String: Any] {
      snapshot["value"] = value
      defaults.set(snapshot, forKey: snapshotKey)
    }
    defaults.set(value, forKey: id)
  }
  // FNW-COHERENCE-WRITER-END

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

  private func reload() {
    if let widgetKind {
      WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
  }

  public func update(id: String, value: Int64) async throws {
    let defaults = try sharedDefaults()
    try Self.writeQueue.sync {
      Self.applyLegacyWrite(defaults: defaults, id: id, value: value)
      guard defaults.synchronize() else {
        throw PigeonError(
          code: "write_failed",
          message: "No se pudo persistir el valor \(value) para \(id) en el App Group.",
          details: id
        )
      }
    }
    reload()
  }

  /// Persists only the non-null components so value and status can update
  /// independently. The serialized read-modify-write seeds missing components
  /// from the legacy keys and lands everything in one synchronized batch, so
  /// the widget always reads one consistent version of the pair.
  public func updateState(id: String, value: Int64?, status: String?) async throws {
    if value == nil && status == nil {
      throw PigeonError(
        code: "empty_update",
        message: "updateState requiere al menos value o status no nulo.",
        details: id
      )
    }
    let defaults = try sharedDefaults()
    try Self.writeQueue.sync {
      Self.applyStateWrite(defaults: defaults, id: id, value: value, status: status)
      guard defaults.synchronize() else {
        throw PigeonError(
          code: "write_failed",
          message: "No se pudo persistir el estado para \(id) en el App Group.",
          details: id
        )
      }
    }
    reload()
  }

  public func read(id: String) throws -> Int64? {
    let defaults = try sharedDefaults()
    return Self.writeQueue.sync {
      (defaults.object(forKey: id) as? NSNumber)?.int64Value
    }
  }

  public func readStatus(id: String) throws -> String? {
    let defaults = try sharedDefaults()
    return Self.writeQueue.sync {
      defaults.object(forKey: statusKey(id)) as? String
    }
  }
}
