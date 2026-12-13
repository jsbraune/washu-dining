import Foundation

// Mirrors data/normalized/ as written by archiver/normalize.py.

struct DataIndex: Codable {
    struct Hall: Codable {
        var dates: [String]
        var noMenu: [String]?
    }
    var generatedAt: String?
    var lastSuccessfulFetch: String?
    var halls: [String: Hall]
    var cafes: [String]?
}

struct PlacesFile: Codable { var places: [Place] }

struct Place: Codable, Identifiable, Hashable {
    var slug: String
    var name: String
    var kind: String          // hall | station | cafe | market | vending | unmapped
    var area: String?
    var building: String?
    var description: String?
    var lat: Double?
    var lng: Double?
    var parent: String?
    var tags: [String]?
    var links: [String]?
    var hours: Hours
    var id: String { slug }

    static func == (a: Place, b: Place) -> Bool { a.slug == b.slug }
    func hash(into h: inout Hasher) { h.combine(slug) }
}

struct Hours: Codable {
    var weekly: [Block]
    var special: [Special]

    struct Block: Codable {
        var days: [Int]       // 1 = Monday ... 7 = Sunday
        var spans: [Span]
        var closed: Bool?
        var note: String?
    }
    struct Span: Codable {
        var open: Int         // minutes since midnight
        var close: Int        // may exceed 1440 (past midnight)
        var order: String?    // grubhub | inPerson | both
        var note: String?
    }
    struct Special: Codable {
        var from: String      // yyyy-MM-dd, inclusive
        var to: String
        var blocks: [Block]
    }
}

struct DayMenu: Codable {
    var date: String
    var hall: String
    var fetchedAt: String?
    var posted: Bool
    var meals: [Meal]
}

struct Meal: Codable, Identifiable {
    var name: String
    var stations: [Station]
    var id: String { name }
}

struct Station: Codable, Identifiable {
    var name: String
    var tags: [String]?
    var items: [MenuItem]
    var id: String { name }
}

struct MenuItem: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var cal: Int?
    var portion: String?
    var tags: [String]?
    var allergens: [String]?
}

struct ItemCatalog: Codable { var items: [String: ItemDetail] }

struct ItemDetail: Codable {
    var name: String
    var cal: Int?
    var description: String?
    var nutrition: [String: Double]
}

enum DietTag: String, CaseIterable, Identifiable {
    case vegetarian, vegan, halal
    var id: String { rawValue }
    var label: String {
        switch self {
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        case .halal: return "Halal"
        }
    }
}

/// Short labels for item tags shown in rows.
func tagLabel(_ tag: String) -> String? {
    switch tag {
    case "vegan": return "Vegan"
    case "vegetarian": return "Veg"
    case "halal": return "Halal"
    case "kosher": return "Kosher"
    default: return nil   // mindful / plantBased stay in the detail view
    }
}

// Hand-curated café menus (data/curated/cafes -> normalized/cafes).
struct CafeMenu: Codable {
    var slug: String
    var asOf: String?
    var source: String?
    var sourceNote: String?
    var sections: [CafeSection]
}

struct CafeSection: Codable, Identifiable {
    var name: String
    var note: String?
    var items: [CafeItem]
    var id: String { name }
}

struct CafeItem: Codable, Identifiable, Hashable {
    var name: String
    var description: String?
    var portion: String?
    var price: Double?
    var priceText: String?
    var cal: Double?
    var allergens: [String]?
    var mayContain: [String]?
    var allergensUnknown: Bool?
    var tags: [String]?
    var note: String?
    var nutrition: [String: Double]?
    var id: String { name + "|" + (portion ?? "") + "|" + (price.map { String($0) } ?? "") }

    var priceLabel: String? {
        if let priceText { return priceText }
        return price.map { String(format: "$%.2f", $0) }
    }
}
