import SealKit
import SwiftUI

/// 首页：那年今日、本周写作、还没写的照片、最近的日记。
struct WatchHomeView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if store.hasSnapshot {
                    ScrollView { WatchHomeContent() }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { refresh }
                        }
                } else {
                    WaitingTicket()
                }
            }
            .watchPage()
            .navigationTitle("照片日记")
            .navigationDestination(for: String.self) { id in
                WatchEntryView(id: id)
            }
            .navigationDestination(for: WatchPhoto.self) { photo in
                WatchComposeView(assetID: photo.id, mode: .new, day: photo.day)
            }
            .navigationDestination(for: WatchWrite.self) { write in
                FailedWriteView(write: write)
            }
        }
    }

    /// 转着的时候不加 disabled：会变灰，重复点由 store 挡住。
    private var refresh: some View {
        Button { store.requestRefresh() } label: {
            if store.isRefreshing {
                InkSpinner(.small)
            } else {
                Image("glyph.refresh").foregroundStyle(Color.ink)
            }
        }
        // 系统拿 tint 填按钮的底：填主题色的话图标看不清，也抢眼。换成票的纸色。
        .tint(WatchPaper.stamp)
        .accessibilityLabel(Text("刷新"))
        .disabled(!store.isReachable && !store.isRefreshing)
    }
}

/// 首页从上到下的东西。
struct WatchHomeContent: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        let week = store.week()
        LazyVStack(alignment: .leading, spacing: 6) {
            ForEach(store.failed) { write in
                NavigationLink(value: write) { ReturnedSlip(write: write) }
                    .buttonStyle(PaperPress())
            }

            if let memory = store.onThisDay().first { MemoryCard(entry: memory) }

            WeekStrip(week: week.days, written: week.written)

            if !store.unwritten.isEmpty {
                header("还没写的照片")
                UnwrittenStrip(photos: store.unwritten)
            }

            if !store.entries.isEmpty {
                header("最近")
                LazyVStack(spacing: 4) {
                    ForEach(store.entries) { entry in
                        NavigationLink(value: entry.id) { EntryRowWatch(entry: entry) }
                            .buttonStyle(PaperPress())
                    }
                }
            }
        }
        .padding(.horizontal, 3)
        .padding(.bottom, 8)
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.meta)
            .padding(.leading, 4)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 还没收到 iPhone 的快照：一枚小票，票面是图标那幅画的夜里，天上一弯月。
