import SwiftUI

/// 搜索的“选择日期”：顶上是那张自己填的定期券，点哪一格就填哪一头，只填一头也行，票根是检索键；
/// 下面是一本挂历（月めくり）：顶上一条挂条，大字的月份旁边是和风月名和年号，每个日子底下印着六曜，
/// 周日是红的、周六是蓝的；左右一划撕掉一页。写过日记的日子角上有一点水色。
struct DateRangeCalendar: View {
    /// 交回起止（哪一头都可以没有）；`search` 是按了票根的检索键，否则只是填好了先放着。
    var onDone: (_ from: DayStamp?, _ to: DayStamp?, _ search: Bool) -> Void
    /// 横着的 iPad：屏幕矮，票和挂历上下叠着放不下（六行的月份要 840 多高），改成票在左、挂历在右；票是竖着的一张，上沿和挂条对齐。
    var side = false
    /// iPad 那么宽：弹层照挂历的高度开（系统给的那张只有 660 高，上下叠着时最后一行日子和页脚要滚才看得到），挂历一律六行，翻到哪个月都一样高。
    var roomy = false

    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @State private var from: DayStamp?
    @State private var to: DayStamp?
    @State private var active: DateEnd
    /// 摆着的是哪个月（那个月的第一天）。
    @State private var month: Date
    /// 翻月的方向：往后是 1。
    @State private var turn = 1

    init(from: DayStamp?, to: DayStamp?, active: DateEnd, side: Bool = false, roomy: Bool = false, onDone: @escaping (DayStamp?, DayStamp?, Bool) -> Void) {
        self.onDone = onDone
        self.side = side
        self.roomy = roomy || side
        _from = State(initialValue: from)
        _to = State(initialValue: to)
        _active = State(initialValue: active)
        let shown = (active == .start ? from ?? to : to ?? from) ?? .today
        _month = State(initialValue: Self.first(of: shown.date))
    }

