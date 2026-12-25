import MapKit
import _MapKit_SwiftUI
import SwiftUI

extension View {
    /// 地图底图：低饱和、没有兴趣点和路况，系统的指南针、比例尺都不要。地图里再铺一层 `MapPaper`。
    /// 左下角 Apple 地图的标志和法律链接是系统画的，要留着。
    func diaryMapStyle() -> some View {
        mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
            .mapControls {}
            .background(Color.canvas)
    }
}

/// 铺在地图上的一层纸色：盖住陆地、水和路，地名和标注在它上面，照样清楚。
/// 不用 SwiftUI 的 multiply 叠色：那样标注上的照片也会跟着发黄。协议写全名，因为地图视图也叫 MapContent。
struct MapPaper: _MapKit_SwiftUI.MapContent {
    var body: some _MapKit_SwiftUI.MapContent {
        MapPolygon(points: Self.corners)
            .foregroundStyle(Self.tint)
            .mapOverlayLevel(level: .aboveRoads)
    }

    /// 浅色是旧地图的纸色，海退成淡青；深色是一层藏青，绿地压暗，海岸线还看得见。
    private static let tint = Color(UIColor { @Sendable trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.05, green: 0.10, blue: 0.19, alpha: 0.45)
            : UIColor(red: 0.955, green: 0.91, blue: 0.825, alpha: 0.6)
    })

    private static let corners: [MKMapPoint] = {
        let world = MKMapRect.world
        return [MKMapPoint(x: world.minX, y: world.minY), MKMapPoint(x: world.maxX, y: world.minY),
                MKMapPoint(x: world.maxX, y: world.maxY), MKMapPoint(x: world.minX, y: world.maxY)]
    }()
}

/// 地图上的圆按钮：回到全部标注。纸色的圆，和小票同一档投影。
struct MapHomeButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image("glyph.empty.photo")
                .font(.body.weight(.medium))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
                .background { Circle().fill(Color.paperCard.shadow(.drop(color: .black.opacity(0.22), radius: 3, y: 1.5))) }
                .overlay { Circle().strokeBorder(Color.rim, lineWidth: 0.5) }
                .contentShape(.circle)
        }
        .buttonStyle(.press)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("显示全部地点")
        .padding(Metrics.page)
    }
}
