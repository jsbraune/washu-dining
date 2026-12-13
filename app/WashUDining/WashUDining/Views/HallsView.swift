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

    @ViewBuilder private var menu: some View {
        if let day, day.posted {
            let meal = day.meals.first { $0.name == mealName } ?? day.meals[0]
            List {
                Section {
                    VStack(spacing: 10) {
                        if day.meals.count > 1 {
                            Picker("Meal", selection: Binding(get: { meal.name }, set: { mealName = $0 })) {
                                ForEach(day.meals) { Text($0.name).tag($0.name) }
                            }
                            .pickerStyle(.segmented)
                        }
                        FilterChips(showAll: $showFilters)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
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

struct FilterChips: View {
    @Environment(Filters.self) private var filters
    @Binding var showAll: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(DietTag.allCases) { tag in
                    let on = filters.diets.contains(tag)
                    chip(tag.label, on: on) {
                        if on { filters.diets.remove(tag) } else { filters.diets.insert(tag) }
                    }
                }
                let n = filters.excludedAllergens.count
                chip(n == 0 ? "Allergens" : "No \(n) allergen\(n == 1 ? "" : "s")", on: n > 0, icon: "line.3.horizontal.decrease") {
                    showAll = true
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func chip(_ text: String, on: Bool, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.caption2) }
                Text(text)
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(on ? Theme.red : Color(.secondarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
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
            .navigationTitle("Allergens")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { filters.excludedAllergens = [] }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .tint(Theme.accent)
        }
        .presentationDetents([.medium, .large])
    }
}