    private static func first(of date: Date) -> Date { Calendar.diary.dateInterval(of: .month, for: date)?.start ?? date }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if side {
                        HStack(alignment: .top, spacing: Self.sideGap) {
                            // 票的上沿和挂条对齐（挂耳在挂条上面，高 26）；“今天”跟在票下面。
                            VStack(spacing: 6) {
                                form(upright: true)
                                footRow.padding(.horizontal, -8)
                            }
                            .frame(width: Self.sideForm)
                            .padding(.top, 26)
                            wallCalendar.frame(width: Self.sideCalendar)
                        }
                        .padding(.top, 14)
                    } else {
                        VStack(spacing: 0) {
                            form()
                                .padding(.horizontal, Metrics.page)
                                .padding(.top, 16)
                            wallCalendar
                                .padding(.horizontal, Metrics.page)
                                .padding(.top, 26)
                            footRow.padding(.horizontal, Metrics.page - 4).padding(.top, 10)
                        }
                        .frame(maxWidth: 560)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.canvas.ignoresSafeArea())
            .paperBar()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PaperToolbarItem(placement: .cancellationAction) {
                    Button("取消", glyph: "xmark") { dismiss() }
                }
                PaperToolbarItem(placement: .confirmationAction) {
                    Button("完成", glyph: "checkmark") { finish(search: false) }
                }
            }
            .sensoryFeedback(.selection, trigger: [from, to])
            .sensoryFeedback(.selection, trigger: month)
        }
        // 并排时弹层照这两栏的大小开；上下叠着时只照高度开。都正好放下六行的月份。
        .frame(idealWidth: side ? Self.sideForm + Self.sideGap + Self.sideCalendar + 48 : nil, idealHeight: side ? 680 : roomy ? 850 : nil)
        .presentationDetents([.large])
        .presentationSizing(.form.fitted(horizontal: side, vertical: roomy))
        .presentationDragIndicator(.hidden)
    }

    private static let sideForm = TimePassLayout.uprightSize.width, sideGap: CGFloat = 28, sideCalendar: CGFloat = 528

    private func form(upright: Bool = false) -> some View {
        DateForm(title: String(localized: "选择日期", bundle: .app, locale: .app), from: from, to: to, active: active, upright: upright,
                 pick: { end in withAnimation(.snappy) { active = end; show(end == .start ? from : to) } },
                 clear: { end in edit { $0.clear(end) } },
                 search: { finish(search: true) })
    }

    private func finish(search: Bool) {
        if search, from == nil, to == nil { return }
        onDone(from, to, search)
        dismiss()
    }

    // MARK: 挂历

    private var year: Int { Calendar.diary.component(.year, from: month) }
    private var thisMonth: Date { Self.first(of: .now) }
    private var firstYear: Int { Calendar.diary.component(.year, from: store.calendarMonths.last ?? .now) }

    /// 睦月、如月……十二个月的和风月名。
    private static let oldNames = ["睦月", "如月", "弥生", "卯月", "皐月", "水無月", "文月", "葉月", "長月", "神無月", "霜月", "師走"]  // lint:allow 历注，各语言都用原字
    /// 六曜：旧历的月加日除以六的余数。
    private static let rokuyo = ["大安", "赤口", "先勝", "友引", "先負", "仏滅"]  // lint:allow 历注，各语言都用原字
    private static let lunar = Calendar(identifier: .chinese)
    private static func rokuyo(_ date: Date) -> String {
        let c = lunar.dateComponents([.month, .day], from: date)
        return rokuyo[((c.month ?? 1) + (c.day ?? 1)) % 6]
    }
    /// 令和8年。
    private static let era: DateFormatter = {
        let f = DateFormatter()  // lint:allow 挂历上的日本年号，固定日文
        f.calendar = Calendar(identifier: .japanese)
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "Gy年"  // lint:allow 挂历上的日本年号，固定日文
        return f
    }()
    private static let saturday = Color(red: 0.22, green: 0.45, blue: 0.70)

    /// 干支：丙午。
    private static func zodiac(_ year: Int) -> String {
        let stems = Array("甲乙丙丁戊己庚辛壬癸"), branches = Array("子丑寅卯辰巳午未申酉戌亥"), n = ((year - 4) % 60 + 60) % 60  // lint:allow 历注，各语言都用原字
        return String([stems[n % 10], branches[n % 12]])
    }

    /// 二十四节气，从春分（太阳黄经 0°）起每 15° 一个。
    private static let terms = ["春分", "清明", "穀雨", "立夏", "小満", "芒種", "夏至", "小暑", "大暑", "立秋", "処暑", "白露",  // lint:allow 历注，各语言都用原字
                                "秋分", "寒露", "霜降", "立冬", "小雪", "大雪", "冬至", "小寒", "大寒", "立春", "雨水", "啓蟄"]  // lint:allow 历注，各语言都用原字
    private static let tokyo: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        return c
    }()
    /// 太阳黄经（度），低精度公式，误差约 0.01°。
    private static func sunLongitude(_ date: Date) -> Double {
        let n = date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
        let g = (357.528 + 0.9856003 * n) * .pi / 180
        let v = (280.460 + 0.9856474 * n + 1.915 * sin(g) + 0.020 * sin(2 * g)).truncatingRemainder(dividingBy: 360)
        return v < 0 ? v + 360 : v
    }
    /// 这一天（按日本时间）里太阳跨过 15° 的整倍数，就是那个节气。
    private static func term(_ day: DayStamp) -> String? {
        let c = Calendar.diary.dateComponents([.year, .month, .day], from: day.date)
        guard let start = tokyo.date(from: c) else { return nil }
        let a = Int(sunLongitude(start) / 15), b = Int(sunLongitude(start.addingTimeInterval(86400)) / 15)
        return a == b ? nil : terms[b % 24]
    }

    private var wallCalendar: some View {
        let dark = scheme == .dark
        return VStack(spacing: 0) {
            HangingBar(dark: dark)
            VStack(spacing: 0) {
                // 撕剩的纸边：前面几个月撕掉以后留在挂条底下的一小条。
                TornStub().fill(Color.paperCard.mix(with: Color.ink, by: 0.07)).frame(height: 7)
                    .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom).frame(height: 5) }
                yearLine.padding(.horizontal, 14).padding(.top, 6)
                heading.padding(.horizontal, 14).padding(.top, 2)
                monthRow.padding(.top, 8)
                // 子持罫：一粗一细两道线，和明信片的框是同一种。
                VStack(spacing: 2) {
                    Rectangle().fill(dark ? Color.ink.opacity(0.55) : Color.navy.opacity(0.9)).frame(height: 1.6)
                    Rectangle().fill(dark ? Color.ink.opacity(0.4) : Color.navy.opacity(0.7)).frame(height: 0.5)
                }
                .padding(.horizontal, 10).padding(.top, 2)
                weekdays.padding(.top, 8)
                days.padding(.top, 4)
                imprint.padding(.top, 8)
            }
            .background { Rectangle().fill(Color.paperCard).colorEffect(ShaderLibrary.paperGrain(.float(dark ? 0.04 : 0.05))) }
            .overlay { Rectangle().strokeBorder(Color.rim, lineWidth: 0.5).allowsHitTesting(false) }
        }
        // 底下还压着后面几个月的纸。
        .background(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                ForEach([3, 2, 1], id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2).fill(Color.paperCard)
                        .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Color.ink.opacity(0.16), lineWidth: 0.5) }
                        .padding(.horizontal, CGFloat(i) * 1.5).offset(y: CGFloat(i) * 2.5)
                }
            }
            .frame(height: 30)
        }
        .compositingGroup()
        .shadow(color: Color.ink.opacity(0.10), radius: 1, y: 1)
        .shadow(color: Color.ink.opacity(0.12), radius: 12, y: 8)
    }

    /// 顶上一行：年、年号、干支，右边左右拨年份。
    private var yearLine: some View {
        let now = Calendar.diary.component(.year, from: .now)
        return HStack(spacing: 0) {
            Text(verbatim: String(year))
                .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText(value: Double(year)))
            Text(verbatim: Self.era.string(from: month)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.inkSecondary).padding(.leading, 10)
                .accessibilityHidden(true)
            // 干支像挂历上那样圈在一个小框里。
            Text(verbatim: Self.zodiac(year)).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.ink)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Color.ink.opacity(0.55), lineWidth: 0.8) }
                .padding(.leading, 8)
                .accessibilityHidden(true)
            Spacer(minLength: 4)
            stepper(-1, enabled: year > firstYear)
            stepper(1, enabled: year < now)
        }
    }

    /// 大字的月份，旁边是和风月名；右边照挂历的老样子印着前一个月和后一个月的小月历，点一下翻过去。
    private var heading: some View {
        let cal = Calendar.diary, m = cal.component(.month, from: month)
        let before = cal.date(byAdding: .month, value: -1, to: month) ?? month, after = cal.date(byAdding: .month, value: 1, to: month) ?? month
        return HStack(alignment: .center, spacing: 10) {
            Text(verbatim: String(m))
                .font(.system(size: 62, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.ink)
                // 活版印的大字：右下一线亮边。
                .shadow(color: .white.opacity(scheme == .dark ? 0 : 0.9), radius: 0, x: 0.6, y: 0.8)
                .contentTransition(.numericText(value: Double(m)))
                .fixedSize()
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: Self.oldNames[m - 1]).font(.system(size: 17, weight: .bold)).foregroundStyle(Color.ink).tracking(3).fixedSize()
                Text(verbatim: DiaryDates.monthName(month)).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.meta).fixedSize()
            }
            .accessibilityHidden(true)
            Spacer(minLength: 2)
            MiniMonth(first: before, enabled: true) { go(to: before) }
            MiniMonth(first: after, enabled: after <= thisMonth) { go(to: after) }
        }
    }

    /// 页脚的署名栏：挂历底下印商号的那一条。
    private var imprint: some View {
        HStack(spacing: 8) {
            Circle().fill(Color.sun).frame(width: 9, height: 9)
            Text("照片日记").font(.system(size: 11, weight: .bold)).tracking(Locale.app.language.languageCode?.identifier == "en" ? 0.5 : 4).foregroundStyle(.white)
            Spacer()
            Text(verbatim: "\(Self.era.string(from: month))　\(Self.oldNames[Calendar.diary.component(.month, from: month) - 1])")
                .font(.system(size: 9.5, weight: .medium)).tracking(1).foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(Color.navy)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.35)).frame(height: 0.5).padding(.top, 2.5) }
        .accessibilityHidden(true)
    }

    private func stepper(_ by: Int, enabled: Bool) -> some View {
        Button { go(to: Calendar.diary.date(byAdding: .year, value: by, to: month) ?? month) } label: {
            Image("glyph.chevron.right").font(.system(size: 13, weight: .bold))
                .foregroundStyle(enabled ? Color.ink : Color(.quaternaryLabel))
                .scaleEffect(x: by < 0 ? -1 : 1)
                .frame(width: 36, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(!enabled)
        .accessibilityLabel(Text(verbatim: String(year + by)))
    }

    /// 十二个月排成一行当索引：摆着的那个月是主题色的圆，写过日记的月份底下有一点，还没到的月份是淡的。
    private var monthRow: some View {
        let cal = Calendar.diary, shown = cal.component(.month, from: month)
        let written = Set(store.diaries.lazy.filter { cal.component(.year, from: $0.sortDate) == year }.map { cal.component(.month, from: $0.sortDate) })
        return HStack(spacing: 0) {
            ForEach(1...12, id: \.self) { m in
                let date = cal.date(from: DateComponents(year: year, month: m, day: 1)) ?? month, ahead = date > thisMonth, on = m == shown
                Button { go(to: date) } label: {
                    VStack(spacing: 2) {
                        Text(verbatim: String(m))
                            .font(.system(size: 13, weight: on ? .bold : .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(on ? .white : ahead ? Color(.quaternaryLabel) : Color.inkSecondary)
                            .frame(width: 24, height: 24)
                            .background { if on { Circle().fill(brand) } }
                        Circle().fill(written.contains(m) ? Color.glyphTone : .clear).frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .disabled(ahead)
                .accessibilityLabel(Text(verbatim: DiaryDates.yearMonth(date)))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
    }

    /// 星期行：周日红、周六蓝，挂历上的老规矩。
    private var weekdays: some View {
        let cal = Calendar.diary
        return HStack(spacing: MonthColumns.plain.spacing) {
            ForEach(Array(DiaryDates.weekdaySymbols.enumerated()), id: \.offset) { i, name in
                let weekday = (cal.firstWeekday - 1 + i) % 7 + 1
                Text(name).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(weekday == 1 ? Color.sun : weekday == 7 ? Self.saturday : Color.inkSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .accessibilityHidden(true)
    }

    private var footRow: some View {
        HStack(spacing: 4) {
            Spacer()
            if month != thisMonth {
                Button { go(to: thisMonth) } label: {
                    Text("今天").font(.subheadline.weight(.semibold)).foregroundStyle(brand).frame(minHeight: 44).padding(.horizontal, 10)
                }
                .buttonStyle(.press)
            }
        }
        .frame(minHeight: 44)
    }

    private func go(to date: Date) {
        let target = min(Self.first(of: date), thisMonth)
        guard target != month else { return }
        turn = target > month ? 1 : -1
        withAnimation(.easeOut(duration: 0.32)) { month = target }
    }

    private func show(_ day: DayStamp?) {
        if let day { go(to: day.date) }
    }

    // MARK: 一个月的日子

    private var days: some View {
        let cal = Calendar.diary, today = DayStamp.today
        let leading = cal.leadingBlanks(before: month), count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let list = (0..<count).map { DayStamp(cal.date(byAdding: .day, value: $0, to: month)!) }
        // 这个月有几行就排几行，最后一行补满：罫线画到头。iPad 上一律六行：弹层照六行开，翻到哪个月都一样高。
        let cells = roomy ? 42 : (leading + count + 6) / 7 * 7
        return LazyVGrid(columns: MonthColumns.plain.grid, spacing: MonthColumns.plain.spacing) {
            ForEach(Array(0..<leading), id: \.self) { _ in Color.clear.frame(height: Self.row).background(alignment: .top) { Self.rule }.accessibilityHidden(true) }
            ForEach(list, id: \.self) { day in
                Button { select(day) } label: { cell(day, today: today) }
                    .buttonStyle(.press)
                    .disabled(day > today)
                    .accessibilityLabel(label(day, today: today))
                    .accessibilityValue(value(day))
                    .accessibilityAddTraits(day == from || day == to ? .isSelected : [])
            }
            ForEach(Array((leading + count)..<cells), id: \.self) { _ in Color.clear.frame(height: Self.row).background(alignment: .top) { Self.rule }.accessibilityHidden(true) }
        }
        .padding(.horizontal, 8)
        .background { Rectangle().fill(Color.paperCard).colorEffect(ShaderLibrary.paperGrain(.float(0.05))) }
        .id(month)
        // 撕掉一页：旧的那张从挂条那里掀起来掉下去，底下就是新的一个月。
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.12)),
                                removal: .modifier(active: TornPage(progress: 1, side: CGFloat(turn)), identity: TornPage(progress: 0, side: CGFloat(turn)))))
        .contentShape(Rectangle())
        // 左右一划翻一个月。
        .simultaneousGesture(DragGesture(minimumDistance: 28).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5 else { return }
            go(to: Calendar.diary.date(byAdding: .month, value: drag.translation.width < 0 ? 1 : -1, to: month) ?? month)
        })
    }

    private static let row: CGFloat = 50
    /// 每一行上面一道罫线，伸过格子之间的缝连成一条。
    private static var rule: some View { Rectangle().fill(Color.ink.opacity(0.13)).frame(height: 0.5).padding(.horizontal, -1.5) }

    private func select(_ day: DayStamp) {
        edit { $0.tap(day) }
    }

    private func edit(_ change: (inout DateSpan) -> Void) {
        var span = DateSpan(from: from, to: to, active: active)
        change(&span)
        withAnimation(.snappy) { (from, to, active) = (span.from, span.to, span.active) }
    }

    private func inRange(_ day: DayStamp) -> Bool {
        if day == from || day == to { return true }
        guard let from, let to else { return false }
        return day >= from && day <= to
    }

    private func label(_ day: DayStamp, today: DayStamp) -> String {
        let count = store.entries(on: day).count, date = DiaryDates.full(day)
        let label = count > 0 ? String(localized: "\(date)，\(count) 篇", bundle: .app, locale: .app) : date
        return day == today ? String(localized: "今天，\(label)", bundle: .app, locale: .app) : label
    }

    private func value(_ day: DayStamp) -> String {
        if day == from { return String(localized: "起点", bundle: .app, locale: .app) }
        if day == to { return String(localized: "终点", bundle: .app, locale: .app) }
        if inRange(day) { return String(localized: "在范围内", bundle: .app, locale: .app) }
        return ""
    }

    /// 一格：上面是日子，下面一行小字是六曜。起止是主题色的圆，中间连着一条带子；今天是一圈主题色；写过日记的角上一点水色。
    private func cell(_ day: DayStamp, today: DayStamp) -> some View {
        let selected = inRange(day), endpoint = day == from || day == to
        let weekday = Calendar.diary.component(.weekday, from: day.date), ahead = day > today
        let ink: Color = ahead ? Color(.quaternaryLabel) : weekday == 1 ? Color.sun : weekday == 7 ? Self.saturday : Color.ink
        return VStack(spacing: 0) {
            Text(verbatim: String(day.day))
                .font(.system(size: 19, weight: endpoint ? .bold : .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(endpoint ? .white : ink)
                .frame(width: RangeBand.height, height: RangeBand.height)
                .background {
                    if endpoint { Circle().fill(brand) } else if day == today { Circle().strokeBorder(brand, lineWidth: 1.5) }
                }
                .frame(maxWidth: .infinity)
                .background {
                    if let band = RangeBand(day: day, start: from, end: to) { RangeBandShape(band: band).fill(brand.opacity(0.15)) }
                }
            // 节气那天印节气（藏青、粗一点），别的日子印六曜。
            if let term = Self.term(day) {
                Text(verbatim: term)
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(ahead ? Color(.quaternaryLabel) : Color.ink)
                    .frame(height: Self.row - RangeBand.height - 4)
            } else {
                Text(verbatim: Self.rokuyo(day.date))
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(ahead ? Color(.quaternaryLabel) : selected ? brand : Color.meta)
                    .frame(height: Self.row - RangeBand.height - 4)
            }
        }
        .frame(height: Self.row)
        .background(alignment: .top) { Self.rule }
        .overlay(alignment: .topTrailing) {
            if !store.entries(on: day).isEmpty { Circle().fill(Color.glyphTone).frame(width: 5, height: 5).padding(.top, 3).padding(.trailing, 5) }
        }
        .contentShape(Rectangle())
    }
}

/// 挂历上正在填的一段日期：两格各一头，只填一头也行。挂历上点的日子都算在正在填的那一格头上。
struct DateSpan: Equatable {
    var from: DayStamp?
    var to: DayStamp?
    var active: DateEnd

    /// 点一天：填进正在填的那一格；开头填好、结尾还空着，就接着填结尾。再点一下这一格里的那天，这一格就空出来（选好一段以后再点结尾那天，回到只填开头）。
    mutating func tap(_ day: DayStamp) {
        if day == (active == .start ? from : to) { return clear(active) }
        switch active {
        case .start:
            from = day
            if to == nil { active = .end }
        case .end:
            to = day
        }
        // 两头填反了自己换过来；正在填的跟着刚点的那天走，再点它一下空出来的还是它。
        if let a = from, let b = to, a > b {
            (from, to) = (b, a)
            active = active == .start ? .end : .start
        }
    }

    /// 空出一格，接着填的就是它；两格都空了从开头填起。
    mutating func clear(_ end: DateEnd) {
        if end == .start { from = nil } else { to = nil }
        active = from == nil && to == nil ? .start : end
    }
}

/// 挂条：一条藏青的铁皮，上沿一线高光，两头各一颗铆钉，中间的挂耳上穿着一根绳，挂在钉子上。
private struct HangingBar: View {
    let dark: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width, top: CGFloat = 26, h = size.height - top, mid = w / 2
            let navy = Color.navy, lit = Color(red: 0.24, green: 0.36, blue: 0.52)
            // 绳：从钉子垂下来的两股。
            var cord = Path()
            cord.move(to: CGPoint(x: mid, y: 4)); cord.addQuadCurve(to: CGPoint(x: mid - 4, y: top - 4), control: CGPoint(x: mid - 9, y: 12))
            cord.move(to: CGPoint(x: mid, y: 4)); cord.addQuadCurve(to: CGPoint(x: mid + 4, y: top - 4), control: CGPoint(x: mid + 9, y: 12))
            context.stroke(cord, with: .color(Color.sun.opacity(0.9)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            // 钉子。
            context.fill(Path(ellipseIn: CGRect(x: mid - 3.5, y: 0.5, width: 7, height: 7)), with: .color(Color(white: dark ? 0.75 : 0.55)))
            context.fill(Path(ellipseIn: CGRect(x: mid - 2, y: 1.6, width: 2.6, height: 2.6)), with: .color(.white.opacity(0.8)))
            // 挂耳和铁皮。
            let ear = Path(roundedRect: CGRect(x: mid - 15, y: top - 11, width: 30, height: 22), cornerRadius: 11)
            let bar = Path(roundedRect: CGRect(x: 0, y: top, width: w, height: h), cornerSize: CGSize(width: 2.5, height: 2.5))
            context.fill(ear, with: .color(navy))
            context.fill(bar, with: .linearGradient(Gradient(colors: [lit, navy, navy.mix(with: .black, by: 0.25)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + h)))
            context.stroke(Path { $0.move(to: CGPoint(x: 3, y: top + 1)); $0.addLine(to: CGPoint(x: w - 3, y: top + 1)) }, with: .color(.white.opacity(0.35)), lineWidth: 0.6)
            // 挂孔：看得见后面的纸色，孔沿一圈金属。
            let hole = CGRect(x: mid - 4, y: top - 8, width: 8, height: 8)
            context.fill(Path(ellipseIn: hole), with: .color(Color.canvas))
            context.stroke(Path(ellipseIn: hole.insetBy(dx: -1, dy: -1)), with: .color(lit), lineWidth: 1)
            // 铆钉。
            for x in [9, w * 0.27, w * 0.73, w - 9] {
                let r = CGRect(x: x - 2.2, y: top + h / 2 - 2.2, width: 4.4, height: 4.4)
                context.fill(Path(ellipseIn: r), with: .color(lit))
                context.fill(Path(ellipseIn: r.insetBy(dx: 1.3, dy: 1.3).offsetBy(dx: -0.5, dy: -0.5)), with: .color(.white.opacity(0.7)))
            }
        }
        .frame(height: 38)
        .accessibilityHidden(true)
    }
}

/// 撕剩的纸边：下沿是撕出来的毛口。
private nonisolated struct TornStub: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path(), x: CGFloat = 0, i = 0
        p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: rect.maxX, y: 0))
        var edge: [CGPoint] = []
        while x < rect.maxX {
            // 不规则但每次画都一样。
            let n = sin(CGFloat(i) * 12.9898) * 43758.5453, r = n - n.rounded(.down)
            edge.append(CGPoint(x: x, y: rect.maxY - r * rect.height * 0.55))
            x += 3 + r * 5; i += 1
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 1))
        for point in edge.reversed() { p.addLine(to: point) }
        p.closeSubpath()
        return p
    }
}

/// 表头角上的小月历：前一个月、后一个月。
private struct MiniMonth: View {
    let first: Date
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        let cal = Calendar.diary, leading = cal.leadingBlanks(before: first), count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        Button(action: action) {
            VStack(spacing: 2) {
                Text(verbatim: DiaryDates.monthName(first)).font(.system(size: 9, weight: .bold)).foregroundStyle(Color.inkSecondary)
                Canvas { context, size in
                    let cw = size.width / 7, ch = size.height / 6
                    for d in 1...count {
                        let slot = leading + d - 1, column = slot % 7, weekday = (cal.firstWeekday - 1 + column) % 7 + 1
                        let color: Color = weekday == 1 ? .sun : weekday == 7 ? Color(red: 0.22, green: 0.45, blue: 0.70) : .inkSecondary
                        context.draw(Text(verbatim: String(d)).font(.system(size: 6, weight: .medium, design: .rounded)).foregroundColor(color),
                                     at: CGPoint(x: (CGFloat(column) + 0.5) * cw, y: (CGFloat(slot / 7) + 0.5) * ch))
                    }
                }
                .frame(width: 62, height: 44)
            }
            .padding(4)
            .opacity(enabled ? 1 : 0.35)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(!enabled)
        .accessibilityLabel(Text(verbatim: DiaryDates.yearMonth(first)))
    }
}

/// 撕掉的那一页：从上沿掀起来，往一边歪着掉下去。
private struct TornPage: ViewModifier {
    let progress: CGFloat
    let side: CGFloat

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(-55 * progress), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.6)
            .rotationEffect(.degrees(5 * progress * side), anchor: .top)
            .offset(x: -18 * progress * side, y: 70 * progress)
            .opacity(1 - progress)
            .zIndex(progress > 0 ? 1 : 0)
    }
}

/// 选中的范围在一天的格子里那一截带子：两头各伸到哪。同一行里一格接一格连成一条，换行、换月时收成圆头。
nonisolated struct RangeBand: Equatable {
    enum Reach {
        /// 停在起点、终点的圆里。
        case none
        /// 到格子边上收成圆头。
        case cap
        /// 伸进格子之间的缝，和旁边那格接上。
        case join
    }

    let leading: Reach
    let trailing: Reach

    static let height: CGFloat = 34

    /// 不在范围里、只选了一天时没有带子。
    init?(day: DayStamp, start: DayStamp?, end: DayStamp?, calendar: Calendar = .diary) {
        guard let start, let end, start < end, day >= start, day <= end else { return nil }
        let column = calendar.leadingBlanks(before: day.date)
        let length = calendar.range(of: .day, in: .month, for: day.date)?.count ?? 31
        let edge: Reach = day == start || day == end ? .none : .cap
        leading = day > start && column > 0 && day.day > 1 ? .join : edge
        trailing = day < end && column < 6 && day.day < length ? .join : edge
    }
}

private nonisolated struct RangeBandShape: Shape {
    let band: RangeBand

    func path(in rect: CGRect) -> Path {
        /// 格子之间的缝是 2，各伸一半。
        let overlap: CGFloat = 1, round = RangeBand.height / 2
        func reach(_ side: RangeBand.Reach, _ edge: CGFloat, outward: CGFloat) -> CGFloat {
            switch side {
            case .none: rect.midX
            case .cap: edge
            case .join: edge + outward * overlap
            }
        }
        let left = reach(band.leading, rect.minX, outward: -1), right = reach(band.trailing, rect.maxX, outward: 1)
        guard right > left else { return Path() }
        let head = band.leading == .cap ? round : 0, tail = band.trailing == .cap ? round : 0
        return UnevenRoundedRectangle(topLeadingRadius: head, bottomLeadingRadius: head, bottomTrailingRadius: tail, topTrailingRadius: tail)
            .path(in: CGRect(x: left, y: rect.midY - round, width: right - left, height: RangeBand.height))
    }
}
