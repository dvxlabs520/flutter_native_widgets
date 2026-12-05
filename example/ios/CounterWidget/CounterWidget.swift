import WidgetKit
import SwiftUI

// GENERATED — flutter_native_widgets 0.1.0, counter
// 'flutter_native_widgets.counter' (int, 0..99, initially 0).

private let appGroup = "group.dev.openbot.flutterNativeWidgetsExample"
private let counterId = "flutter_native_widgets.counter"
private let initialValue = 0

struct CounterEntry: TimelineEntry {
  let date: Date
  let value: Int
}

struct CounterProvider: TimelineProvider {
  func placeholder(in context: Context) -> CounterEntry {
    CounterEntry(date: .now, value: initialValue)
  }

  func getSnapshot(in context: Context, completion: @escaping (CounterEntry) -> Void) {
    completion(CounterEntry(date: .now, value: readValue()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<CounterEntry>) -> Void) {
    completion(Timeline(entries: [CounterEntry(date: .now, value: readValue())], policy: .never))
  }

  private func readValue() -> Int {
    UserDefaults(suiteName: appGroup)?.object(forKey: counterId) as? Int ?? initialValue
  }
}

struct CounterWidgetEntryView: View {
  var entry: CounterEntry

  var body: some View {
    VStack {
      Text("\(entry.value)")
        .font(.system(size: 48, weight: .bold))
      Text("Contador")
        .font(.caption)
    }
  }
}

@main
struct CounterWidget: Widget {
  let kind = "CounterWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: CounterProvider()) { entry in
      CounterWidgetEntryView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Contador")
    .description("Contador generado por flutter_native_widgets.")
    .supportedFamilies([.systemSmall])
  }
}
