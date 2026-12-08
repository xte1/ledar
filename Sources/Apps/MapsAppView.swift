import MapKit
import SwiftUI

struct MapsAppView: View {
    @State private var position: MapCameraPosition = .region(Self.start)
    @State private var region = Self.start
    @State private var dragStart: MKCoordinateRegion?
    @State private var query = ""
    @State private var place: MKMapItem?

    private static let start = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 33.3152, longitude: 44.3661),
        span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2))

    var body: some View {
        VStack(spacing: 6) {
            SpatialField("Search places", text: $query, onSubmit: search)

            Map(position: $position) {
                if let place {
                    Marker(item: place)
                }
            }
            .onMapCameraChange { context in
                region = context.region
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .handTarget(onDrag: { _, translation, frame in
                let base = dragStart ?? region
                dragStart = base
                let latitude = base.center.latitude
                    + base.span.latitudeDelta * Double(translation.height / max(1, frame.height))
                let longitude = base.center.longitude
                    - base.span.longitudeDelta * Double(translation.width / max(1, frame.width))
                position = .region(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: max(-80, min(80, latitude)), longitude: longitude),
                    span: base.span))
            }, onDragEnd: {
                dragStart = nil
            })

            HStack(spacing: 8) {
                PadButton(symbol: "plus.magnifyingglass") { zoom(0.5) }
                PadButton(symbol: "minus.magnifyingglass") { zoom(2) }
            }
            .frame(height: 40)
        }
        .padding(8)
    }

    private func zoom(_ factor: Double) {
        let span = MKCoordinateSpan(latitudeDelta: max(0.002, min(100, region.span.latitudeDelta * factor)),
                                    longitudeDelta: max(0.002, min(100, region.span.longitudeDelta * factor)))
        region.span = span
        position = .region(MKCoordinateRegion(center: region.center, span: span))
    }

    private func search() {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = region
        MKLocalSearch(request: request).start { response, _ in
            guard let item = response?.mapItems.first else { return }
            place = item
            position = .region(MKCoordinateRegion(center: item.placemark.coordinate,
                                                  span: MKCoordinateSpan(latitudeDelta: 0.02,
                                                                         longitudeDelta: 0.02)))
        }
    }
}
