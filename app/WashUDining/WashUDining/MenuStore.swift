import Foundation
import Observation

@MainActor
@Observable
final class MenuStore {
    enum LoadState { case loading, ready, failed(String) }

    static let halls = ["bears-den", "village-house-dining", "duc-dining"]

    var state: LoadState = .loading
    var index: DataIndex?
    var places: [Place] = []
    var catalog: [String: ItemDetail] = [:]
    var days: [String: DayMenu] = [:]          // "hall/date"
    var cafeMenus: [String: CafeMenu] = [:]
    var now = Date()

    var selectedHall: String = UserDefaults.standard.string(forKey: "hall") ?? "bears-den" {
        didSet { UserDefaults.standard.set(selectedHall, forKey: "hall") }
    }
    var selectedDate: String = Campus.isoDate(Date())

    private let base: URL = {
        #if DEBUG && targetEnvironment(simulator)
        // In the simulator, read the repo's own normalized output straight
        // off the Mac so archiver changes show up without pushing.
        let local = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("data/normalized")
        if FileManager.default.fileExists(atPath: local.appendingPathComponent("index.json").path) {
            return local
        }
        #endif
        return URL(string: "https://raw.githubusercontent.com/jsbraune/washu-dining/main/data/normalized")!
    }()

    // MARK: loading

    func loadAll() async {
        do {
            async let idx: DataIndex = fetch("index.json")
            async let pl: PlacesFile = fetch("places.json")
            let (i, p) = try await (idx, pl)
            index = i
            places = p.places
            state = .ready
            now = Date()
            selectedDate = Campus.isoDate(now)
            await withTaskGroup(of: Void.self) { g in
                for hall in Self.halls { g.addTask { await self.loadDay(hall: hall, date: Campus.isoDate(Date())) } }
                g.addTask { await self.loadCatalog() }
            }
        } catch {
            if places.isEmpty { state = .failed(friendly(error)) }
        }
    }

    func loadDay(hall: String, date: String) async {
        let key = "\(hall)/\(date)"
        if days[key] != nil { return }
        guard let idx = index?.halls[hall],
              idx.dates.contains(date) || (idx.noMenu ?? []).contains(date) else { return }
        if let d: DayMenu = try? await fetch("halls/\(hall)/\(date).json") { days[key] = d }
    }

    func loadCafe(_ slug: String) async {
        guard cafeMenus[slug] == nil, index?.cafes?.contains(slug) == true else { return }
        if let m: CafeMenu = try? await fetch("cafes/\(slug).json") { cafeMenus[slug] = m }
    }

    func loadCatalog() async {
        guard catalog.isEmpty else { return }
        if let c: ItemCatalog = try? await fetch("items.json") { catalog = c.items }
    }

    /// Every posted day for every hall, for search.
    func loadEverything() async {
        guard let idx = index else { return }
        await withTaskGroup(of: Void.self) { g in
            for (hall, h) in idx.halls { for d in h.dates { g.addTask { await self.loadDay(hall: hall, date: d) } } }
        }
    }

    private func fetch<T: Decodable>(_ path: String) async throws -> T {
        let url = base.appendingPathComponent(path)
        let data: Data
        if url.isFileURL {
            data = try Data(contentsOf: url)
        } else {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadRevalidatingCacheData
            let (d, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                throw NSError(domain: "MenuStore", code: http.statusCode,
                              userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
            }
            data = d
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func friendly(_ error: Error) -> String {
        if (error as NSError).domain == NSURLErrorDomain { return "Can't reach the menu server." }
        return "Couldn't read menus."
    }

    // MARK: queries

    func place(_ slug: String) -> Place? { places.first { $0.slug == slug } }
    func day(_ hall: String, _ date: String) -> DayMenu? { days["\(hall)/\(date)"] }

    /// Dates the Halls tab can show: today onward plus yesterday.
    var pickerDates: [String] {
        guard let idx = index else { return [] }
        let all = Set(idx.halls.values.flatMap { $0.dates + ($0.noMenu ?? []) })
        let yesterday = Campus.isoDate(Campus.calendar.date(byAdding: .day, value: -1, to: Date())!)
        return all.filter { $0 >= yesterday }.sorted()
    }

    /// Hours older than this many hours mean the archiver may have stopped.
    var staleHours: Int? {
        guard let s = index?.lastSuccessfulFetch,
              let d = ISO8601DateFormatter().date(from: s) else { return nil }
        let h = Int(Date().timeIntervalSince(d) / 3600)
        return h >= 18 ? h : nil
    }

    /// The meal a hall is serving (or will serve next) at this moment.
    func currentMeal(_ day: DayMenu?, at date: Date = Date()) -> Meal? {
        guard let meals = day?.meals, !meals.isEmpty else { return nil }
        let m = Campus.minuteOfDay(date)
        let target: [String]
        switch m {
        case ..<630: target = ["breakfast", "brunch"]
        case ..<900: target = ["lunch", "brunch"]
        case ..<1260: target = ["dinner"]
        default: target = ["late night", "dinner"]
        }
        for t in target { if let meal = meals.first(where: { $0.name.lowercased() == t }) { return meal } }
        return meals.first
    }

    /// "Lunch" / "Dinner" for the header, by clock.
    var mealName: String {
        let m = Campus.minuteOfDay(now)
        let weekend = Campus.weekday(now) >= 6
        switch m {
        case ..<630: return weekend ? "Brunch" : "Breakfast"
        case ..<900: return weekend ? "Brunch" : "Lunch"
        case ..<1260: return "Dinner"
        default: return "Late Night"
        }
    }
}
