import SwiftUI

nonisolated enum MarkPalette {
    case light, dark, tinted

    var paper: UInt32 { self == .light ? 0xFFFCF6 : 0x10111D }
    var vermilion: UInt32 {
        switch self {
        case .light: 0xDC3822
        case .dark: 0xC63021
        case .tinted: 0x181818
        }
    }
    var background: Color { Color(cgColor: Self.rgb(paper)) }
    var ink: Color { Color(cgColor: Self.rgb(self == .light ? 0x34251F : 0xFFF8E6)) }

    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static func rgb(_ hex: UInt32) -> CGColor {
        let components = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
        return CGColor(colorSpace: space, components: components + [1])!
    }
}

/// 与 docs/design/Seal/PhotoDiary-seal.svg 共用印面。桌面图标由系统裁圆角。
nonisolated enum DiarySeal {
    static let launchSize: CGFloat = 18

    static func draw(in cg: CGContext, size: CGFloat, palette: MarkPalette, progress: CGFloat = 1, icon: Bool = false) {
        cg.saveGState()
        defer { cg.restoreGState() }
        let red = MarkPalette.rgb(palette.vermilion)
        let white = MarkPalette.rgb(palette == .tinted ? 0xFFFFFF : 0xFFF8E6)
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        cg.setFillColor(red)
        if icon { cg.fill(bounds) }
        else {
            let r = size * 0.105
            cg.addPath(CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil))
            cg.fillPath()
        }
        cg.translateBy(x: size / 2, y: size / 2)
        cg.scaleBy(x: size / 1000, y: size / 1000)
        func move(_ x: CGFloat, _ y: CGFloat) { cg.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { cg.addLine(to: CGPoint(x: x, y: y)) }
        func curve(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            cg.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a, y: b))
        }

        cg.setStrokeColor(white)
        cg.setLineWidth(21)
        cg.setLineJoin(.round)
        move(-347, -409)
        line(327, -411)
        curve(407, -411, 409, -352)
        line(411, 324)
        curve(408, 404, 355, 407)
        line(-345, 412)
        curve(-409, 411, -409, 357)
        line(-412, -342)
        curve(-412, -407, -347, -409)
        cg.closePath()
        cg.strokePath()
        move(-217, -429); line(-183, -423); line(-207, -390); line(-219, -396); cg.closePath()
        move(391, -175); line(425, -192); line(423, -154); line(416, -164); line(408, -151); cg.closePath()
        move(-430, 150); line(-398, 134); line(-390, 139); line(-401, 156); line(-397, 165); line(-426, 159); cg.closePath()
        move(206, 386); line(238, 418); line(217, 431); line(216, 409); line(203, 408); cg.closePath()
        move(-122, 379); line(-107, 421); line(-114, 430); cg.closePath()
        cg.fillPath()
        cg.setFillColor(white)
        move(-331, -411); line(-287, -409); line(-321, -393); cg.closePath()
        move(-403, -288); line(-390, -256); line(-406, -264); cg.closePath()
        move(405, 271); line(390, 300); line(410, 285); cg.closePath()
        cg.fillPath()

        // 相册读取时，印文按实际进度从上至下显出。
        cg.clip(to: CGRect(x: -500, y: -500, width: 1000, height: 1000 * min(1, max(0, progress))))
        cg.scaleBy(x: 0.9, y: 0.9)
        move(-361, -320)
        curve(-144, -337, -7, -340)
        curve(-111, -188, -198, -119)
        curve(-272, -189, -361, -320)
        cg.closePath()
        move(-257, -276)
        line(-197, -198)
        line(-112, -281)
        cg.closePath()
        cg.fillPath(using: .evenOdd)
        move(-221, -160)
        line(-167, -151)
        line(-154, 158)
        line(-225, 172)
        cg.closePath()
        cg.fillPath(using: .evenOdd)
        move(-353, -59)
        line(-318, -105)
        curve(-243, -50, -192, -10)
        line(-62, -127)
        line(-23, -77)
        curve(-84, -15, -187, 64)
        curve(-293, -6, -353, -59)
        cg.closePath()
        cg.fillPath(using: .evenOdd)
        move(-369, 74)
        line(-307, 82)
        line(-280, 280)
        curve(-190, 304, -100, 277)
        line(-80, 59)
        line(-18, 65)
        line(-34, 294)
        curve(-36, 335, -62, 342)
        curve(-207, 377, -309, 346)
        curve(-344, 335, -346, 303)
        cg.closePath()
        cg.fillPath(using: .evenOdd)
        move(-338, 144)
        curve(-213, 143, -51, 124)
        line(-48, 188)
        curve(-250, 209, -328, 202)
        cg.closePath()
        cg.fillPath(using: .evenOdd)
        move(53, -339)
        curve(174, -349, 349, -352)
        line(372, 8)
        curve(255, 6, 114, 37)
        line(129, 277)
        curve(226, 292, 366, 265)
        line(374, 337)
        curve(237, 370, 55, 344)
        line(39, -22)
        curve(165, -51, 291, -61)
        line(282, -279)
        curve(179, -284, 59, -267)
        cg.closePath()
        cg.fillPath(using: .evenOdd)
        cg.setFillColor(red)
        move(340, 293); line(364, 304); line(373, 280); cg.closePath()
        move(85, 136); line(121, 108); line(108, 145); cg.closePath()
        move(-304, 333); line(-286, 349); line(-277, 361); line(-303, 364); cg.closePath()
        move(-301, -342); line(-271, -339); line(-294, -315); cg.closePath()
        move(-232, 66); line(-217, 99); line(-225, 102); cg.closePath()
        cg.fillPath()
    }
}

struct BrandMark: View, Animatable {
    var width: CGFloat
    var palette: MarkPalette = .light
    var progress: CGFloat = 1
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                DiarySeal.draw(in: cg, size: size.width, palette: palette, progress: progress)
            }
        }
        .frame(width: width, height: width)
        .accessibilityHidden(true)
    }
}