struct WaitingTicket: View {
    var body: some View {
        WatchTicket(title: "等待 iPhone") {
            // 取景偏右、放大一点：小票上看得清月亮和鸟居。
            let moment = SceneMoment(.now)
            ScenePicture(rise: 0, climb: moment.yearProgress, look: .night, night: true, drift: moment.drift, sun: nil, zoom: 1.5, left: 0.30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: 那年今日

/// 一张明信片的正面，压得很扁：第一屏要连本周一起看得到，41 毫米的表上也是。
/// 照片上左下是几年前，右边一枚白的邮戳写着那一天；照片下面一行标题。
struct MemoryCard: View {
    let entry: DiaryEntry

    var body: some View {
        NavigationLink(value: entry.id) {
            VStack(alignment: .leading, spacing: 3) {
                WatchPicture(id: entry.id, radius: 6)
                    .frame(height: 54)
                    .overlay {
                        // 字和邮戳垫一层暗：左下和右边重，照片中间留着。
                        ZStack {
                            LinearGradient(colors: [.black.opacity(0.62), .clear], startPoint: .bottom, endPoint: UnitPoint(x: 0.5, y: 0.25))
                            LinearGradient(colors: [.clear, .black.opacity(0.4)], startPoint: UnitPoint(x: 0.55, y: 0.5), endPoint: .trailing)
                        }
                        .clipShape(.rect(cornerRadius: 6))
                    }
                    .overlay(alignment: .trailing) {
                        Postmark(place: Postmark.legend(for: entry), date: DiaryDates.postmark(entry.displayDate), year: DiaryDates.year(entry.displayDate), scale: 0.88)
                            .foregroundStyle(.white.opacity(0.94))
                            .padding(.trailing, 4)
                    }
                    .overlay(alignment: .topLeading) { KindBadge(kind: entry.mediaKind, size: 11).padding(5) }
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 4) {
                            ToneGlyph(name: "onthisday", size: 14)
                            Text(verbatim: DiaryDates.onThisDay(entry.day))
                                .font(.caption.weight(.bold).monospacedDigit())
                                .fontDesign(.rounded)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.leading, 6)
                        .padding(.bottom, 4)
                        .padding(.trailing, 56)
                    }
                Text(verbatim: entry.title.isEmpty ? entry.preview : entry.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 3)
            }
            .padding(5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .paperCard(radius: 10)
        }
        .buttonStyle(PaperPress())
        .accessibilityLabel(Text("\(DiaryDates.onThisDay(entry.day))：\(entry.title)"))
    }
}

// MARK: 本周

/// 七联的票，一天一联，联与联之间一排小孔。写过的那天盖一枚小日，今天还没写是主题色的圈。
struct WeekStrip: View {
    let week: [WatchWeekDay]
    let written: Int
    var today: DayStamp = .today
    @Environment(\.brand) private var brand
    private let names = DiaryDates.weekdaySymbols

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .fontDesign(.rounded)
                .foregroundStyle(Color.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
            // 票头和七联之间也打一排孔。
            HStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.offset) { i, day in
                    VStack(spacing: 3) {
                        Text(verbatim: i < names.count ? names[i] : "")
                            .font(.caption2.weight(day.day == today ? .bold : .medium))
                            .foregroundStyle(day.day == today ? Color.ink : Color.meta)
                        mark(day).frame(width: 14, height: 14)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background { if day.day == today { brand.opacity(0.16) } }
                }
            }
            .overlay { PerforationLines(columns: 7, rows: 1, radius: 0.9) }
            .overlay(alignment: .top) { holes.offset(y: -1) }
        }
        .paperCard()
        .clipShape(.rect(cornerRadius: WatchPaper.radius))
        // 七个圆点读出来没有意义：读“这周写了 2 篇”，再说写了哪几天。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(writtenDays)
    }

    private var title: String { written == 0 ? String(localized: "这周还没写") : String(localized: "这周写了 \(written) 篇") }

    @ViewBuilder private func mark(_ day: WatchWeekDay) -> some View {
        if day.wrote {
            Circle().fill(Color.sun)
        } else if day.day == today {
            Circle().strokeBorder(brand, lineWidth: 1.75)
        } else {
            Circle().fill(Color.ink.opacity(0.25)).padding(3)
        }
    }

    private var holes: some View {
        Canvas { context, size in
            let count = max(2, Int(size.width / 4)), step = size.width / CGFloat(count)
            var path = Path()
            for i in 0..<count { path.addEllipse(in: CGRect(x: step * (CGFloat(i) + 0.5) - 0.9, y: 0.1, width: 1.8, height: 1.8)) }
            context.fill(path, with: .color(.perforation))
        }
        .frame(height: 2)
    }

    private var writtenDays: String {
        let days = week.filter(\.wrote).map { DiaryDates.weekday($0.day.date) }
        guard !days.isEmpty else { return "" }
        return String(localized: "写过的日子：\(days.formatted(.list(type: .and)))")
    }
}

// MARK: 还没写的照片

/// 刚洗出来、还没写字的相纸，一张一张斜着码开；右下角的话筒点了就口述。
private struct UnwrittenStrip: View {
    let photos: [WatchPhoto]

    var body: some View {
        ScrollView(.horizontal) { UnwrittenPrints(photos: photos) }
            .scrollIndicators(.hidden)
    }
}

struct UnwrittenPrints: View {
    let photos: [WatchPhoto]
    @Environment(\.brandGround) private var ground

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { i, photo in
                NavigationLink(value: photo) {
                    WatchPicture(id: photo.id, radius: 1.5)
                        .frame(width: 66, height: 66)
                        .padding(4)
                        .padding(.bottom, 6)
                        .paperCard(radius: 2)
                        .overlay(alignment: .bottomTrailing) {
                            Image("glyph.mic.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(ground, in: .circle)
                                .overlay { Circle().strokeBorder(WatchPaper.sheet, lineWidth: 1.5) }
                                .offset(x: 3, y: 3)
                                .accessibilityHidden(true)
                        }
                        .rotationEffect(.degrees(i.isMultiple(of: 2) ? -1.4 : 1.2))
                }
                .buttonStyle(PaperPress())
                .accessibilityLabel(photo.day.map { Text("给\(DiaryDates.short($0))的照片口述") } ?? Text("给这张照片口述"))
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }
}

// MARK: 一行

struct EntryRowWatch: View {
    let entry: DiaryEntry
    var today: DayStamp = .today

