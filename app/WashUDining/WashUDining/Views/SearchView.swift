import SwiftUI

/// Empty box: "My foods" with when and where each is next served.
/// Typing: hall menus (next two weeks) and café menus; commas search several dishes.
struct SearchView: View {
    @Environment(MenuStore.self) private var store
    @Environment(Favorites.self) private var favorites
    @State private var query = ""

    private var terms: [String] {
        query.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count >= 2 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BrandHeader(title: terms.isEmpty ? "My foods" : "Search")
                List {
                    if terms.isEmpty { myFoods } else { results }
                }
                .listStyle(.insetGrouped)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: FoodHit.self) { hit in
                switch hit.kind {
                case .hall(let item, _, _, _, _): ItemDetailView(item: item)
                case .cafe(let item): CafeItemDetailView(item: item)
                case .place:
                    if let p = store.place(hit.place) { PlaceDetailView(place: p) }
                }
            }
            .navigationDestination(for: String.self) { TermResultsView(term: $0) }
            .searchable(text: $query, prompt: "Dishes, separated by commas")
            .task { await store.loadSearchData() }
        }
    }

    // MARK: empty box

    @ViewBuilder private var myFoods: some View {
        if favorites.terms.isEmpty {
            Section {
                Text("Save dishes you like to see when they're next on a menu.")
                Text("Search for a dish, then tap the star.").foregroundStyle(.secondary)
            }
            Section("Try") {
                ForEach(["Pancakes", "Pizza", "Sushi", "Tacos", "Boba"], id: \.self) { s in
                    Button(s) { query = s }.foregroundStyle(Theme.accent)
                }
            }
        } else {
            Section {
                ForEach(favorites.terms, id: \.self) { term in
                    NavigationLink(value: term) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(term.capitalized)
                            Text(nextSummary(term)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                .onDelete { favorites.remove(at: $0) }
            } footer: {
                Text("Swipe left to remove.")
            }
        }
    }

    private func nextSummary(_ term: String) -> String {
        let hits = store.hits(for: term)
        if let h = hits.first(where: { if case .hall = $0.kind { return true } else { return false } }) {
            return HitRow.whereText(h, store: store)
        }
        if let c = hits.first {
            return "At \(store.place(c.place)?.name ?? c.place)"
        }
        return "Not on upcoming menus"
    }

    // MARK: typing

    @ViewBuilder private var results: some View {
        ForEach(terms, id: \.self) { term in
            let hits = store.hits(for: term)
            Section {
                if hits.isEmpty {
                    Text("Not on upcoming menus").foregroundStyle(.secondary)
                }
                ForEach(hits.prefix(8)) { h in
                    NavigationLink(value: h) { HitRow(hit: h) }
                }
                if hits.count > 8 {
                    NavigationLink(value: term) { Text("All \(hits.count)").foregroundStyle(Theme.accent) }
                }
            } header: {
                HStack {
                    Text(term)
                    Spacer()
                    StarButton(term: term)
                }
            }
        }
        Section {
            Text("Hall menus for the next two weeks, plus café menus.")
                .font(.caption).foregroundStyle(.secondary)
                .listRowBackground(Color.clear)
        }
    }
}

/// Every upcoming serving of one saved dish.
struct TermResultsView: View {
    @Environment(MenuStore.self) private var store
    var term: String

    var body: some View {
        let hits = store.hits(for: term)
        List {
            if hits.isEmpty { Text("Not on upcoming menus").foregroundStyle(.secondary) }
            ForEach(hits) { h in NavigationLink(value: h) { HitRow(hit: h) } }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(term.capitalized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { StarButton(term: term) } }
    }
}

struct HitRow: View {
    @Environment(MenuStore.self) private var store
    var hit: FoodHit

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hit.name)
            Text(Self.whereText(hit, store: store)).font(.footnote).foregroundStyle(.secondary)
        }
    }

    /// "Tomorrow · Breakfast · Bear's Den" or "Corner 17 · $6.25".
    static func whereText(_ h: FoodHit, store: MenuStore) -> String {
        let place = store.place(h.place)?.name ?? h.place
        switch h.kind {
        case .hall(_, let date, let meal, _, _):
            return "\(dayLabel(date)) · \(meal) · \(place)"
        case .cafe(let item):
            return [place, item.priceLabel].compactMap { $0 }.joined(separator: " · ")
        case .place(let blurb):
            return blurb
        }
    }

    static func dayLabel(_ iso: String) -> String {
        let today = Campus.isoDate(Date())
        if iso == today { return "Today" }
        if let t = Campus.calendar.date(byAdding: .day, value: 1, to: Date()), iso == Campus.isoDate(t) { return "Tomorrow" }
        guard let d = Campus.date(fromISO: iso) else { return iso }
        let f = DateFormatter(); f.timeZone = Campus.tz; f.dateFormat = "EEE, MMM d"
        return f.string(from: d)
    }
}

/// Saves or removes a dish from My foods.
struct StarButton: View {
    @Environment(Favorites.self) private var favorites
    var term: String

    var body: some View {
        let on = favorites.contains(term)
        Button { favorites.toggle(term) } label: {
            Image(systemName: on ? "star.fill" : "star")
                .foregroundStyle(on ? Color.yellow : Theme.accent)
                .font(.body)
                .frame(minWidth: 32, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Remove from My foods" : "Add to My foods")
    }
}
