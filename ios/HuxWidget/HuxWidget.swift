// HUX home-screen widget (WidgetKit extension "HuxWidget").
// Shows Charge, today's headline and session. The app writes one JSON
// snapshot into the App Group (lib/core/home/home_widget_bridge.dart →
// AppDelegate "hux/widget"); this only reads and draws it. Tap opens HUX.
//
// Setup (once, in Xcode): see ios/HuxWidget/README.md.

import SwiftUI
import WidgetKit

private let appGroup = "group.in.co.hux.huxApp"
private let snapshotKey = "hux_widget_snapshot"

struct HuxSnapshot: Decodable {
  let charge: String
  let headline: String
  let session: String
  let demo: Bool

  static let placeholder = HuxSnapshot(charge: "64", headline: "Steady day", session: "Full body B", demo: false)
  static let empty = HuxSnapshot(charge: "—", headline: "Open HUX", session: "Your Charge appears after a night's data", demo: false)

  static func load() -> HuxSnapshot {
    guard
      let raw = UserDefaults(suiteName: appGroup)?.string(forKey: snapshotKey),
      let data = raw.data(using: .utf8),
      let snap = try? JSONDecoder().decode(HuxSnapshot.self, from: data)
    else { return .empty }
    return snap
  }
}

struct HuxEntry: TimelineEntry {
  let date: Date
  let snap: HuxSnapshot
}

struct HuxProvider: TimelineProvider {
  func placeholder(in context: Context) -> HuxEntry { HuxEntry(date: Date(), snap: .placeholder) }

  func getSnapshot(in context: Context, completion: @escaping (HuxEntry) -> Void) {
    completion(HuxEntry(date: Date(), snap: context.isPreview ? .placeholder : HuxSnapshot.load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<HuxEntry>) -> Void) {
    // The app reloads the widget when Charge or the plan changes; this
    // hourly refresh only catches a stale day.
    let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
    completion(Timeline(entries: [HuxEntry(date: Date(), snap: HuxSnapshot.load())], policy: .after(next)))
  }
}

struct HuxWidgetView: View {
  let entry: HuxEntry
  @Environment(\.widgetFamily) private var family

  private let accent = Color(red: 0.79, green: 0.23, blue: 0.53)

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(entry.snap.demo ? "CHARGE · DEMO" : "CHARGE")
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(.secondary)
      Text(entry.snap.charge)
        .font(.system(size: family == .systemSmall ? 38 : 44, weight: .heavy, design: .rounded))
        .foregroundStyle(accent)
        .minimumScaleFactor(0.6)
      Spacer(minLength: 2)
      Text(entry.snap.headline)
        .font(.system(size: 14, weight: .bold))
        .lineLimit(1)
      Text(entry.snap.session)
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .lineLimit(2)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .widgetBackground()
  }
}

private extension View {
  /// iOS 17+ needs containerBackground; older iOS uses a plain background.
  @ViewBuilder
  func widgetBackground() -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(.fill.tertiary, for: .widget)
    } else {
      padding().background(Color(.systemBackground))
    }
  }
}

@main
struct HuxWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "HuxWidget", provider: HuxProvider()) { entry in
      HuxWidgetView(entry: entry)
    }
    .configurationDisplayName("HUX Today")
    .description("Charge and today's session.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
