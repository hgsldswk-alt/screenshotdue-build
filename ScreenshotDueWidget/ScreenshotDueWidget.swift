import SwiftUI
import UIKit
import WidgetKit

private extension WidgetFamily {
    var dueVariant: DueWidgetVariant {
        switch self {
        case .systemMedium: .medium
        case .systemLarge: .large
        case .accessoryInline, .accessoryCircular, .accessoryRectangular: .lock
        default: .small
        }
    }
}

private struct WidgetEntry: TimelineEntry {
    let date: Date
    let data: TodayWidgetData
}

private struct DueTimeline: TimelineProvider {
    func placeholder(in context: Context) -> WidgetEntry {
        WidgetEntry(date: .now, data: TodayWidgetData(enabled: true, count: 0, nextTime: nil, rows: []))
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        let variant = context.family.dueVariant
        DispatchQueue.global(qos: .utility).async {
            let store = try? TaskStore.shared()
            let state = (try? store?.snapshot()) ?? TaskState()
            let data = TodayWidgetData.prepare(state: state, at: .now, variant: variant) { id in
                store.flatMap { PhotoData.image(at: $0.imageURL(id, thumbnail: true), edge: 75) }
            }
            completion(WidgetEntry(date: .now, data: data))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
        let variant = context.family.dueVariant
        DispatchQueue.global(qos: .utility).async {
            let now = Date.now
            let store = try? TaskStore.shared()
            let state = (try? store?.snapshot()) ?? TaskState()
            let calendar = CivilDay.calendar()
            let tomorrow = CivilDay(now, calendar: calendar).adding(1, in: calendar).date(in: calendar)
            let afterTomorrow = CivilDay(tomorrow, calendar: calendar).adding(1, in: calendar).date(in: calendar)
            var dates = Set([now, tomorrow])
            let todayTimes = Set(state.sections(at: now, calendar: calendar).today
                .map { $0.due.date(in: calendar) }.filter { $0 > now && $0 < tomorrow }).sorted()
            dates.formUnion(todayTimes.prefix(8))
            if let entitlement = state.entitlement, entitlement.trialDays > 0,
               !Launch.freePeriod, !entitlement.purchasedPro,
               entitlement.trialEnd > now, entitlement.trialEnd < afterTomorrow {
                dates.insert(entitlement.trialEnd)
            }
            var thumbnails: [UUID: UIImage] = [:]
            let entries = dates.sorted().map { date in
                let data = TodayWidgetData.prepare(state: state, at: date, variant: variant) { id in
                    guard let store else { return nil }
                    if let image = thumbnails[id] { return image }
                    let image = PhotoData.image(at: store.imageURL(id, thumbnail: true), edge: 75)
                    thumbnails[id] = image
                    return image
                }
                return WidgetEntry(date: date, data: data)
            }
            completion(Timeline(entries: entries, policy: .after(todayTimes.dropFirst(8).first ?? tomorrow)))
        }
    }

}

private struct DueWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                (Text(L.t(entry.data.enabled ? "home.today" : "widget.locked"))
                    + Text(entry.data.enabled ? " \(entry.data.count.formatted())" : "")).privacySensitive()
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    if entry.data.enabled {
                        Text(entry.data.count.formatted()).font(.title2.bold()).minimumScaleFactor(0.5)
                            .privacySensitive().accessibilityLabel(L.f("widget.count", entry.data.count))
                    } else {
                        Image(systemName: "lock.fill").accessibilityLabel(L.t("widget.locked"))
                    }
                }
            default:
                TodayWidgetPanel(data: entry.data, lock: family.dueVariant == .lock, limit: family.dueVariant.limit)
            }
        }
        .widgetURL(URL(string: entry.data.enabled ? "screenshotdue://today" : "screenshotdue://widgets"))
        .containerBackground(Theme.background, for: .widget)
    }
}

@main
struct ScreenshotDueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ScreenshotDueToday", provider: DueTimeline()) { entry in
            DueWidgetView(entry: entry)
        }
        .configurationDisplayName(L.t("widget.guide"))
        .description(L.t("widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
