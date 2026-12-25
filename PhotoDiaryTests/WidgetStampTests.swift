import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 小组件上的画面：主屏那枚带附票的邮票、锁屏圆形的印位。画面在 WidgetShared 里，脱开小组件的环境就能画。
/// 设了环境变量 PHOTODIARY_SAMPLES（xcodebuild 前加 TEST_RUNNER_ 前缀）时，顺便把样张写到那个目录。
@Suite(.serialized)
@MainActor
struct WidgetStampTests {
    private nonisolated static let medium = CGSize(width: 338, height: 158), large = CGSize(width: 338, height: 354)
    private let day = DayStamp(year: 2026, month: 12, day: 25)!
    private let isSun: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && g < 110 && b < 90 }

    private var memory: WidgetMemory {
        WidgetMemory(id: "a", day: DayStamp(year: 2023, month: 12, day: 25)!, title: "江之岛的傍晚，风大得站不住。",
                     preview: "你把围巾分我一半，我们一直等到灯塔亮起来才往回走。", place: "藤泽市")
    }

    private struct Picture {
        let bytes: [UInt8], width: Int, image: CGImage
        func count(where match: (Int, Int, Int) -> Bool) -> Int {
            stride(from: 0, to: bytes.count - 3, by: 4).reduce(0) { $0 + (match(Int(bytes[$1]), Int(bytes[$1 + 1]), Int(bytes[$1 + 2])) ? 1 : 0) }
        }
        func pixel(_ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int) {
            let i = (Int(y * 3) * width + Int(x * 3)) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
    }

    private func picture(_ view: some View, size: CGSize, dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, image: image)
    }

    private func stamp(_ face: MemoryStamp.Face, photo: UIImage?, large: Bool = false, mono: Bool = false) -> some View {
        MemoryStamp(face: face, day: day, photo: photo, large: large, mono: mono)
            .background { if mono { Color(red: 0.2, green: 0.25, blue: 0.4) } else { Color.perforation } }
    }

    private func plain(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 90, height: 60)).image { color.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 90, height: 60)) }
    }

    /// 照片、附票都在票里，隔着那排孔；票角离小组件的边够远，不会被圆角裁掉。
    @Test(arguments: [(CGSize(width: 292, height: 141), false), (medium, false), (CGSize(width: 364, height: 170), false),
                      (CGSize(width: 292, height: 311), true), (large, true), (CGSize(width: 364, height: 382), true)])
    func partsStayOnTheStamp(size: CGSize, large: Bool) {
        let layout = MemoryStampLayout(widget: size, large: large), sheet = CGRect(origin: .zero, size: layout.stamp).insetBy(dx: MemoryStampLayout.hole, dy: MemoryStampLayout.hole)
        #expect(sheet.contains(layout.photo) && sheet.contains(layout.tab))
        #expect(!layout.photo.intersects(layout.tab))
        #expect(large ? layout.photo.maxY < layout.gutter && layout.tab.minY > layout.gutter : layout.photo.maxX < layout.gutter && layout.tab.minX > layout.gutter)
        // 圆角 27：方的票角收进来以后还在里面。
        let corner = (27 - MemoryStampLayout.desk) * sqrt(2.0)
        #expect(corner <= 27)
        // 空的那枚：画至少露出七成高，鸟居不被裁掉。
        let scene = MemoryStampLayout(widget: size, large: large, scene: true).photo
        #expect(scene.height / max(scene.width, scene.height) > 0.65)
        // 邮戳的日期（正中）落在照片上。
        #expect(layout.photo.contains(layout.postmark(large: large)))
    }

    /// 有日记的那枚右下角有一枚小日；照片是照片，不被压暗。
    @Test func memoryShowsPhotoAndSun() throws {
        let shot = try picture(stamp(.memory(memory, years: 3), photo: plain(.systemGreen)), size: Self.medium)
        #expect(shot.count(where: isSun) > 1000)
        let (r, g, b) = shot.pixel(60, 40)
        #expect(g > r + 60 && g > b + 60)
        // 齿孔里透出来的是底，不是纸。
        let paper = shot.pixel(8 + 5, 158 / 2 + 3)
        #expect(paper.0 > 245)
    }

    /// 照片还没缩好：空相纸上的邮戳深浅色下都看得见。
    @Test func postmarkShowsWithoutPhoto() throws {
        let layout = MemoryStampLayout(widget: Self.medium, large: false), center = layout.postmark(large: false)
        for dark in [false, true] {
            let shot = try picture(stamp(.memory(memory, years: 3), photo: nil), size: Self.medium, dark: dark)
            let ground = shot.pixel(MemoryStampLayout.desk + layout.photo.minX + 6, MemoryStampLayout.desk + layout.photo.minY + 6)
            var marked = 0
            for x in stride(from: center.x - 20, through: center.x + 12, by: 1) {
                for y in stride(from: center.y - 20, through: center.y + 20, by: 1) {
                    if abs(shot.pixel(MemoryStampLayout.desk + x, MemoryStampLayout.desk + y).0 - ground.0) > 70 { marked += 1 }
                }
            }
            #expect(marked > 60, "\(dark ? "深色" : "浅色")")
        }
    }

    /// 空的那枚：今天没写，太阳只露个头，印位是一圈点；写过了太阳升到位。
    @Test func emptyStampFollowsToday() throws {
        let waiting = try picture(stamp(.empty(wroteToday: false), photo: nil), size: Self.medium)
        let wrote = try picture(stamp(.empty(wroteToday: true), photo: nil), size: Self.medium)
        #expect(wrote.count(where: isSun) > waiting.count(where: isSun) + 1500)
        #expect(waiting.count(where: isSun) > 100)
    }

    /// 着色时系统只认透明度：画里除了照片不能有颜色，靠形状分得清；字和纸也不是同一块实底。
    @Test func monoHasNoColourOfItsOwn() throws {
        for large in [false, true] {
            let shot = try picture(stamp(.memory(memory, years: 3), photo: plain(.gray), large: large, mono: true), size: large ? Self.large : Self.medium)
            #expect(shot.count(where: isSun) == 0)
            #expect(shot.count { r, g, b in r > 240 && g > 240 && b > 240 } > 1000)
            // 纸面大部分还是透出来的底色。
            let tab = large ? shot.pixel(310, 215) : shot.pixel(318, 24)
            #expect(tab.0 < 120 && tab.2 > tab.0)
        }
    }

    /// 单色模式下空的那枚：写过，太阳的位置是一整块实的圆；没写，那里是空的，只有外面一圈珠子。画里别处都只有线。
    @Test func monoSceneTellsWrittenByShape() throws {
        for large in [false, true] {
            let size = large ? Self.large : Self.medium, frame = MemoryStampLayout(widget: size, large: large, scene: true).photo, side = max(frame.width, frame.height)
            let y = min(0, max(frame.height - side, -side * SceneImage.top)), desk = MemoryStampLayout.desk
            let sun = CGPoint(x: desk + frame.minX + (frame.width - side) * 0.62 + 0.815 * side, y: desk + frame.minY + y + 0.335 * side), r = 0.1 * side
            func solid(_ wrote: Bool) throws -> Double {
                let shot = try picture(stamp(.empty(wroteToday: wrote), photo: nil, large: large, mono: true), size: size)
                var white = 0, all = 0
                for dx in stride(from: -r * 0.6, through: r * 0.6, by: 1) {
                    for dy in stride(from: -r * 0.6, through: r * 0.6, by: 1) {
                        all += 1
                        if shot.pixel(sun.x + dx, sun.y + dy).0 > 230 { white += 1 }
                    }
                }
                return Double(white) / Double(all)
            }
            let wrote = try solid(true), waiting = try solid(false)
            #expect(wrote > 0.98 && waiting < 0.05)
            // 太阳整个露在画里。
            #expect(sun.y - r >= desk + frame.minY)
        }
    }

    /// 标题最多两行、正文至少两行；先缩面值，再截标题。
    @Test func noteGivesTheTextTwoLines() {
        let digits: (large: CGFloat, small: CGFloat) = (25, 18), big = NoteFit.heading(25), small = NoteFit.heading(18), pitch: CGFloat = 17.5
        func fit(_ room: CGFloat, _ title: Int, _ text: Int) -> NoteFit { .choose(room: room, pitch: pitch, title: title, text: text, digits: digits) }
        #expect(fit(big + pitch * 4, 3, 5) == NoteFit(digits: 25, titleLines: 2, lines: 4))
        #expect(fit(big + pitch * 3, 1, 5) == NoteFit(digits: 25, titleLines: 1, lines: 3))
        #expect(fit(small + pitch * 4, 2, 5) == NoteFit(digits: 18, titleLines: 2, lines: 4))
        #expect(fit(small + pitch * 3, 2, 5) == NoteFit(digits: 18, titleLines: 1, lines: 3))
        // 正文本来只有一行：不用为它截标题。
        #expect(fit(big + pitch * 3, 2, 1) == NoteFit(digits: 25, titleLines: 2, lines: 3))
        // 没有正文：标题有几行写几行。
        #expect(fit(big + pitch * 3, 3, 0) == NoteFit(digits: 25, titleLines: 3, lines: 3))
    }

    /// 真的中号尺寸：标题两行、正文长，两种都至少写得下两行正文。
    @Test(arguments: [CGSize(width: 292, height: 141), medium, CGSize(width: 364, height: 170)])
    func mediumKeepsTwoLinesOfText(size: CGSize) {
        let layout = MemoryStampLayout(widget: size, large: false)
        let room = layout.tab.height - 10 - 4 - SmallSun.size
        let fit = NoteFit.choose(room: room, width: layout.tab.width - 14, title: memory.title, text: memory.preview, size: 13, pitch: 17.5, digits: (25, 18))
        #expect(fit.lines - fit.titleLines >= 2)
        if size == Self.medium { #expect(fit.titleLines == 2) }
    }

    /// 锁屏圆形：没写是一圈点和短册，写过是一块实的圆——单色时白的面积差得很远。
    @Test func circleTellsWrittenByShape() throws {
        func white(_ wrote: Bool) throws -> Int {
            try picture(WriteTodayMark(day: 25, wrote: wrote).background(Color.black), size: CGSize(width: 72, height: 72)).count { r, g, b in r > 200 && g > 200 && b > 200 }
        }
        let empty = try white(false), sealed = try white(true)
        #expect(empty > 300)
        #expect(sealed > empty * 2)
    }

    /// “3 年前的今天”只放大数字，三种语言都是；日期里的点跟着数字走。
    @Test func denominationEnlargesDigits() {
        for text in ["3 年前的今天", "3年前の今日", "3 years ago today", "12.25"] {
            #expect(String(MemoryStamp.denomination(text, digits: 25, rest: 11).characters) == text)
        }
        #expect(MemoryStamp.denomination("12.25", digits: 25, rest: 11).runs.count == 1)
        #expect(MemoryStamp.denomination("3 年前的今天", digits: 25, rest: 11).runs.count == 2)
    }

    /// 小组件和控制中心用的图标都在资源里：名字写错，界面上是一块空白。
    @Test func glyphsExist() {
        for name in ["write", "place", "empty.photo"] { #expect(UIImage(named: "glyph.\(name)") != nil, "\(name)") }
    }

    // MARK: 样张

    private nonisolated static var samples: URL? { ProcessInfo.processInfo.environment["PHOTODIARY_SAMPLES"].map { URL(filePath: $0, directoryHint: .isDirectory) } }

    @Test(.enabled(if: samples != nil, "没有指定样张目录"))
    func writeSamples() throws {
        let folder = try #require(Self.samples)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let photo = UIImage(contentsOfFile: folder.appending(path: "photo.jpg").path) ?? plain(.systemTeal)
        func save(_ view: some View, _ size: CGSize, _ name: String, dark: Bool = false) throws {
            let shot = try picture(view, size: size, dark: dark)
            try #require(UIImage(cgImage: shot.image).pngData()).write(to: folder.appending(path: "\(name)-v2.png"))
        }
        let untitled = WidgetMemory(id: "b", day: DayStamp(year: 2016, month: 12, day: 25)!, title: "雪。", preview: "", place: nil)
        let faces: [(String, MemoryStamp.Face, UIImage?)] = [("memory", .memory(memory, years: 3), photo), ("short", .memory(untitled, years: 10), nil),
                                                              ("empty", .empty(wroteToday: false), nil), ("empty-wrote", .empty(wroteToday: true), nil)]
        for (name, face, image) in faces {
            for large in [false, true] {
                let size = large ? Self.large : Self.medium, sheet = "widget-\(large ? "large" : "medium")-\(name)"
                for dark in [false, true] {
                    try save(clipped(stamp(face, photo: image, large: large)), CGSize(width: size.width + 40, height: size.height + 40), "\(sheet)-\(dark ? "dark" : "light")", dark: dark)
                }
                // 着色：系统把颜色都拿掉，只留透明度，照片去色。底是仿的，不是系统的玻璃。
                try save(clipped(tinted(MemoryStamp(face: face, day: day, photo: image.map(gray), large: large, mono: true), .white)),
                         CGSize(width: size.width + 40, height: size.height + 40), "\(sheet)-tinted")
            }
        }
        // 最小的中号（SE、mini）。
        try save(clipped(stamp(.memory(memory, years: 3), photo: photo)), CGSize(width: 332, height: 181), "widget-medium-small-phone-memory-light")
        for wrote in [false, true] {
            let name = "lock-circular-\(wrote ? "written" : "unwritten")", side = CGSize(width: 72, height: 72)
            let mark = WriteTodayMark(day: 25, wrote: wrote).background(.white.opacity(0.18), in: .circle)
            try save(mark.padding(24).background(wall), CGSize(width: 120, height: 120), "\(name)-vibrant")
            try save(WriteTodayMark(day: 25, wrote: wrote, mono: false).frame(width: side.width, height: side.height).padding(24).background(Color.canvas), CGSize(width: 120, height: 120), "\(name)-color")
        }
        // 控制中心：系统只取图标，外面的圆和底是仿的。
        let control = Image("glyph.write").font(.system(size: 27, weight: .medium)).foregroundStyle(.white).frame(width: 68, height: 68).background(.white.opacity(0.22), in: .circle)
        try save(control.padding(24).background(wall), CGSize(width: 116, height: 116), "control-write")
        try save(ReminderPicture(photo: photo, day: day), ReminderPicture.size, "notification-picture")
    }

    private var wall: some View {
        LinearGradient(colors: [Color(red: 0.16, green: 0.22, blue: 0.42), Color(red: 0.42, green: 0.30, blue: 0.46)], startPoint: .top, endPoint: .bottom)
    }

    private func clipped(_ view: some View) -> some View {
        view.clipShape(.rect(cornerRadius: 26, style: .continuous)).padding(20).background(wall)
    }

    private func tinted(_ view: some View, _ color: Color) -> some View { view.grayscale(1).background(.white.opacity(0.14)) }

    private func gray(_ image: UIImage) -> UIImage {
        let context = CIContext(), input = CIImage(image: image)!
        let output = input.applyingFilter("CIPhotoEffectMono")
        return UIImage(cgImage: context.createCGImage(output, from: input.extent)!)
    }
}
