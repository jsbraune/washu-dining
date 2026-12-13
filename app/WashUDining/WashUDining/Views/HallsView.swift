import SwiftUI

struct HallsView: View {
    @Environment(MenuStore.self) private var store
    @Environment(Filters.self) private var filters
    @State private var mealName: String?
    @State private var showFilters = false

    private let shortNames = ["bears-den": "Bear's Den", "village-house-dining": "Village", "duc-dining": "DUC"]

    private var day: DayMenu? { store.day(store.selectedHall, store.selectedDate) }

    private var headerTitle: String {
        guard let d = Campus.date(fromISO: store.selectedDate) else { return "Menus" }
        let f = DateFormatter(); f.timeZone = Campus.tz; f.dateFormat = "EEE, MMM d"
        return f.string(from: d)
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            VStack(spacing: 0) {
                BrandHeader(title: headerTitle, trailing: "Halls")
                VStack(spacing: 10) {
                    Picker("Hall", selection: $store.selectedHall) {
                        ForEach(MenuStore.halls, id: \.self) { Text(shortNames[$0] ?? $0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DateStrip(dates: store.pickerDates, selection: $store.selectedDate)
                    mealControls
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 6)
                .background(Color(.systemGroupedBackground))
                menu
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: MenuItem.self) { ItemDetailView(item: $0) }
            .sheet(isPresented: $showFilters) { FiltersView() }
            .task(id: "\(store.selectedHall)/\(store.selectedDate)") {
                await store.loadDay(hall: store.selectedHall, date: store.selectedDate)
                if let meals = day?.meals, !(meals.contains { $0.name == mealName }) {
                    mealName = (store.selectedDate == Campus.isoDate(Date())
                                ? store.currentMeal(day) : meals.first)?.name
                }
            }
        }
    }

    /// Meal picker with a small filter button; shown only when a menu is posted.
    @ViewBuilder private var mealControls: some View {
        if let day, day.posted {
            let meal = day.meals.first { $0.name == mealName } ?? day.meals[0]
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    MealPicker(meals: day.meals.map(\.name),
                               windows: store.mealWindows(hall: store.selectedHall,
                                                          date: Campus.date(fromISO: store.selectedDate) ?? Date()),
                               selection: Binding(get: { meal.name }, set: { mealName = $0 }))
                    FilterButton(show: $showFilters)
                }
                FilterSummary()
            }
        }
    }

