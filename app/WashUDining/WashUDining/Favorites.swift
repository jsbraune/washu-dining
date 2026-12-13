import Foundation
import Observation

/// "My foods": words or dish names to watch for, e.g. "pancakes", "boba".
/// A favorite matches any menu item whose name contains it.
@MainActor
@Observable
final class Favorites {
    private(set) var terms: [String] = UserDefaults.standard.stringArray(forKey: "myFoods") ?? []

    func contains(_ term: String) -> Bool { terms.contains { $0.caseInsensitiveCompare(term) == .orderedSame } }

    func toggle(_ term: String) {
        let t = term.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        if contains(t) { terms.removeAll { $0.caseInsensitiveCompare(t) == .orderedSame } }
        else { terms.insert(t, at: 0) }
        UserDefaults.standard.set(terms, forKey: "myFoods")
    }

    func remove(at offsets: IndexSet) {
        terms.remove(atOffsets: offsets)
        UserDefaults.standard.set(terms, forKey: "myFoods")
    }
}

/// One place a dish shows up: a hall serving on a date, or a café menu line.
struct FoodHit: Identifiable, Hashable {
    enum Kind: Hashable { case hall(item: MenuItem, date: String, meal: String, mealIndex: Int, station: String)
                          case cafe(item: CafeItem)
                          case place(blurb: String) }   // named only in a café's description
    var kind: Kind
    var place: String          // place slug
    var name: String
    var id: String {
        switch kind {
        case .hall(_, let d, let m, _, let s): return "h/\(place)/\(d)/\(m)/\(s)/\(name)"
        case .cafe(let i): return "c/\(place)/\(i.id)"
        case .place: return "p/\(place)"
        }
    }
    var sortKey: (String, Int, String) {
        switch kind {
        case .hall(_, let d, _, let mi, _): return (d, mi, place)
        case .cafe: return ("~", 0, place)    // cafés after dated hall servings
        case .place: return ("~~", 0, place)
        }
    }
}

extension MenuStore {
    /// Upcoming hall servings and café menu lines whose name contains `term`.
    func hits(for term: String) -> [FoodHit] {
        let q = term.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2 else { return [] }
        let today = Campus.isoDate(Date())
        var out: [FoodHit] = []
        for (key, day) in days where day.date >= today && day.posted {
            let hall = String(key.split(separator: "/")[0])
            for (mi, meal) in day.meals.enumerated() {
                for st in meal.stations {
                    for it in st.items where it.name.lowercased().contains(q) {
                        out.append(FoodHit(kind: .hall(item: it, date: day.date, meal: meal.name, mealIndex: mi, station: st.name),
                                           place: hall, name: it.name))
                    }
                }
            }
        }
        for (slug, menu) in cafeMenus {
            for sec in menu.sections {
                for it in sec.items where it.name.lowercased().contains(q) {
                    out.append(FoodHit(kind: .cafe(item: it), place: slug, name: it.name))
                }
            }
        }
        // Cafés whose menu lacks the dish but whose description names it (boba at Corner 17).
        let listed = Set(out.map(\.place))
        for p in places where ["cafe", "market"].contains(p.kind) && !listed.contains(p.slug) {
            if let d = p.description, d.lowercased().contains(q) {
                out.append(FoodHit(kind: .place(blurb: d), place: p.slug, name: p.name))
            }
        }
        return out.sorted { $0.sortKey < $1.sortKey }
    }

    /// Hall days plus every curated café menu, for search.
    func loadSearchData() async {
        await loadEverything()
        for slug in index?.cafes ?? [] { await loadCafe(slug) }
    }
}
