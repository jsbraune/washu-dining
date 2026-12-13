import SwiftUI

/// "Where and when is X served" across every posted hall day.
struct SearchView: View {
    @Environment(MenuStore.self) private var store
    @State private var query = ""

    private struct Hit: Identifiable {
        var item: MenuItem
        var hall: String
        var date: String
        var meal: String
        var station: String
        var id: String { "\(hall)/\(date)/\(meal)/\(station)/\(item.id)" }
    }

    private var hits: [(String, [Hit])] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2 else { return [] }
        let today = Campus.isoDate(Date())
        var found: [Hit] = []
        for (key, day) in store.days where day.date >= today {
            for meal in day.meals { for st in meal.stations { for it in st.items where it.name.lowercased().contains(q) {
                found.append(Hit(item: it, hall: String(key.split(separator: "/")[0]), date: day.date,
                                 meal: meal.name, station: st.name))
            } } }
        }
        let grouped = Dictionary(grouping: found) { $0.item.name }
        return grouped.map { ($0.key, $0.value.sorted { ($0.date, $0.hall) < ($1.date, $1.hall) }) }
            .sorted { $0.1.first!.date < $1.1.first!.date }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.count < 2 {
                    Section { Text("Search the next two weeks of hall menus.").foregroundStyle(.secondary) }
                } else if hits.isEmpty {
                    Section { Text("Not on any upcoming menu.").foregroundStyle(.secondary) }
                }
                ForEach(hits, id: \.0) { name, list in
                    Section(name) {
                        ForEach(list.prefix(8)) { h in
                            NavigationLink(value: h.item) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(dayLabel(h.date)) · \(h.meal)")
                                    Text("\(store.place(h.hall)?.name ?? h.hall) · \(h.station)")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Search")
            .navigationDestination(for: MenuItem.self) { ItemDetailView(item: $0) }
            .searchable(text: $query, prompt: "Pancakes, tikka masala…")
            .task { await store.loadEverything() }
        }
    }

    private func dayLabel(_ iso: String) -> String {
        if iso == Campus.isoDate(Date()) { return "Today" }
        guard let d = Campus.date(fromISO: iso) else { return iso }
        let f = DateFormatter(); f.timeZone = Campus.tz; f.dateFormat = "EEE, MMM d"
        return f.string(from: d)
    }
}