    @ViewBuilder private var menu: some View {
        if let day, day.posted {
            let meal = day.meals.first { $0.name == mealName } ?? day.meals[0]
            List {
                let stations = filters.apply(meal)
                if stations.isEmpty {
                    Section { Text("Nothing matches your filters.").foregroundStyle(.secondary) }
                }
                ForEach(stations) { st in
                    Section {
                        ForEach(st.items) { item in
                            NavigationLink(value: item) { ItemRow(item: item) }
                        }
                    } header: {
                        HStack(spacing: 6) {
                            Text(st.name)
                            if st.tags?.contains("halal") == true { TagPill(text: "Halal") }
                        }
                    }
                }
                Section {
                    Text("Allergen info is what Sodexo declares. Anything may contain or contact major allergens.")
                        .font(.caption).foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .contentMargins(.top, 4, for: .scrollContent)
        } else {
            let hall = store.place(store.selectedHall)
            let open = hall.map { !$0.hours.spans(for: Campus.date(fromISO: store.selectedDate) ?? Date()).isEmpty } ?? false
            ContentUnavailableView {
                Label("No menu posted", systemImage: "menucard")
            } description: {
                Text(day == nil && store.index?.halls[store.selectedHall]?.noMenu?.contains(store.selectedDate) != true
                     ? "Sodexo hasn't published this day yet."
                     : (open ? "Open, but no menu is posted for this day." : "Closed this day."))
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct DateStrip: View {
    var dates: [String]
    @Binding var selection: String

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(dates, id: \.self) { iso in
                        let d = Campus.date(fromISO: iso) ?? Date()
                        let on = iso == selection
                        Button { selection = iso } label: {
                            VStack(spacing: 2) {
                                Text(fmt(d, "EEE")).font(.caption2.weight(.medium))
                                Text(fmt(d, "d")).font(.callout.weight(.semibold))
                            }
                            .frame(width: 44, height: 48)
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .background(on ? Theme.red : Color(.secondarySystemFill),
                                        in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .id(iso)
                    }
                }
            }
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { _, s in withAnimation { proxy.scrollTo(s, anchor: .center) } }
        }
    }

    private func fmt(_ d: Date, _ f: String) -> String {
        let df = DateFormatter(); df.timeZone = Campus.tz; df.dateFormat = f
        return df.string(from: d)
    }
}

/// Segmented-style meal picker with each meal's hours in small type.
struct MealPicker: View {
    var meals: [String]
    var windows: [String: (Int, Int)]
    @Binding var selection: String
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(meals, id: \.self) { m in
                let on = m == selection
                Button { withAnimation(.snappy(duration: 0.25)) { selection = m } } label: {
                    VStack(spacing: 1) {
                        Text(m).font(.subheadline.weight(on ? .semibold : .regular))
                        if let w = windows[m.lowercased()] {
                            Text(compactRange(w.0, w.1)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .contentShape(Rectangle())
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 9)
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))
    }
}

struct FilterButton: View {
    @Environment(Filters.self) private var filters
    @Binding var show: Bool

    var body: some View {
        Button { show = true } label: {
            Image(systemName: filters.isActive
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .font(.title2)
                .foregroundStyle(filters.isActive ? Theme.accent : Color.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .zIndex(1)  // the segmented picker's touch margin otherwise swallows taps here
        .accessibilityLabel(filters.isActive ? "Filters on" : "Filters")
    }
}

/// One quiet line, only when something is filtered: "Vegan · hiding milk, egg  Clear".
struct FilterSummary: View {
    @Environment(Filters.self) private var filters

    var body: some View {
        if filters.isActive {
            HStack(spacing: 6) {
                Text(summary).foregroundStyle(.secondary).lineLimit(1)
                Button("Clear") {
                    filters.diets = []
                    filters.excludedAllergens = []
                }
                .foregroundStyle(Theme.accent)
                .buttonStyle(.plain)
            }
            .font(.footnote)
        }
    }

    private var summary: String {
        var parts = DietTag.allCases.filter { filters.diets.contains($0) }.map(\.label)
        let a = Filters.allergens.filter { filters.excludedAllergens.contains($0) }
        if !a.isEmpty { parts.append("hiding " + a.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

struct ItemRow: View {
    var item: MenuItem

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                HStack(spacing: 4) {
                    if let p = item.portion { Text(p).foregroundStyle(.secondary) }
                    ForEach((item.tags ?? []).compactMap(tagLabel), id: \.self) { TagPill(text: $0) }
                }
                .font(.caption)
            }
            Spacer(minLength: 4)
        }
    }
}

struct TagPill: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .foregroundStyle(Theme.open)
            .background(Theme.open.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
    }
}

struct FiltersView: View {
    @Environment(Filters.self) private var filters
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Show only") {
                    ForEach(DietTag.allCases) { tag in
                        Toggle(tag.label, isOn: Binding(
                            get: { filters.diets.contains(tag) },
                            set: { if $0 { filters.diets.insert(tag) } else { filters.diets.remove(tag) } }))
                    }
                }
                Section {
                    ForEach(Filters.allergens, id: \.self) { a in
                        Toggle(a.capitalized, isOn: Binding(
                            get: { filters.excludedAllergens.contains(a) },
                            set: { if $0 { filters.excludedAllergens.insert(a) } else { filters.excludedAllergens.remove(a) } }))
                    }
                } header: {
                    Text("Hide items that contain")
                } footer: {
                    Text("Hidden means no declared allergen, not safe. Sodexo warns any item may contain or contact major allergens.")
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { filters.diets = []; filters.excludedAllergens = [] }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .tint(Theme.accent)
        }
        .presentationDetents([.medium, .large])
    }
}
