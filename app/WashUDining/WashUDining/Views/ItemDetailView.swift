import SwiftUI

struct ItemDetailView: View {
    @Environment(MenuStore.self) private var store
    var item: MenuItem

    static let rows: [(String, String, String)] = [
        ("fat", "Total fat", "g"), ("saturatedFat", "Saturated fat", "g"), ("transFat", "Trans fat", "g"),
        ("cholesterol", "Cholesterol", "mg"), ("sodium", "Sodium", "mg"), ("carbs", "Carbohydrates", "g"),
        ("fiber", "Fiber", "g"), ("sugar", "Sugars", "g"), ("addedSugar", "Added sugars", "g"),
        ("protein", "Protein", "g"), ("calcium", "Calcium", "mg"), ("iron", "Iron", "mg"),
        ("potassium", "Potassium", "mg"), ("vitaminD", "Vitamin D", "mcg"),
    ]

    var body: some View {
        let detail = store.catalog[item.id]
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).font(.title2.weight(.semibold))
                    if let d = detail?.description { Text(d).foregroundStyle(.secondary) }
                    HStack(spacing: 6) {
                        if let c = item.cal { Text("\(c) cal").font(.headline) }
                        if let p = item.portion { Text("· \(p)").foregroundStyle(.secondary) }
                    }
                    let tags = (item.tags ?? []).map(Self.tagName)
                    if !tags.isEmpty {
                        HStack(spacing: 4) { ForEach(tags, id: \.self) { TagPill(text: $0) } }
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Allergens") {
                if let a = item.allergens, !a.isEmpty {
                    Text("Contains " + a.map { $0.capitalized }.joined(separator: ", "))
                } else {
                    Text("No declared allergens").foregroundStyle(.secondary)
                }
            }
            if let n = detail?.nutrition, !n.isEmpty {
                Section("Nutrition") {
                    ForEach(Self.rows, id: \.0) { key, label, unit in
                        if let v = n[key] {
                            LabeledContent(label, value: "\(v.formatted(.number.precision(.fractionLength(0...1)))) \(unit)")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { StarButton(term: item.name) } }
    }

    static func tagName(_ t: String) -> String {
        switch t {
        case "plantBased": return "Plant-based"
        default: return t.prefix(1).uppercased() + t.dropFirst()
        }
    }
}
