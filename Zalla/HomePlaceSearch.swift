import CoreLocation
import Foundation
import MapKit

/// One city match from Apple Maps or the geocoder. Kept on device.
struct HomePlaceHit: Identifiable, Equatable {
    var id: String { "\(name)|\(latitude)|\(longitude)" }
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double
    var timeZoneID: String?
}

/// City search that stays on device. Apple Maps first, then the system geocoder.
enum HomePlaceSearch {
    static func cities(matching query: String) async -> [HomePlaceHit] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        var hits = await mapKitHits(text)
        if hits.isEmpty {
            hits = await geocoderHits(text)
        }
        return uniqued(hits)
    }

    private static func mapKitHits(_ query: String) async -> [HomePlaceHit] {
        var collected: [HomePlaceHit] = []
        for types in [MKLocalSearch.ResultType.address, MKLocalSearch.ResultType.pointOfInterest] {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.resultTypes = types
            guard let response = try? await MKLocalSearch(request: request).start() else { continue }
            for item in response.mapItems.prefix(6) {
                if let hit = hit(from: item) {
                    collected.append(hit)
                }
            }
            if collected.count >= 5 { break }
        }
        return collected
    }

    private static func geocoderHits(_ query: String) async -> [HomePlaceHit] {
        let geocoder = CLGeocoder()
        guard let marks = try? await geocoder.geocodeAddressString(query) else { return [] }
        return marks.prefix(5).compactMap { mark in
            guard let location = mark.location, CLLocationCoordinate2DIsValid(location.coordinate) else { return nil }
            let name = mark.locality ?? mark.name ?? query
            let subtitle = [mark.administrativeArea, mark.country].compactMap { $0 }.joined(separator: ", ")
            return HomePlaceHit(
                name: name,
                subtitle: subtitle,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                timeZoneID: mark.timeZone?.identifier
            )
        }
    }

    private static func hit(from item: MKMapItem) -> HomePlaceHit? {
        let coordinate = item.placemark.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        let name = item.placemark.locality ?? item.name ?? item.placemark.title ?? "City"
        let subtitle = [item.placemark.administrativeArea, item.placemark.country]
            .compactMap { $0 }
            .joined(separator: ", ")
        return HomePlaceHit(
            name: name,
            subtitle: subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            timeZoneID: item.timeZone?.identifier ?? item.placemark.timeZone?.identifier
        )
    }

    private static func uniqued(_ hits: [HomePlaceHit]) -> [HomePlaceHit] {
        var seen = Set<String>()
        var result: [HomePlaceHit] = []
        for hit in hits {
            let key = hit.name.lowercased() + "|" + String(format: "%.2f,%.2f", hit.latitude, hit.longitude)
            if seen.insert(key).inserted {
                result.append(hit)
            }
            if result.count == 6 { break }
        }
        return result
    }
}
