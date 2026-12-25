import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 标签在界面上是一枚荷札：孔和撕线的缺口是真的空的，左端削了角，沿边印着细框，大档穿一根线；选中整张涂色，篇数在撕线右边；大字号跟着长高。
/// 画的时候垫一块绿：该透的地方就是绿。
@Suite(.serialized)
@MainActor
struct TagLabelTests {
    /// SwiftUI 平时不建辅助功能树：和界面测试一样把自动化开关打开。
    init() {
        typealias Switch = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: Switch.self)(1)
    }

    private static let brandHex = "#2F6690"
    private let isGreen: (Int, Int, Int) -> Bool = { r, g, b in g > r + 60 && g > b + 60 }
    private let isBrand: (Int, Int, Int) -> Bool = { r, g, b in abs(r - 0x2F) < 14 && abs(g - 0x66) < 14 && abs(b - 0x90) < 14 }
    /// 补强纸的水色（浅色下 #5C9CCB）。
    private let isWater: (Int, Int, Int) -> Bool = { r, g, b in abs(r - 0x5C) < 8 && abs(g - 0x9C) < 8 && abs(b - 0xCB) < 8 }
    private let isPaper: (Int, Int, Int) -> Bool = { r, g, b in abs(r - 0xF1) < 5 && abs(g - 0xEE) < 5 && abs(b - 0xE6) < 5 }

    /// 离屏画成图（分享图也是这么导出的），签贴着左上角，四周留 10 点。
    private struct Picture {
        static let margin: CGFloat = 10
        let bytes: [UInt8], width: Int, size: CGSize

        func count(_ rect: CGRect, where match: (Int, Int, Int) -> Bool) -> Int {
            var n = 0
            for y in Int(((rect.minY + Self.margin) * 3).rounded())..<Int(((rect.maxY + Self.margin) * 3).rounded()) {
                for x in Int(((rect.minX + Self.margin) * 3).rounded())..<Int(((rect.maxX + Self.margin) * 3).rounded()) {
                    let i = (y * width + x) * 4
                    if i >= 0, i + 2 < bytes.count, match(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])) { n += 1 }
                }
            }
            return n
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat = 1, where match: (Int, Int, Int) -> Bool) -> Int {
            count(CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side), where: match)
        }
    }

    /// 大档左边有一截线位，孔跟着往右。
    private func holeX(_ size: TagSize, _ height: CGFloat? = nil) -> CGFloat {
        let h = height ?? size.height
        return TagShape.holeX(h) + (size == .large ? TagShape.lane(h) : 0)
    }

    private func picture(_ view: some View, type: DynamicTypeSize = .large, width: CGFloat? = nil) throws -> Picture {
        let renderer = ImageRenderer(content: view.padding(Picture.margin).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Color(hex: Self.brandHex)).environment(\.colorScheme, .light).dynamicTypeSize(type))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width,
                       size: CGSize(width: CGFloat(image.width) / 3 - Picture.margin * 2, height: CGFloat(image.height) / 3 - Picture.margin * 2))
    }

    // MARK: 形状

    @Test(arguments: TagSize.allCases, [false, true]) func holeAndCornersAreCutAway(size: TagSize, selected: Bool) throws {
        let shot = try picture(TagLabel(name: "旅行", size: size, selected: selected))
        let h = size.height, left = size == .large ? TagShape.lane(h) : 0, paper = selected ? isBrand : isPaper
        #expect(abs(shot.size.height - h) < 0.5, "\(size) 高 \(shot.size.height)")
        #expect(TagShape.holeRadius(h) * 2 >= 3, "孔太小，看不出来")
        // 往右下看：左边有压着孔沿的线。
        let r = TagShape.holeRadius(h)
        #expect(shot.box(holeX(size) + r * 0.45, h / 2 + r * 0.45, r * 0.45, where: isGreen) >= 3, "\(size) 孔没有透")
        for y in [1.5, h - 1.5] {
            #expect(shot.box(left + 1.5, y, 2, where: isGreen) >= 33, "\(size) 左角没有削掉")
            #expect(shot.box(shot.size.width - 4, y, 1, where: isGreen) == 0, "\(size) 右端不该削角")
        }
        #expect(shot.box(shot.size.width - (size == .small ? 3 : 7), h / 2, 2, where: paper) == 36, "\(size) 纸面颜色不对")
    }

    /// 补强纸：没选是水色，选中是白的；三档都有。
    @Test(arguments: TagSize.allCases) func patchIsWaterBlueAndTurnsWhite(size: TagSize) throws {
        let off = try picture(TagLabel(name: "旅行", size: size)), on = try picture(TagLabel(name: "旅行", size: size, selected: true))
        let h = size.height, ring = (TagShape.holeRadius(h) + TagShape.patchRadius(h, plain: size == .small)) / 2
        let below = CGPoint(x: holeX(size), y: h / 2 + ring)
        #expect(off.box(below.x, below.y, 0.7, where: isWater) >= 3, "\(size) 补强纸不是水色")
        #expect(on.box(below.x, below.y, 0.7) { r, g, b in r > 245 && g > 245 && b > 245 } >= 3, "\(size) 选中时补强纸不是白的")
        #expect(on.count(CGRect(origin: .zero, size: on.size), where: isWater) == 0)
    }

    private func drawing(_ size: TagSize, tear: CGFloat? = nil, part: TagDrawing.Part = .face, width: CGFloat = 120, scale: CGFloat = 3) -> TagDrawing {
        TagDrawing(shape: TagShape(size: CGSize(width: width, height: size.height), tear: tear, threaded: size == .large, plain: size == .small, scale: scale),
                   inks: TagInks(brand: Color(hex: Self.brandHex), dark: false, high: false, selected: false, onPhoto: false), part: part)
    }
    private func names(_ drawing: TagDrawing) -> Set<String> { Set((drawing.sheet + drawing.front).map(\.name)) }

    /// 每一档画哪几样：印框中、大档有；线只有大档有；小档只有纸、水色、孔。票根只是一截纸。
    @Test func eachSizeHasItsOwnDetails() {
        #expect(names(drawing(.small)) == ["side", "paper", "edge", "patch"])
        #expect(names(drawing(.medium)) == ["side", "paper", "edge", "frame", "frameGap", "patch", "patchEdge", "lip"])
        #expect(names(drawing(.large)).isSuperset(of: ["frame", "thread", "knot"]))
        #expect(names(drawing(.large, tear: 80, part: .stub)) == ["side", "paper", "edge", "notchEdge", "tear"])
        #expect(names(drawing(.medium, part: .blank)) == ["edge", "patch", "patchEdge", "lip"], "空白荷札不该有填色")
    }

    /// 先读到字，再看到孔：补强纸是签高的 36%，大档的孔还有 4 点多；印框淡。
    @Test func holeStaysBehindTheName() {
        for size in [TagSize.medium, .large] {
            let ratio = TagShape.patchRadius(size.height) * 2 / size.height
            #expect(ratio > 0.35 && ratio < 0.385, "\(size) 补强纸占签高 \(ratio)")
            #expect(TagShape.holeX(size.height) - TagShape.patchRadius(size.height) > 2, "\(size) 补强纸贴到尖端了")
        }
        #expect(TagShape.holeRadius(TagSize.large.height) * 2 >= 4)
        #expect(drawing(.large).sheet.first { $0.name == "patchEdge" }?.line?.lineWidth == 0.5)
    }

    /// 一个字的名字和两个字的签差不多宽；小档没有印框，照字的宽度来。
    @Test func shortNamesKeepARoomySlip() throws {
        for size in [TagSize.medium, .large] {
            let one = try picture(TagLabel(name: "家", size: size)), two = try picture(TagLabel(name: "旅行", size: size))
            #expect(abs(one.size.width - two.size.width) < 3, "\(size) \(one.size.width) \(two.size.width)")
        }
        #expect(try picture(TagLabel(name: "家", size: .small)).size.width < picture(TagLabel(name: "旅行", size: .small)).size.width - 8)
    }

    /// 印框离纸边 2.5 点，跟着削角走；到补强纸边上断开，不从孔上穿过。画出来看：框线在，补强纸外面一圈是纸色。
    @Test func frameFollowsTheEdgeAndGoesAroundTheHole() throws {
        let shot = try picture(TagLabel(name: "旅行"))
        let h = TagSize.medium.height, tinted: (Int, Int, Int) -> Bool = { r, g, b in r < 0xD8 && b > r && g < 0xE0 }
        for y in [3, h - 3.3] {
            let line = CGRect(x: 20, y: y - 1.2, width: 20, height: 2.4)
            #expect(shot.count(line, where: tinted) >= 50, "y \(y) 没有印框：\(shot.count(line, where: tinted))")
        }
        let gap = TagShape.patchRadius(h) + 0.8
        for angle in stride(from: 0.0, to: 360, by: 15) {
            let p = CGPoint(x: holeX(.medium) + gap * cos(angle * .pi / 180), y: h / 2 + gap * sin(angle * .pi / 180))
            #expect(shot.box(p.x, p.y, 0.34, where: tinted) == 0, "\(angle)° 印框碰到补强纸")
        }
    }

    /// 撕线两头各咬一个小口，也是真的空的；票根的底色比纸面深一点。
    @Test(arguments: [TagSize.medium, .large]) func tearLineIsNotchedAndTheStubIsDarker(size: TagSize) throws {
        let name = "旅行", shot = try picture(TagLabel(name: name, count: 8, size: size)), plain = try picture(TagLabel(name: name, size: size))
        let tear = plain.size.width, h = size.height
        for y in [0.6, h - 0.6] {
            #expect(shot.count(CGRect(x: tear - 2, y: y - 0.5, width: 4, height: 1), where: isGreen) >= 12, "y \(y) 没有缺口")
            #expect(shot.count(CGRect(x: tear + 4, y: y - 0.5, width: 3, height: 1), where: isGreen) == 0)
        }
        let stub = CGRect(x: tear + 3, y: 4, width: 3, height: 3)
        #expect(shot.count(stub, where: isPaper) == 0, "票根和纸面一个颜色")
        #expect(shot.count(stub) { r, g, b in r > 0xC8 && r < 0xEA && b > r } == 81, "票根不是掺了水色的纸")
    }

    /// 线在签自己的布局范围里，不伸到别的签上；中、小档没有。只有一根：结后面一股舒展开，一截短线头。
    @Test func threadStaysInItsLane() throws {
        let h = TagSize.large.height, lane = TagShape.lane(h)
        for width in [60.0, 200] {
            let bounds = CGRect(x: 0, y: 0, width: width, height: h), piece = drawing(.large, width: width)
            for mark in piece.front {
                let drawn = mark.line.map { mark.path.strokedPath($0) } ?? mark.path
                #expect(bounds.contains(drawn.boundingRect), "\(mark.name) 伸出去了：\(drawn.boundingRect)")
            }
            let ends = piece.shape.thread.boundingRect, tip = piece.shape.paper.minX
            #expect(tip - ends.minX > 10, "线太短：\(ends)")
            #expect(ends.maxX < piece.shape.hole.x && ends.maxX > piece.shape.hole.x - TagShape.holeRadius(h), "孔里该只露出压着左沿的一小段")
            #expect(abs(tip - piece.shape.knot.boundingRect.midX - 3) < 0.1 && abs(piece.shape.knot.boundingRect.width - 2.2) < 0.1, "结的位置、大小不对")
        }
        let shot = try picture(TagLabel(name: "旅行", size: .large)), dark: (Int, Int, Int) -> Bool = { r, g, b in r < 0x40 && g < 0x60 && b < 0x60 }
        #expect(shot.count(CGRect(x: 0, y: 0, width: lane, height: h / 2 + 3), where: dark) > 60, "线位里没有线")
        #expect(shot.count(CGRect(x: -8, y: 0, width: 7.5, height: h), where: isGreen) == 23 * Int(h) * 3, "线画到外面去了")
    }

    /// 边、撕线落在整像素上：2 倍、3 倍屏都是一像素，不发虚。
    @Test(arguments: [2.0, 3.0]) func linesLandOnPixels(scale: CGFloat) throws {
        let piece = drawing(.medium, tear: 70.4, width: 100.3, scale: scale), px = 1 / scale
        func whole(_ v: CGFloat) -> Bool { abs(v * scale - (v * scale).rounded()) < 0.001 }
        #expect([piece.shape.paper.minX, piece.shape.paper.maxX, piece.shape.paper.maxY, try #require(piece.shape.cut)].allSatisfy(whole))
        for name in ["edge", "frame", "tear"] {
            let mark = try #require(piece.sheet.first { $0.name == name }), line = try #require(mark.line)
            let drawn = mark.path.strokedPath(line).boundingRect
            #expect(whole(drawn.minX) && whole(drawn.maxX), "\(name) \(drawn)")
        }
        #expect(abs(try #require(piece.sheet.first { $0.name == "edge" }?.line).lineWidth - px) < 0.001)
    }

    // MARK: 颜色

    /// 白字压在选中的底色上：九种主题色，浅色、深色、增强对比度，都够 4.5 : 1；本来就够的不动。
    @Test(arguments: BrandColor.allCases, [false, true]) func whiteTextIsReadable(preset: BrandColor, dark: Bool) {
        for high in [false, true] {
            let traits = UITraitCollection { $0.userInterfaceStyle = dark ? .dark : .light; $0.accessibilityContrast = high ? .high : .normal }
            let brand = UIColor(Color.brand(hex: preset.rawValue)).resolvedColor(with: traits)
            let inks = TagInks(brand: Color.brand(hex: preset.rawValue), dark: dark, high: high, selected: true, onPhoto: false)
            #expect(TagInks.whiteContrast(on: UIColor(inks.paper)) >= 4.5, "\(preset) dark \(dark) high \(high)")
            #expect(TagInks.whiteContrast(on: UIColor(inks.stub)) >= 4.5)
            if TagInks.whiteContrast(on: brand) >= 4.6 { #expect(UIColor(inks.paper) == brand || inks.paper == Color(brand)) }
        }
    }

    /// 压在照片上：线是白的，孔的内沿是白 40%。
    @Test func slipsOnPhotosUseWhiteThread() {
        let inks = TagInks(brand: Color(hex: Self.brandHex), dark: false, high: false, selected: false, onPhoto: true)
        #expect(UIColor(inks.thread) == .white || inks.thread == Color(.white))
        #expect(inks.lip == .white.opacity(0.4))
        let shape = TagShape(size: CGSize(width: 120, height: TagSize.large.height), threaded: true)
        #expect(names(TagDrawing(shape: shape, inks: inks, part: .face)).contains("threadCase"), "亮处的白线没有垫底")
    }

    // MARK: 动作

    /// 起点、终点、中途的姿势；“减少动态效果”时一律不动，只淡入淡出。
    @Test func motionsStartAndEndWhereTheyShould() {
        #expect(TagMotion.hang(0, still: false).angle == 12 && TagMotion.hang(0, still: false).opacity == 0)
        #expect(TagMotion.hang(1, still: false) == TagPose())
        #expect(stride(from: 0.2, to: 0.6, by: 0.02).contains { TagMotion.hang($0, still: false).angle < -1 }, "没有荡过去")
        #expect(TagMotion.tear(0, still: false) == TagPose())
        // 票根先走完，签身还没动。
        let split = TagMotion.tear(TagMotion.stubTime / TagMotion.tearTime, still: false)
        #expect(split.stubShift == 6 && split.stubOpacity == 0 && split.angle == 0 && split.opacity == 1)
        let gone = TagMotion.tear(1, still: false)
        #expect(gone.angle > 0 && gone.drop > 0 && gone.opacity < 0.001)
        #expect(TagMotion.take(1, still: false).drop < 0 && TagMotion.take(1, still: false).opacity == 0)
        #expect(TagMotion.swing(selected: true, still: false) == -4 && TagMotion.swing(selected: false, still: false) > 0)
        for t in stride(from: 0.0, through: 1, by: 0.1) {
            for pose in [TagMotion.hang(t, still: true), TagMotion.tear(t, still: true), TagMotion.take(t, still: true), TagMotion.pressed(true, still: true)] {
                #expect(pose.angle == 0 && pose.drop == 0 && pose.stubShift == 0, "减少动态效果时动了")
            }
        }
        #expect(TagMotion.swing(selected: true, still: true) == 0 && TagMotion.swing(selected: false, still: true) == 0)
    }

    /// 筛选条上的签：挂上以后是正的、看得见；点叉，先撕票根，条件才去掉，只去掉一次。
    @Test func tokenTearsBeforeItIsRemoved() async throws {
        var removed = 0
        let host = try await Host(FilterToken(label: "旅行") { removed += 1 }.environment(\.brand, Color(hex: Self.brandHex)).environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        try await Task.sleep(for: .seconds(TagMotion.hangTime + 0.4))
        let cross = try #require(EditorPageTests.Element.all(in: host.window).first { $0.label.contains("旅行") && $0.label != "旅行" })
        _ = cross.object.accessibilityActivate(); _ = cross.object.accessibilityActivate()
        #expect(removed == 0, "票根还没撕开就去掉了")
        try await Task.sleep(for: .seconds(TagMotion.tearTime + 0.6))
        #expect(removed == 1)
    }

    /// 选中：平涂主题色、白字；没选：纸面上是主题色的字。
    @Test func selectedSlipIsPaintedBrand() throws {
        let on = try picture(TagLabel(name: "旅行", selected: true)), off = try picture(TagLabel(name: "旅行"))
        let words = CGRect(x: 21, y: 7, width: 30, height: 22)
        #expect(on.count(words) { r, g, b in r > 240 && g > 240 && b > 240 } > 200, "选中时字不是白的")
        #expect(off.count(words, where: isBrand) > 200, "名字不是主题色")
        let whole = CGRect(origin: .zero, size: off.size)
        #expect(on.count(whole, where: isBrand) > off.count(whole, where: isBrand) * 3)
        #expect(on.count(whole, where: isPaper) == 0)
    }

    /// 篇数在右端，和名字隔一道竖的虚线；没有篇数就没有这道线。
    @Test func countSitsBehindATearLine() throws {
        let plain = try picture(TagLabel(name: "旅行", size: .large)), counted = try picture(TagLabel(name: "旅行", count: 8, size: .large))
        #expect(counted.size.width > plain.size.width + 15)
        func dashes(_ shot: Picture) -> [CGFloat] {
            stride(from: holeX(.large) + 10, to: shot.size.width - 2, by: 1.0 / 3).filter { x in
                // 从上到下一段一段的：有线的和是纸的各占一半左右，换过很多次。
                let marks = stride(from: 4.0, to: 38, by: 1.0 / 3).map { shot.count(CGRect(x: x, y: $0, width: 0.34, height: 0.34), where: isPaper) == 0 }
                return zip(marks, marks.dropFirst()).count(where: { $0 != $1 }) >= 10
            }
        }
        #expect(dashes(plain).isEmpty, "没有篇数却有撕线")
        let tear = try #require(dashes(counted).first, "没有撕线")
        #expect(abs(tear - plain.size.width) < 3, "撕线不在名字后面：\(tear)")
        #expect(counted.count(CGRect(x: tear + 3, y: 9, width: counted.size.width - tear - 5, height: 24)) { r, g, b in r < 170 } > 30, "撕线右边没有篇数")
    }

    /// 票根按位数取宽：同样位数，“1”和“8”的撕线在同一个地方；位数多了才宽一档。
    @Test func stubWidthGoesByDigits() throws {
        func width(_ count: Int) throws -> CGFloat { try picture(TagLabel(name: "旅行", count: count, size: .large)).size.width }
        let one = try width(1), two = try width(11), three = try width(111)
        #expect(try width(8) == one); #expect(try width(88) == two); #expect(try width(888) == three)
        #expect(two > one + 5 && three > two + 5)
    }

    // MARK: 大小

    /// 最大的字号：签跟着长高，名字没有截断（宽度和不限宽时一样，字放得下）。
    @Test(arguments: [TagSize.small, .medium, .large]) func growsWithTheTextSize(size: TagSize) throws {
        let normal = try picture(TagLabel(name: "镰仓散步", count: 12, size: size)), big = try picture(TagLabel(name: "镰仓散步", count: 12, size: size), type: .accessibility5)
        let r = TagShape.holeRadius(big.size.height)
        #expect(big.size.height > normal.size.height * 1.8, "\(size) 没有长高：\(big.size)")
        let words = ceil(("镰仓散步" as NSString).size(withAttributes: [.font: UIFont.preferredFont(
            forTextStyle: size.style.uiKit, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))]).width)
        #expect(big.size.width > words + big.size.height * 0.5, "\(size) 名字被截了")
        #expect(big.box(holeX(size, big.size.height) + r * 0.45, big.size.height / 2 + r * 0.45, r * 0.45, where: isGreen) >= 9, "大字号下孔没有透")
        #expect(big.box(holeX(size, big.size.height) - TagShape.holeX(big.size.height) + 3, 3, 4, where: isGreen) >= 140, "大字号下没有削角")
    }

    /// 比一行还宽的名字：一行，末尾截断，不伸出去；右端还是完整的签。
    @Test func longNamesStayInsideTheRow() throws {
        let name = "二十个字的标签名字特别特别长一行放不下啊"
        #expect(name.count == CaptionFormat.maxTagLength)
        let shot = try picture(FlowLayout(spacing: 8) { TagLabel(name: name, size: .large); TagLabel(name: "旅行", size: .large) }, width: 260)
        #expect(shot.size.width <= 241 && shot.size.height == TagSize.large.height * 2 + 8, "\(shot.size)")
        // 省略以后左右的留白和短名字一样：没有多出来一个字的空。
        let left = try #require(stride(from: holeX(.large) + 11, to: 100, by: 1.0 / 3).first { shot.count(CGRect(x: $0, y: 9, width: 0.34, height: 24), where: isBrand) > 0 })
        #expect(left < holeX(.large) + 18, "名字前面空了一块：\(left)")
        let right = stride(from: shot.size.width - 1, to: 100, by: -1.0 / 3).first { shot.box($0, 21, 1, where: isPaper) == 9 }
        #expect(try #require(right) > shot.size.width - 20, "签没有占到一行宽：\(right ?? 0)")
    }

    /// 带图标、带票根的筛选条件：放得下就一个字都不省，最大的字号也一样。
    @Test(arguments: [DynamicTypeSize.large, .accessibility5]) func tokensKeepTheirWholeName(type: DynamicTypeSize) throws {
        func width(_ face: some View) throws -> CGFloat { try picture(face, type: type, width: 420).size.width }
        let cross = Image("glyph.xmark").font(.footnote.weight(.bold))
        func slip(_ fixed: Bool) -> some View {
            FlowLayout(spacing: 8) {
                TagSlip(selected: true) { HStack(spacing: 5) { Image("glyph.place"); Text(verbatim: "镰仓市").fixedSize(horizontal: fixed, vertical: false) } } stub: { cross }
            }
        }
        #expect(abs(try width(slip(false)) - width(slip(true))) < 1)
    }

    // MARK: 用到的地方

    /// 离屏导出的分享图上也是荷札：正文下面有打了孔的签，孔里是相纸。
    @Test func sharedTagsAreSlips() throws {
        let renderer = ImageRenderer(content: SharePaper.Tags(tags: ["旅行", "镰仓"]).padding(Picture.margin).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Color(hex: Self.brandHex)).environment(\.colorScheme, .light))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        let shot = Picture(bytes: try SealInkTests.pixels(image), width: image.width, size: .zero)
        #expect(shot.box(holeX(.medium) + 0.6, TagSize.medium.height / 2 + 0.6, 1, where: isGreen) >= 7)
        #expect(shot.box(1.5, 1.5, 2, where: isGreen) == 36)
    }

    /// 图标和签是同一个形状，资源里有。读出来的是名字和篇数，没有井号。
    @Test func slipsReadAsTagsWithoutHashes() async throws {
        #expect(UIImage(named: "glyph.tag") != nil)
        let host = try await Host(VStack { TagLabel(name: "旅行", count: 8); TagLabel(name: "京都") }
            .environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        let labels = EditorPageTests.Element.all(in: host.window).map(\.label)
        #expect(labels.contains(Spoken.tag("京都")), "\(labels)")
        #expect(labels.contains { $0.hasPrefix(Spoken.tag("旅行")) && $0.contains("8") }, "\(labels)")
        #expect(!labels.contains { $0.contains("#") })
    }

    // MARK: 样张

    /// 写到 build/ideas/tags（只在这台 Mac 的模拟器上，工程目录在才写），验收看这几张。
    @Test func samples() async throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/tags")
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        func save(_ name: String, width: CGFloat? = 390, dark: Bool = false, type: DynamicTypeSize = .large, scale: CGFloat = 3, ground: Color = .canvas, _ view: some View) throws {
            let renderer = ImageRenderer(content: view.padding(20).frame(width: width, alignment: .leading).background(ground)
                .environment(\.brand, Color.brand(hex: Self.brandHex)).environment(\.locale, AppLanguage.current.locale)
                .environment(\.colorScheme, dark ? .dark : .light).dynamicTypeSize(type))
            renderer.scale = scale
            let image = try #require(renderer.cgImage)
            try UIImage(cgImage: image).pngData()?.write(to: folder.appending(path: "\(name)-v3.png"))
        }
        let sky = LinearGradient(colors: [Color(hex: "#EAF1F4"), Color(hex: "#F7E9CF")], startPoint: .top, endPoint: .bottom)
        let night = LinearGradient(colors: [Color(hex: "#1B2A33"), Color(hex: "#0E1512")], startPoint: .top, endPoint: .bottom)
        for dark in [false, true] {
            let suffix = dark ? "-dark" : "-light"
            try save("slips" + suffix, dark: dark, VStack(alignment: .leading, spacing: 18) {
                FlowLayout(spacing: 2, lineSpacing: 8) {
                    TagLabel(name: "旅行", count: 8, size: .large); TagLabel(name: "散步", count: 23, size: .large); TagLabel(name: "京都", count: 3, size: .large)
                    TagLabel(name: "镜头测试", count: 128, size: .large); TagLabel(name: "coffee", count: 1, size: .large); TagLabel(name: "家", size: .large)
                }
                FlowLayout(spacing: 8) { TagLabel(name: "旅行"); TagLabel(name: "镰仓", count: 12); TagLabel(name: "Film") }
                FlowLayout(spacing: 6) { TagLabel(name: "旅行", size: .small); TagLabel(name: "镰仓", size: .small); TagLabel(name: "Film", size: .small) }
                FlowLayout(spacing: 8) { TagLabel(name: "旅行", count: 8, size: .large, selected: true); TagLabel(name: "镰仓", selected: true); TagLabel(name: "小", size: .small, selected: true) }
                HStack { TagLabel(name: "旅行"); TagLabel(name: "镰仓", size: .small) }.padding(12).background(Color.paperCard)
                FlowLayout { TagLabel(name: "二十个字的标签名字特别特别长一行放不下啊", count: 8, size: .large) }
            })
            // 位数一样的，撕线对得齐。
            try save("counts" + suffix, width: nil, dark: dark, HStack(alignment: .top, spacing: 12) {
                ForEach([[1, 8, 4], [11, 88, 40], [111, 888, 128]], id: \.self) { group in
                    VStack(alignment: .leading, spacing: 8) { ForEach(group, id: \.self) { TagLabel(name: "旅行", count: $0, size: .large) } }
                }
            })
            // 一枚大档签放大 4 倍看：线还是按 3 倍屏的一像素画。
            try save("closeup" + suffix, width: nil, dark: dark, scale: 12, TagLabel(name: "旅行", count: 8, size: .large).environment(\.displayScale, 3))
            try save("closeup-selected" + suffix, width: nil, dark: dark, scale: 12, TagLabel(name: "旅行", count: 8, size: .large, selected: true).environment(\.displayScale, 3))
            try save("motion-hang" + suffix, width: nil, dark: dark, HStack(spacing: 10) {
                ForEach(0..<10) { i in strip(Double(i) / 9) { TagMotion.hang($0, still: false) } }
            })
            try save("motion-tear" + suffix, width: nil, dark: dark, HStack(spacing: 10) {
                ForEach(0..<10) { i in strip(Double(i) / 9) { TagMotion.tear($0, still: false) } }
            })
        }
        func strip(_ t: Double, _ pose: @escaping (Double) -> TagPose) -> some View {
            TagSlip(selected: true) { Text(verbatim: "旅行") } stub: { Image("glyph.xmark").font(.footnote.weight(.bold)) }
                .modifier(TagAction(progress: t, pose: pose)).padding(.vertical, 24)
        }
        try save("on-photos", HStack(spacing: 16) {
            ForEach([sky, night].indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 0) {
                    RoundedRectangle(cornerRadius: 14).fill([sky, night][i]).frame(height: 150)
                    TagLabel(name: "旅行", size: .large, onPhoto: true).padding(.leading, 2).padding(.top, -34)
                    TagLabel(name: "旅行", size: .large, selected: true, onPhoto: true).padding(.leading, 2).padding(.top, -134)
                }
            }
        })
        try save("slips-accessibility5", type: .accessibility5, FlowLayout(spacing: 10) {
            TagLabel(name: "旅行", count: 8, size: .large); TagLabel(name: "镰仓"); TagLabel(name: "小档", size: .small)
            TagLabel(name: "镜头测试镜头测试", size: .large)
        })
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 260)).image { context in
            UIColor(red: 0.55, green: 0.68, blue: 0.75, alpha: 1).setFill(); context.fill(CGRect(x: 0, y: 0, width: 400, height: 170))
            UIColor(red: 0.30, green: 0.42, blue: 0.36, alpha: 1).setFill(); context.fill(CGRect(x: 0, y: 170, width: 400, height: 90))
        }
        let entry = DiaryEntry(id: "s", caption: "风很舒服，第一次用新镜头拍日落。\n在河边坐到天黑。 #旅行# #镰仓# #镜头测试#\n— 2026.10.31", keywords: [], creationDate: date(2026, 10, 31),
                               latitude: nil, longitude: nil, mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "镰仓市", timeZoneID: nil)
        let only = DiaryEntry(id: "t", caption: "#旅行# #镰仓#\n— 2026.10.30", keywords: [], creationDate: date(2026, 10, 30),
                              latitude: nil, longitude: nil, mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "镰仓市", timeZoneID: nil)
        let renderer = ImageRenderer(content: ShareCard(entry: entry, photo: photo, number: 15).environment(\.brand, Color(hex: Self.brandHex)))
        renderer.scale = 3
        try UIImage(cgImage: #require(renderer.cgImage)).pngData()?.write(to: folder.appending(path: "share-v3.png"))
        for dark in [false, true] {
            try save(dark ? "cards-dark" : "cards-light", dark: dark, VStack(alignment: .leading, spacing: 20) {
                EntryCard(entry: entry); EntryRow(entry: entry); EntryLine(entry: only); ExcerptText(entry: only, meta: "10月30日")
            })
        }

        // 滚动视图、导航栏、自己挂上去的签离屏画不出来：排进窗口截图。照片库是假的，照片位置是空的底色。
        let library = FakeLibrary()
        for (i, caption) in ["风很舒服 #旅行#", "苔藓 #京都# #旅行#", "银杏 #散步#", "咖啡 #咖啡#", "又走了一圈 #散步# #镜头测试#"].enumerated() {
            library.seed("\(i)", caption: caption + "\n— 2026.10.\(10 + i)", date: date(2026, 10, 10 + i))
        }
        let store = await startedStore(library)
        func screen(_ name: String, dark: Bool = false, type: DynamicTypeSize = .large, _ view: some View) async throws {
            let host = try await Host(view.environment(store).environment(Router()).environment(Intelligence()).dynamicTypeSize(type)
                .environment(\.brand, Color.brand(hex: Self.brandHex)).environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(100))
            defer { host.close() }
            host.window.overrideUserInterfaceStyle = dark ? .dark : .light
            try await Task.sleep(for: .milliseconds(1200))
            var drawn = false, image = UIImage()
            for _ in 0..<8 where !drawn {
                image = UIGraphicsImageRenderer(bounds: host.window.bounds).image { _ in drawn = host.window.drawHierarchy(in: host.window.bounds, afterScreenUpdates: true) }
                if !drawn { try await Task.sleep(for: .milliseconds(500)) }
            }
            try image.pngData()?.write(to: folder.appending(path: "\(name)-v3.png"))
        }
        /// 筛选条上会出现的几种签。
        var tokens: some View {
            FlowLayout(spacing: 8) {
                FilterToken(label: "旅行") {}; FilterToken(label: "镰仓市", symbol: "glyph.place") {}
                FilterToken(label: "10月1日–10月31日", symbol: "glyph.calendar", edit: {}) {}
                BlankSlip { Image("glyph.calendar.plus").font(.body.weight(.medium)) }.frame(minHeight: 44)
                IntelligenceMark().frame(minHeight: 44)
                IntentToken(label: "散步") {}; IntentToken(label: "杉并区", symbol: "glyph.place") {}
            }
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.canvas)
        }
        for dark in [false, true] {
            let suffix = dark ? "-dark" : ""
            try await screen("tokens" + suffix, dark: dark, tokens)
            try await screen("page-tags" + suffix, dark: dark, NavigationStack { TagsView() })
            try await screen("page-tag" + suffix, dark: dark, NavigationStack { TagEntriesView(tag: "旅行") })
            try await screen("page-search" + suffix, dark: dark, NavigationStack { SearchView() })
            try await screen("editor-bar" + suffix, dark: dark, VStack {
                Spacer()
                EditorBar(tags: ["旅行", "镰仓", "散步"], typing: true, editing: true, count: 42, onHash: {}, onTag: { _ in }, onDismiss: {})
            }.background(Color.canvas))
        }
        try await screen("tokens-accessibility5", type: .accessibility5, tokens)
    }
}
