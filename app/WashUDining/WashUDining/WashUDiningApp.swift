import SwiftUI

@main
struct WashUDiningApp: App {
    @State private var store = MenuStore()
    @State private var filters = Filters()
    @State private var location = LocationModel()
    @State private var favorites = Favorites()
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(store)
                    .environment(filters)
                    .environment(location)
                    .environment(favorites)
                    .task { await store.loadAll() }
                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .task {
                try? await Task.sleep(for: .seconds(1.3))
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "holdSplash") { return }  // -holdSplash YES
                #endif
                withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
            }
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
struct BrandHeader<Accessory: View>: View {
    var title: String
    var trailing: String = "Dining"
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Image("WashULogo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 38)
                    .accessibilityLabel("WashU")
                Spacer()
                if Accessory.self == EmptyView.self {
                    Text(trailing)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                } else {
                    accessory()
                }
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

extension BrandHeader where Accessory == EmptyView {
    init(title: String, trailing: String = "Dining") {
        self.init(title: title, trailing: trailing, accessory: { EmptyView() })
    }
}

/// Small grey "figure.walk 6 min" line; nothing until location is known.
struct WalkLabel: View {
    @Environment(LocationModel.self) private var location
    var place: Place
    var body: some View {
        if let w = location.walkLabel(to: place) {
            HStack(spacing: 3) {
                Image(systemName: "figure.walk")
                Text(w)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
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

/// Picks up from the launch screen (same red, same logo in the same spot),
/// then fades "Dining" in beneath the logo before the app appears.
struct SplashView: View {
    @State private var showWord = false

    var body: some View {
        ZStack {
            Color("LaunchRed").ignoresSafeArea()
            Image("LaunchLogo")
                .accessibilityLabel("WashU")
                .overlay(alignment: .bottom) {
                    Text("Dining")
                        .font(.system(size: 30, weight: .semibold, design: .serif))
                        .foregroundStyle(.white)
                        .fixedSize()
                        .offset(y: 52)
                        .opacity(showWord ? 1 : 0)
                }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.easeIn(duration: 0.45).delay(0.15)) { showWord = true } }
    }
}
