import WidgetKit
import SwiftUI
import UIKit

// MARK: 那年今日（主屏中、大尺寸）
//
// 一枚带附票的邮票：照片在票上，几年前、标题和正文写在附票上，邮戳骑着中间那排齿孔；点开是这一篇。
// 往年的今天没有日记时票面是图标那幅清晨的画，点开是回顾。画法在 WidgetStamps，这里只取数据、挑渲染模式。

nonisolated struct MemoryEntry: TimelineEntry {
    var date: Date
    var memory: WidgetMemory?
    var language: String?
    /// 这一天写过没有：空的那枚票上太阳升到哪儿。
    var wroteToday = false
}

/// WidgetKit 在后台队列上调这些方法，provider 必须是 nonisolated（工程默认主线程隔离）。
nonisolated struct OnThisDayProvider: TimelineProvider {
    func placeholder(in context: Context) -> MemoryEntry {
        MemoryEntry(date: .now, memory: WidgetMemory(id: "", day: DayStamp(year: 2024, month: 1, day: 1)!, title: "——", preview: ""))
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (MemoryEntry) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let first = snapshot?.timeline(from: .now).first
        completion(MemoryEntry(date: .now, memory: first?.memory, language: snapshot?.language,
                               wroteToday: snapshot?.wrote(on: .today) ?? false))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<MemoryEntry>) -> Void) {
        guard let snapshot = WidgetSnapshot.load() else {
            completion(Timeline(entries: [MemoryEntry(date: .now)], policy: .never))
            return
        }
        let entries = snapshot.timeline(from: .now).map {
            MemoryEntry(date: $0.date, memory: $0.memory, language: snapshot.language, wroteToday: snapshot.wrote(on: DayStamp($0.date)))
        }
        // 排完一周之后 App 还没开过：回到空的样子。
        let end = Calendar.diary.date(byAdding: .day, value: WidgetSnapshot.days, to: snapshot.today.date) ?? .now
        let tail = MemoryEntry(date: Calendar.diary.startOfDay(for: end), memory: nil, language: snapshot.language)
        completion(Timeline(entries: entries.isEmpty ? [MemoryEntry(date: .now, language: snapshot.language)] : entries + [tail],
                            policy: .never))
    }
}

struct OnThisDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OnThisDay", provider: OnThisDayProvider()) { entry in
            OnThisDayView(entry: entry)
        }
        .configurationDisplayName("那年今日")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct OnThisDayView: View {
    let entry: MemoryEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let _ = WidgetLanguage.apply(entry.language)
        let day = DayStamp(entry.date)
        MemoryStamp(face: face(on: day), day: day, photo: photo, large: family == .systemLarge, mono: renderingMode != .fullColor)
            .containerBackground(Color.perforation, for: .widget)
            .widgetURL((entry.memory.map { DeepLink.entry($0.id) } ?? .onThisDay).url)
            .environment(\.locale, Locale.app)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken(on: day)))
    }

    private func years(_ memory: WidgetMemory, on day: DayStamp) -> Int { max(1, day.year - memory.day.year) }

    private func face(on day: DayStamp) -> MemoryStamp.Face {
        entry.memory.map { .memory($0, years: years($0, on: day)) } ?? .empty(wroteToday: entry.wroteToday)
    }

    private var photo: UIImage? {
        entry.memory.flatMap { WidgetSnapshot.thumbnailURL(for: $0.id) }.flatMap { UIImage(contentsOfFile: $0.path) }
    }

    private func spoken(on day: DayStamp) -> String {
        guard let memory = entry.memory else { return String(localized: "往年的今天还没有日记", bundle: .app, locale: .app) }
        return [String(localized: "\(years(memory, on: day)) 年前的今天", bundle: .app, locale: .app), DiaryDates.full(memory.day), memory.place ?? "",
                memory.title.isEmpty ? memory.preview : memory.title].filter { !$0.isEmpty }.joined(separator: "，")
    }
}
