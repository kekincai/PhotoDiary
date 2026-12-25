import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

// 把画面排进真的窗口，数像素：导航栏、菜单由 UIKit 接手画，写错了编译不报错，界面上是一块空白。

/// 一个铺满屏幕的窗口，固定浅色。
@MainActor
final class Host {
    let window: UIWindow

    init(_ view: some View, settle: Duration = .milliseconds(900)) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        try await Task.sleep(for: settle)
    }

    func close() { window.isHidden = true }

    /// 导航栏里居中的标题在窗口里的位置。不按屏幕正中猜：iPhone Duo 上按钮在侧栏，标题会偏、会靠左。
    /// 系统没有公开的办法问标题在哪，只能按类名找；以后改了名字，用它的测试会在 #require 上说清楚。
    var title: CGRect? { frames(of: "TitleControl", outside: nil).first }

    /// 工具栏按钮在窗口里的位置，iPhone 在导航栏上，Duo 在侧栏里。
    var barButtons: [CGRect] { frames(of: "UIKitBarItemHost", outside: "TitleControl") }

    private func frames(of name: String, outside excluded: String?) -> [CGRect] {
        var found: [CGRect] = []
        func walk(_ view: UIView) {
            let type = String(describing: type(of: view))
            if let excluded, type.contains(excluded) { return }
            if type.contains(name), view.bounds.width > 0, view.bounds.height > 0 { found.append(view.convert(view.bounds, to: window)) }
            view.subviews.forEach(walk)
        }
        walk(window)
        return found
    }

    /// 窗口里的导航栈。
    var navigation: UINavigationController? {
        func find(_ controller: UIViewController?) -> UINavigationController? {
            guard let controller else { return nil }
            return controller as? UINavigationController ?? controller.children.lazy.compactMap(find).first
        }
        return find(window.rootViewController)
    }

    /// 安全区的正中：Duo 右边有侧栏，不等于屏幕正中。
    var safeMidX: CGFloat { window.safeAreaLayoutGuide.layoutFrame.midX }

    /// `settled` 为假时截此刻屏幕上的样子（转场走到一半也照实截），不等界面更新完。
    func shot(settled: Bool = true) -> Shot { Shot(window: window, settled: settled) }
}

@MainActor
struct Shot {
    private let bytes: [UInt8]
    private let width: Int
    private let scale: CGFloat

    /// `size` 见方，画在窗口左上角。
    init(_ view: some View, size: CGFloat) async throws {
        let host = try await Host(ZStack(alignment: .topLeading) { Color.white; view }.ignoresSafeArea())
        self = host.shot()
        host.close()
    }

    init(window: UIWindow, settled: Bool = true) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: settled)
        }.cgImage!
        bytes = (try? SealInkTests.pixels(image)) ?? []
        width = image.width
        scale = 3
    }

    private func each(in rect: CGRect, _ body: (_ x: Int, _ y: Int, _ r: Int, _ g: Int, _ b: Int) -> Void) {
        for y in Int(rect.minY * scale)..<Int(rect.maxY * scale) {
            for x in Int(rect.minX * scale)..<Int(rect.maxX * scale) {
                let i = (y * width + x) * 4
                guard i >= 0, i + 2 < bytes.count else { continue }
                body(x, y, Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
            }
        }
    }

    func pixels(in rect: CGRect, where match: (Int, Int, Int) -> Bool) -> Set<Int> {
        var found: Set<Int> = []
        each(in: rect) { x, y, r, g, b in if match(r, g, b) { found.insert(y * width + x) } }
        return found
    }

    /// 符合条件的像素占的方框，单位是点。
    func bounds(in rect: CGRect, where match: (Int, Int, Int) -> Bool) -> CGRect? {
        let found = pixels(in: rect, where: match)
        guard !found.isEmpty else { return nil }
        let xs = found.map { $0 % width }, ys = found.map { $0 / width }
        let left = CGFloat(xs.min()!), top = CGFloat(ys.min()!)
        return CGRect(x: left / scale, y: top / scale, width: (CGFloat(xs.max()!) + 1 - left) / scale, height: (CGFloat(ys.max()!) + 1 - top) / scale)
    }

    func centroid(in rect: CGRect, where match: (Int, Int, Int) -> Bool) -> CGPoint? {
        let found = pixels(in: rect, where: match)
        guard !found.isEmpty else { return nil }
        let x = found.reduce(0) { $0 + $1 % width }, y = found.reduce(0) { $0 + $1 / width }
        return CGPoint(x: (CGFloat(x) / CGFloat(found.count) + 0.5) / scale, y: (CGFloat(y) / CGFloat(found.count) + 0.5) / scale)
    }

    func darkest(in rect: CGRect) -> (r: Int, g: Int, b: Int) {
        var out = (r: 255, g: 255, b: 255)
        each(in: rect) { _, _, r, g, b in if r + g + b < out.r + out.g + out.b { out = (r, g, b) } }
        return out
    }

    /// 这一块里最亮和最暗的像素的对比度（WCAG 的算法，1 到 21）：图标和它的底分不分得开。
    func contrast(in rect: CGRect) -> Double {
        func linear(_ v: Int) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        var low = 1.0, high = 0.0
        each(in: rect) { _, _, r, g, b in
            let l = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            low = min(low, l)
            high = max(high, l)
        }
        return (high + 0.05) / (low + 0.05)
    }

    /// 一行行的字：每行里每一簇的水平中心。隔开 12 点以上的算两簇。
    func textRows(in rect: CGRect) -> [[CGFloat]] {
        let ink = pixels(in: rect) { r, g, b in r + g + b < 640 }
        func runs(_ values: Set<Int>, gap: Int) -> [ClosedRange<Int>] {
            var out: [ClosedRange<Int>] = []
            for v in values.sorted() {
                if let last = out.last, v - last.upperBound <= gap { out[out.count - 1] = last.lowerBound...v } else { out.append(v...v) }
            }
            return out
        }
        let points = ink.map { (x: $0 % width, y: $0 / width) }
        return runs(Set(points.map(\.y)), gap: Int(2 * scale)).map { row in
            runs(Set(points.filter { row.contains($0.y) }.map(\.x)), gap: Int(12 * scale))
                .map { CGFloat($0.lowerBound + $0.upperBound + 1) / 2 / scale }
        }
    }
}

/// 没有旁白、也没有界面测试连着时，SwiftUI 不建辅助功能树：和界面测试一样把自动化开关打开。按名字找东西的测试先调一次。
enum AccessibilityTree {
    static func build() {
        typealias Switch = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: Switch.self)(1)
    }
}
