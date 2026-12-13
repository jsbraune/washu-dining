import Foundation
import Observation

/// Diet includes and allergen excludes, persisted across launches.
@MainActor
@Observable
final class Filters {
    var diets: Set<DietTag> = [] { didSet { save() } }
    var excludedAllergens: Set<String> = [] { didSet { save() } }

    static let allergens = ["egg", "fish", "gluten", "milk", "mustard", "peanut",
                            "sesame", "shellfish", "soy", "sulphites", "tree nuts", "wheat"]

    init() {
        let d = UserDefaults.standard
        diets = Set((d.stringArray(forKey: "diets") ?? []).compactMap(DietTag.init(rawValue:)))
        excludedAllergens = Set(d.stringArray(forKey: "allergens") ?? [])
    }

    private func save() {
        UserDefaults.standard.set(diets.map(\.rawValue), forKey: "diets")
        UserDefaults.standard.set(Array(excludedAllergens), forKey: "allergens")
    }

    var isActive: Bool { !diets.isEmpty || !excludedAllergens.isEmpty }

    func allows(_ item: MenuItem) -> Bool {
        let tags = Set(item.tags ?? [])
        for d in diets {
            switch d {
            case .vegetarian: if !(tags.contains("vegetarian") || tags.contains("vegan")) { return false }
            case .vegan: if !tags.contains("vegan") { return false }
            case .halal: if !tags.contains("halal") { return false }
            }
        }
        let a = Set((item.allergens ?? []).map { normalizeAllergen($0) })
        return a.isDisjoint(with: excludedAllergens)
    }

    func apply(_ meal: Meal) -> [Station] {
        meal.stations.compactMap { s in
            let items = s.items.filter(allows)
            return items.isEmpty ? nil : Station(name: s.name, tags: s.tags, items: items)
        }
    }
}

/// Sodexo names vary ("Treenuts", "Tree Nuts", "Sulphite"); fold to one key.
func normalizeAllergen(_ s: String) -> String {
    let l = s.lowercased().replacingOccurrences(of: " ", with: "")
    switch l {
    case "treenuts", "treenut": return "tree nuts"
    case "sulphite", "sulphites", "sulfite", "sulfites": return "sulphites"
    case "eggs": return "egg"
    case "peanuts": return "peanut"
    case "soybean", "soybeans": return "soy"
    default: return s.lowercased()
    }
}
