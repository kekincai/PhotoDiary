import CoreLocation
import MapKit

/// 坐标 → 地名、当地时区和邮编，一次查齐。查不到返回 nil。地名用哪种语言由调用方给（DiaryStore 的 placeLanguage），只有这一个来源。
typealias FoundPlace = (name: String?, timeZone: String?, postal: PostalCode)

protocol PlaceNaming {
    func place(for coordinate: CLLocationCoordinate2D, language: String) async -> FoundPlace?
}

/// 照片自带位置 → 城市名（如“横滨”）、当地时区、邮编。
final class PlaceNamer: PlaceNaming {
    func place(for coordinate: CLLocationCoordinate2D, language: String) async -> FoundPlace? {
        guard let here = await look(coordinate, language) else { return nil }
        guard here.postal.code.isEmpty else { return (here.city, here.timeZone, here.postal) }
        // 拍的那一点没有邮编（山里、水边、公园）：往四周找最近的一处有邮编的地方。
        // 五公里以内的直接用；再远只认同一个市的，免得写成隔壁市的邮编。
        let near4 = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)], diagonal = [(0.7, 0.7), (0.7, -0.7), (-0.7, -0.7), (-0.7, 0.7)]
        // 先问这个市本身在哪（市中心总有邮编）：山里拍的照片离市区几十公里，一圈圈找太慢。
        if let city = here.city, let request = MKGeocodingRequest(addressString: city) {
            request.preferredLocale = Locale(identifier: language)
            request.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 150_000, longitudinalMeters: 150_000)
            let spot = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            if let found = try? await request.mapItems.first, found.location.distance(from: spot) < 80_000,
               let centre = await look(found.location.coordinate, language), !centre.postal.code.isEmpty,
               centre.postal.country == here.postal.country, centre.city == here.city {
                return (here.city, here.timeZone, centre.postal)
            }
        }
        for km in [2.0, 5.0, 10.0, 15.0, 20.0, 28.0, 35.0] {
            for (dx, dy) in km < 10 ? near4 : near4 + diagonal {
                let latitude = coordinate.latitude + dy * km / 111.0
                let longitude = coordinate.longitude + dx * km / (111.0 * max(cos(coordinate.latitude * .pi / 180), 0.2))
                try? await Task.sleep(for: .milliseconds(350))
                guard let near = await look(CLLocationCoordinate2D(latitude: latitude, longitude: longitude), language),
                      !near.postal.code.isEmpty, near.postal.country == here.postal.country, km <= 5 || near.city == here.city else { continue }
                return (here.city, here.timeZone, near.postal)
            }
        }
        return (here.city, here.timeZone, here.postal)
    }

    private func look(_ coordinate: CLLocationCoordinate2D, _ language: String) async -> (city: String?, timeZone: String?, postal: PostalCode)? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        request.preferredLocale = Locale(identifier: language)
        guard let item = try? await request.mapItems.first else { return nil }
        let reps = item.addressRepresentations
        let postal: any PostalReading = PlacemarkPostal()
        return (reps?.cityName ?? reps?.cityWithContext ?? item.name, item.timeZone?.identifier, postal.postal(of: item))
    }
}

/// 邮编只能从 `placemark` 取：新的地址接口（`address`、`addressRepresentations`）里没有单独的邮编，只有拼好的整行地址。
/// `placemark` 在 iOS 26 标了弃用，值照样有。弃用的调用收在这一个标了弃用的方法里，经协议去调，
/// 别处不再报这条警告；系统哪天给出取邮编的新接口，只改这里。
private protocol PostalReading {
    func postal(of item: MKMapItem) -> PostalCode
}

private struct PlacemarkPostal: PostalReading {
    @available(iOS, deprecated: 26.0)
    func postal(of item: MKMapItem) -> PostalCode {
        let mark = item.placemark
        return PostalCode(country: mark.isoCountryCode, code: mark.postalCode)
    }
}
