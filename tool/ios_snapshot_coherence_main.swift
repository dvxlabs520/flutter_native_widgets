import Foundation

// Deterministic interleaving driver for the snapshot coherence regression.
// The writer and reader code above this file is extracted literally from the
// plugin and the generated widget by tool/test_ios_snapshot_coherence.sh.

// UserDefaults test double that records every mutation in order, backed by a
// plain dictionary so no real persistence interferes.
final class RecordingDefaults: UserDefaults {
  var store: [String: Any] = [:]
  var log: [(String, Any)] = []
  override func set(_ value: Any?, forKey key: String) {
    if let value {
      store[key] = value
      log.append((key, value))
    }
  }
  override func object(forKey key: String) -> Any? { store[key] }
  @discardableResult
  override func synchronize() -> Bool { true }
}

let widgetId = "flutter_native_widgets.order"
let snapshotKey = "fnw:snapshot:\(widgetId)"
var failures = 0

func readPair(domain: [String: Any]) -> (Int, String) {
  let snap = domain[snapshotKey] as? [String: Any]
  let reader = ReaderExtracted()
  return (reader.readValue(domain: domain, snap: snap), reader.readStatus(domain: domain, snap: snap))
}

func materialize(seed: [String: Any], mutations: [(String, Any)], prefix: Int) -> [String: Any] {
  var domain = seed
  for (key, value) in mutations.prefix(prefix) { domain[key] = value }
  return domain
}

func check(_ label: String, seed: [String: Any], mutations: [(String, Any)], allowed: Set<String>) {
  for cut in 0...mutations.count {
    let domain = materialize(seed: seed, mutations: mutations, prefix: cut)
    let pair = readPair(domain: domain)
    let rendered = "\(pair.0)|\(pair.1)"
    let ok = allowed.contains(rendered)
    if !ok { failures += 1 }
    print("\(label) corte \(cut)/\(mutations.count): \(rendered) — \(ok ? "OK" : "FALLO: par que nunca existió")")
  }
}

// Scenario 1 (SOL repro): legacy value 2, first updateState(4, "casi listo").
// The real writer decides the mutation order and content.
let seed1: [String: Any] = [widgetId: 2]
let write1 = RecordingDefaults()
write1.store = seed1
WriterExtracted.applyStateWrite(defaults: write1, id: widgetId, value: 4, status: "casi listo")
check("primera combinada", seed: seed1, mutations: write1.log,
      allowed: ["2|en preparación", "4|casi listo"])

// Scenario 2: legacy update(5) after the combined state exists.
let seed2 = write1.store
let write2 = RecordingDefaults()
write2.store = seed2
WriterExtracted.applyLegacyWrite(defaults: write2, id: widgetId, value: 5)
check("legado tras combinar", seed: seed2, mutations: write2.log,
      allowed: ["4|casi listo", "5|casi listo"])

// Scenario 3: status-only then value-only partial updates interleave.
let write3 = RecordingDefaults()
write3.store = seed2
WriterExtracted.applyStateWrite(defaults: write3, id: widgetId, value: nil, status: "listo para recoger")
check("solo texto", seed: seed2, mutations: write3.log,
      allowed: ["4|casi listo", "4|listo para recoger"])

print(failures == 0 ? "COHERENCIA VERIFICADA en todos los cortes" : "FALLOS: \(failures)")
exit(failures == 0 ? 0 : 1)
