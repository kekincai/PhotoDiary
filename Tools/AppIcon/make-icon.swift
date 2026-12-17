import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// 从仓库根目录执行 Tools/AppIcon/generate.sh，与 App 一起编译同一份图形。
@main
enum IconGenerator {
    static func main() throws {
        let assets = "PhotoDiary/Assets.xcassets"
        let icons = "\(assets)/AppIcon.appiconset"
        for (suffix, palette) in [("", MarkPalette.light), ("-dark", .dark), ("-tinted", .tinted)] {
            let data = try render(size: 1024, palette: palette, launch: false)
            try data.write(to: URL(filePath: "\(icons)/icon\(suffix).png"))
            if suffix.isEmpty {
                for path in ["PhotoDiaryWatch/Assets.xcassets/AppIcon.appiconset/icon.png", "docs/screenshots/icon.png"] {
                    try data.write(to: URL(filePath: path))
                }
            }
            guard suffix != "-tinted" else { continue }
            for scale in 1...3 {
                let path = "\(assets)/LaunchMark.imageset/mark\(suffix)@\(scale)x.png"
                try render(size: Int(DiarySeal.launchSize) * scale, palette: palette, launch: true)
                    .write(to: URL(filePath: path))
            }
        }
    }

    static func render(size: Int, palette: MarkPalette, launch: Bool) throws -> Data {
        let alpha: CGImageAlphaInfo = launch ? .premultipliedLast : .noneSkipLast
        let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                space: MarkPalette.space, bitmapInfo: alpha.rawValue)!
        context.translateBy(x: 0, y: CGFloat(size))
        context.scaleBy(x: 1, y: -1)
        if launch {
            context.setFillColor(MarkPalette.rgb(palette.vermilion))
            context.fillEllipse(in: CGRect(x: 0, y: 0, width: size, height: size))
        } else {
            DiarySeal.draw(in: context, size: CGFloat(size), palette: palette, icon: true)
        }
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}
