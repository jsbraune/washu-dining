import SwiftUI

struct CafesView: View {
    @Environment(MenuStore.self) private var store
    private let areas = ["Danforth", "South 40", "The Village", "West Campus", "Various"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BrandHeader(title: "Cafés and markets", trailing: "Cafés")
                List {
                    ForEach(areas, id: \.self) { area in
                        let rows = store.places
                            .filter { $0.area == area && ["cafe", "market", "vending"].contains($0.kind) }
                            .sorted { ($0.hours.status(at: store.now).isOpen ? 0 : 1, $0.name)
                                    < ($1.hours.status(at: store.now).isOpen ? 0 : 1, $1.name) }
                        if !rows.isEmpty {
                            Section(area) {
                                ForEach(rows) { p in
                                    NavigationLink(value: p) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(p.name).font(.body.weight(.semibold))
                                                if let b = p.building { Text(b).font(.footnote).foregroundStyle(.secondary) }
                                                WalkLabel(place: p)
                                            }
                                            Spacer(minLength: 8)
                                            StatusBadge(status: p.hours.status(at: store.now))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Place.self) { PlaceDetailView(place: $0) }
        }
    }
}

struct PlaceDetailView: View {
    @Environment(MenuStore.self) private var store
    var place: Place

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(place.name).font(.title2.weight(.semibold))
                        Spacer()
                        StatusBadge(status: place.hours.status(at: store.now))
                    }
                    HStack(spacing: 10) {
                        if let b = place.building { Text(b).foregroundStyle(.secondary) }
                        WalkLabel(place: place)
                    }
                    if let d = place.description { ExpandableText(markdown: d).padding(.top, 4) }
                }
                .padding(.vertical, 4)
            }
            Section("This week") {
                ForEach(0..<7, id: \.self) { offset in
                    let day = Campus.calendar.date(byAdding: .day, value: offset, to: store.now) ?? store.now
                    LabeledContent(dayLabel(day, offset), value: hoursText(day))
                }
            }
            if let menu = store.cafeMenus[place.slug] {
                ForEach(menu.sections) { sec in
                    Section {
                        ForEach(sec.items) { item in
                            NavigationLink(value: item) { CafeItemRow(item: item) }
                        }
                    } header: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(sec.name)
                            if let n = sec.note { Text(n).textCase(nil).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                if let note = menu.sourceNote {
                    Section {
                        Text(note + (menu.asOf.map { " Checked \($0)." } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                            .listRowBackground(Color.clear)
                    }
                }
            }
            if let links = place.links, !links.isEmpty {
                Section(store.cafeMenus[place.slug] == nil ? "Menu" : "Source") {
                    ForEach(links, id: \.self) { s in
                        if let url = URL(string: s) {
                            Link(destination: url) {
                                Label(linkName(s), systemImage: "doc.text")
                            }
                        }
                    }
                }
            }
            let stations = store.places.filter { $0.parent == place.slug }
            if !stations.isEmpty {
                Section("Inside") {
                    ForEach(stations) { s in
                        LabeledContent(s.name) { StatusBadge(status: s.hours.status(at: store.now)) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: CafeItem.self) { CafeItemDetailView(item: $0) }
        .task { await store.loadCafe(place.slug) }
    }

    private func dayLabel(_ d: Date, _ offset: Int) -> String {
        if offset == 0 { return "Today" }
        let f = DateFormatter(); f.timeZone = Campus.tz; f.dateFormat = "EEE, MMM d"
        return f.string(from: d)
    }

    private func hoursText(_ d: Date) -> String {
        let block = place.hours.block(for: d)
        let spans = place.hours.spans(for: d)
        if spans.isEmpty { return block?.note ?? "Closed" }
        if spans.count == 1, spans[0].open == 0, spans[0].close == 1440 { return "Open 24 hours" }
        return spans.map { "\(clock($0.open))–\(clock($0.close))" }.joined(separator: ", ")
    }

    private func linkName(_ s: String) -> String {
        let file = (URL(string: s)?.lastPathComponent.removingPercentEncoding ?? s)
            .replacingOccurrences(of: #"_tcm\d+-\d+"#, with: "", options: .regularExpression)
        let lower = file.lowercased()
        if lower.contains("allerg") { return "Allergen info" }
        if lower.contains("nutrition") { return "Nutrition info" }
        if lower.contains("lunch") { return "Lunch menu" }
        if lower.contains("dinner") { return "Dinner menu" }
        return "Menu"
    }
}

struct CafeItemRow: View {
    var item: CafeItem

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                if let sub = item.description ?? item.portion {
                    Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                let tags = (item.tags ?? []).compactMap(tagLabel)
                if !tags.isEmpty {
                    HStack(spacing: 4) { ForEach(tags, id: \.self) { TagPill(text: $0) } }
                }
            }
            Spacer(minLength: 4)
            if let p = item.priceLabel {
                Text(p).font(.footnote.weight(.medium)).monospacedDigit()
            }
        }
    }
}

struct CafeItemDetailView: View {
    var item: CafeItem

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).font(.title2.weight(.semibold))
                    if let d = item.description { Text(d).foregroundStyle(.secondary) }
                    HStack(spacing: 6) {
                        if let p = item.priceLabel { Text(p).font(.headline) }
                        if let c = item.cal { Text("\(Int(c.rounded())) cal").font(.headline) }
                        if let p = item.portion { Text("· \(p)").foregroundStyle(.secondary) }
                    }
                    let tags = (item.tags ?? []).map(ItemDetailView.tagName)
                    if !tags.isEmpty { HStack(spacing: 4) { ForEach(tags, id: \.self) { TagPill(text: $0) } } }
                    if let n = item.note { Text(n).font(.footnote).foregroundStyle(.secondary) }
                }
                .padding(.vertical, 4)
            }
            Section("Allergens") {
                if item.allergensUnknown == true || item.allergens == nil {
                    Text("Allergens not listed").foregroundStyle(.secondary)
                } else if let a = item.allergens, !a.isEmpty {
                    Text("Contains " + a.map { $0.capitalized }.joined(separator: ", "))
                } else {
                    Text("No declared allergens").foregroundStyle(.secondary)
                }
                if let m = item.mayContain, !m.isEmpty {
                    Text("May contain " + m.map { $0.capitalized }.joined(separator: ", "))
                        .foregroundStyle(.secondary)
                }
            }
            if let n = item.nutrition, !n.isEmpty {
                Section("Nutrition") {
                    ForEach(ItemDetailView.rows, id: \.0) { key, label, unit in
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
}

/// Sodexo descriptions are Markdown (with links) and can run long.
struct ExpandableText: View {
    var markdown: String
    @State private var expanded = false

    var body: some View {
        let text = (try? AttributedString(markdown: markdown,
                                          options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .font(.callout)
                .lineLimit(expanded ? nil : 4)
            if !expanded && markdown.count > 220 {
                Button("More") { withAnimation { expanded = true } }
                    .font(.callout.weight(.medium))
                    .buttonStyle(.borderless)
            }
        }
    }
}
