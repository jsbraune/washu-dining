import SwiftUI

/// Everything open now, grouped by campus area.
struct NowView: View {
    @Environment(MenuStore.self) private var store
    @Environment(LocationModel.self) private var location
    @Binding var tab: String
    @State private var showMap = false
    @State private var path: [Place] = []

    private let areas = ["South 40", "Danforth", "The Village", "West Campus"]

    private var title: String {
        let f = DateFormatter()
        f.timeZone = Campus.tz
        f.dateFormat = "EEE"
        return "\(f.string(from: store.now)) · \(store.mealName)"
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                BrandHeader(title: title) {
                    Button { withAnimation { showMap.toggle() } } label: {
                        Image(systemName: showMap ? "list.bullet" : "map")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 36)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(showMap ? "Show list" : "Show map")
                }
                if showMap, case .ready = store.state {
                    NowMapView(places: mapPlaces, open: open)
                } else {
                    content
                }
            }
            .onAppear { location.start() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Place.self) { PlaceDetailView(place: $0) }
        }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .loading:
            ProgressView().frame(maxHeight: .infinity)
        case .failed(let msg):
            ContentUnavailableView(msg, systemImage: "wifi.slash",
                                   description: Text("Pull to retry."))
                .refreshable { await store.loadAll() }
        case .ready:
            List {
                StaleBanner()
                if location.denied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Label("Turn on location to see walking times", systemImage: "location.slash")
                            .font(.footnote)
                            .foregroundStyle(Theme.accent)
                    }
                }
                ForEach(areas, id: \.self) { area in
                    let rows = places(in: area)
                    if !rows.isEmpty {
                        Section(area) {
                            ForEach(rows) { p in row(p) }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await store.loadAll() }
        }
    }

    /// Halls first, then open places, then the rest; stations and vending stay out.
    private func places(in area: String) -> [Place] {
        let shown = store.places.filter {
            $0.area == area && ["hall", "cafe", "market"].contains($0.kind) && $0.parent == nil
        }
        return shown.sorted { a, b in
            let ka = (a.kind == "hall" ? 0 : 1, a.hours.status(at: store.now).isOpen ? 0 : 1, location.meters(to: a) ?? 0, a.name)
            let kb = (b.kind == "hall" ? 0 : 1, b.hours.status(at: store.now).isOpen ? 0 : 1, location.meters(to: b) ?? 0, b.name)
            return ka < kb
        }
    }

    private var mapPlaces: [Place] {
        store.places.filter { ["hall", "cafe", "market"].contains($0.kind) && $0.parent == nil && $0.lat != nil }
    }

    /// Halls open in the Halls tab; everything else pushes its detail page.
    private func open(_ p: Place) {
        if p.kind == "hall" {
            store.selectedHall = p.slug
            store.selectedDate = Campus.isoDate(Date())
            tab = "halls"
        } else {
            path.append(p)
        }
    }

    @ViewBuilder private func row(_ p: Place) -> some View {
        let status = p.hours.status(at: store.now)
        if p.kind == "hall" {
            Button {
                store.selectedHall = p.slug
                store.selectedDate = Campus.isoDate(Date())
                tab = "halls"
            } label: {
                HStack(spacing: 12) {
                    rowBody(p, subtitle: hallSubtitle(p), status: status)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: p) {
                rowBody(p, subtitle: p.building ?? "", status: status)
            }
        }
    }

    private func rowBody(_ p: Place, subtitle: String, status: OpenStatus) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).font(.body.weight(.semibold)).foregroundStyle(.primary)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                WalkLabel(place: p)
            }
            Spacer(minLength: 8)
            StatusBadge(status: status)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }

    private func hallSubtitle(_ p: Place) -> String {
        let day = store.day(p.slug, Campus.isoDate(store.now))
        guard let meal = store.currentMeal(day, at: store.now) else {
            // Weekend DUC: "Cafe Bergson only" says more than "no menu".
            let m = Campus.minuteOfDay(store.now)
            if let note = p.hours.spans(for: store.now).first(where: { $0.open <= m && m < $0.close })?.note {
                return note
            }
            return day == nil ? "" : "No menu posted"
        }
        return "\(meal.name) · " + meal.stations.map(\.name).joined(separator: ", ")
    }
}
