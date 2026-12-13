import MapKit
import SwiftUI

/// Every hall, café and market as a pin: red when open, grey when closed.
struct NowMapView: View {
    @Environment(MenuStore.self) private var store
    var places: [Place]
    var open: (Place) -> Void

    @State private var selected: String?
    @State private var camera: MapCameraPosition = .automatic

    /// Halls last so they draw on top of cafés that share a building.
    private var ordered: [Place] { places.sorted { ($0.kind == "hall" ? 1 : 0) < ($1.kind == "hall" ? 1 : 0) } }

    /// Fit Danforth, the South 40 and the Village; West Campus is a pan away.
    private var campusRegion: MKCoordinateRegion {
        let pts = places.filter { $0.area != "West Campus" }.compactMap { p in p.lat.flatMap { la in p.lng.map { (la, $0) } } }
        let lats = pts.map(\.0), lngs = pts.map(\.1)
        guard let a = lats.min(), let b = lats.max(), let c = lngs.min(), let d = lngs.max() else {
            return MKCoordinateRegion(center: .init(latitude: 38.648, longitude: -90.309),
                                      span: .init(latitudeDelta: 0.012, longitudeDelta: 0.012))
        }
        return MKCoordinateRegion(center: .init(latitude: (a + b) / 2 - 0.0006, longitude: (c + d) / 2),
                                  span: .init(latitudeDelta: (b - a) * 1.9, longitudeDelta: (d - c) * 1.35))
    }

    var body: some View {
        Map(position: $camera, selection: $selected) {
            UserAnnotation()
            ForEach(ordered) { p in
                let isOpen = p.hours.status(at: store.now).isOpen
                Annotation(p.name, coordinate: CLLocationCoordinate2D(latitude: p.lat!, longitude: p.lng!)) {
                    Image(systemName: p.kind == "hall" ? "fork.knife" : (p.kind == "market" ? "basket.fill" : "cup.and.saucer.fill"))
                        .font(.system(size: p.kind == "hall" ? 15 : 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: p.kind == "hall" ? 34 : 28, height: p.kind == "hall" ? 34 : 28)
                        .background(isOpen ? Theme.red : Color.gray, in: Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .shadow(radius: 2, y: 1)
                }
                .tag(p.slug)
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapUserLocationButton(); MapCompass() }
        .tint(.blue)   // standard blue "you are here" dot, distinct from red pins
        .onAppear { camera = .region(campusRegion) }
        .safeAreaInset(edge: .bottom) {
            if let slug = selected, let p = places.first(where: { $0.slug == slug }) {
                PlaceCard(place: p) { open(p) }
                    .tint(Theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 84)   // clear the floating tab bar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: selected)
    }
}

private struct PlaceCard: View {
    @Environment(MenuStore.self) private var store
    var place: Place
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.name).font(.headline).foregroundStyle(.primary)
                    if let b = place.building { Text(b).font(.footnote).foregroundStyle(.secondary) }
                    WalkLabel(place: place)
                }
                Spacer(minLength: 8)
                StatusBadge(status: place.hours.status(at: store.now))
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}
