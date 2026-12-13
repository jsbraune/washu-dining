import SwiftUI

@main
struct WashUDiningApp: App {
    @State private var store = MenuStore()
    @State private var filters = Filters()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(filters)
                .task { await store.loadAll() }
        }
    }
}

struct RootView: View {
    @Environment(MenuStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var tab = "now"

    var body: some View {
        TabView(selection: $tab) {
            Tab("Now", systemImage: "clock", value: "now") { NowView(tab: $tab) }
            Tab("Halls", systemImage: "fork.knife", value: "halls") { HallsView() }
            Tab("Cafés", systemImage: "cup.and.saucer", value: "cafes") { CafesView() }
            Tab(value: "search", role: .search) { SearchView() }
        }
        .tint(Theme.accent)
        .onChange(of: phase) { _, p in
            if p == .active { Task { await store.loadAll() } }
        }
    }
}

/// Red header bar: WashU logo, "Dining", and a serif title line.
struct BrandHeader: View {
    var title: String
    var trailing: String = "Dining"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Image("WashULogo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 38)
                    .accessibilityLabel("WashU")
                Spacer()
                Text(trailing)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
            Text(title)
                .font(Theme.titleFont)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.red.ignoresSafeArea(edges: .top))
    }
}

struct StatusBadge: View {
    var status: OpenStatus

    var body: some View {
        let (top, bottom) = status.lines
        VStack(alignment: .trailing, spacing: 1) {
            HStack(spacing: 4) {
                Circle().fill(status.isOpen ? Theme.open : Color.secondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                Text(top).font(.caption.weight(.medium))
                    .foregroundStyle(status.isOpen ? Theme.open : .secondary)
            }
            if !bottom.isEmpty {
                Text(bottom).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .fixedSize()
    }
}

struct StaleBanner: View {
    @Environment(MenuStore.self) private var store
    var body: some View {
        if let h = store.staleHours {
            Label("Menus last updated \(h / 24 >= 1 ? "\(h / 24)d" : "\(h)h") ago", systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