    var body: some View {
        HStack(spacing: 9) {
            WatchPicture(id: entry.id)
                .frame(width: 44, height: 44)
                .overlay(alignment: .bottomLeading) { KindBadge(kind: entry.mediaKind, size: 9).padding(3) }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: entry.title.isEmpty ? entry.preview : entry.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                // 一行放不下就省掉地点，日期要完整。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        date
                        if let place = entry.placeName { Text(verbatim: place).fixedSize() }
                    }
                    date
                }
                .font(.caption2)
                .foregroundStyle(Color.meta)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .paperCard()
        .accessibilityElement(children: .combine)
        // 日期印是画出来的，照样读出日期。
        .accessibilityValue(SealPlaces.sealsDate(of: entry, today: today) ? Text(verbatim: DiaryDates.short(entry.day)) : Text(verbatim: ""))
    }

    /// 今天的一篇落定了：日期换成今天的日期印，和 iPhone 的列表一样。
    @ViewBuilder private var date: some View {
        if SealPlaces.sealsDate(of: entry, today: today) {
            DateSeal("\(entry.day.day)", width: 16, style: SealInk.Style(tone: .dark))
        } else {
            Text(verbatim: DiaryDates.dated(entry.day)).fontDesign(.rounded).monospacedDigit().fixedSize()
        }
    }
}

// MARK: 没写进去的一段

/// 首页最上面：退回来的一段。左边一截票根印着吹歪的短册，隔一排孔是没写进去的字。
struct ReturnedSlip: View {
    let write: WatchWrite

    var body: some View {
        HStack(spacing: 6) {
            Image("glyph.alert")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.ink)
                .frame(width: 26)
                .accessibilityHidden(true)
            Holes(vertical: true, color: .perforation).padding(.vertical, -8)
            VStack(alignment: .leading, spacing: 2) {
                Text("没写进照片说明").font(.caption2.weight(.semibold)).foregroundStyle(Color.meta)
                Text(verbatim: write.text)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .paperCard()
        .accessibilityElement(children: .combine)
    }
}

/// iPhone 写不进去的一段（照片删了、改不了说明）：原文留在这里，看过再删。删了就没有了，先问一句。
struct FailedWriteView: View {
    let write: WatchWrite
    @State var confirming = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView { FailedWriteContent(write: write, confirming: $confirming, dismiss: { dismiss() }) }
            .watchPage()
            .navigationTitle("没写进去")
    }
}

struct FailedWriteContent: View {
    let write: WatchWrite
    @Binding var confirming: Bool
    let dismiss: () -> Void
    @Environment(WatchStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                RuledText(text: write.text)
                // 照片还在表上的话，看得出是写给哪张的。
                if store.image(write.assetID) != nil {
                    WatchPicture(id: write.assetID, radius: 2).frame(width: 40, height: 40).accessibilityHidden(true)
                }
            }
            .padding(9)
            .paperCard()
            if confirming {
                Text("删掉这段？")
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity)
                Button("删掉") {
                    store.dismissFailed(write.id)
                    dismiss()
                }
                .buttonStyle(SlipButton(color: .red))
                Button("取消") { withAnimation(.snappy) { confirming = false } }
                    .buttonStyle(SlipButton())
            } else {
                Button { withAnimation(.snappy) { confirming = true } } label: {
                    Label("删掉这段", image: "glyph.trash")
                }
                .buttonStyle(SlipButton(color: .red))
            }
        }
        .padding(.horizontal, 3)
        .padding(.bottom, 8)
    }
}
