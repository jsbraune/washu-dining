import Foundation

/// Open/closed comes from hours only. Menus are not evidence either way:
/// Sodexo posts menus for closed days and leaves open days blank.
enum OpenStatus {
    case open(until: Int)              // minutes since today's midnight (may exceed 1440)
    case opensLater(at: Int, day: Int) // day offset from today (0 = today)
    case closed(note: String?)

    var isOpen: Bool { if case .open = self { return true } else { return false } }
}

enum Campus {
    static let tz = TimeZone(identifier: "America/Chicago")!
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        return c
    }
    static func isoDate(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func date(fromISO s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }
    /// 1 = Monday ... 7 = Sunday
    static func weekday(_ d: Date) -> Int {
        let w = calendar.component(.weekday, from: d)   // 1 = Sunday
        return w == 1 ? 7 : w - 1
    }
    static func minuteOfDay(_ d: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return c.hour! * 60 + c.minute!
    }
}

extension Hours {
    /// The block governing a calendar day: a special range listing that
    /// weekday wins; otherwise the weekly block for the weekday.
    func block(for day: Date) -> Block? {
        let iso = Campus.isoDate(day)
        let wd = Campus.weekday(day)
        for s in special where s.from <= iso && iso <= s.to {
            if let b = s.blocks.first(where: { $0.days.contains(wd) }) { return b }
        }
        return weekly.first(where: { $0.days.contains(wd) })
    }

    func spans(for day: Date) -> [Span] {
        guard let b = block(for: day), b.closed != true else { return [] }
        return b.spans
    }

    func status(at now: Date = Date()) -> OpenStatus {
        let cal = Campus.calendar
        let m = Campus.minuteOfDay(now)
        // A span from yesterday that runs past midnight.
        if let y = cal.date(byAdding: .day, value: -1, to: now),
           let s = spans(for: y).first(where: { $0.close > 1440 && m < $0.close - 1440 }) {
            return .open(until: s.close - 1440)
        }
        let today = spans(for: now)
        if let s = today.first(where: { $0.open <= m && m < $0.close }) {
            // Merge back-to-back spans (lunch 11-3, dinner 3-9) into one "until".
            var until = s.close
            while let next = today.first(where: { $0.open <= until && $0.close > until }) {
                until = next.close
            }
            return .open(until: until)
        }
        if let s = today.filter({ $0.open > m }).min(by: { $0.open < $1.open }) {
            return .opensLater(at: s.open, day: 0)
        }
        for offset in 1...6 {
            guard let d = cal.date(byAdding: .day, value: offset, to: now) else { continue }
            if let s = spans(for: d).min(by: { $0.open < $1.open }) {
                return .opensLater(at: s.open, day: offset)
            }
        }
        // Closed all week: surface the reason ("Winter Break"), which may
        // start tomorrow rather than today.
        let note = (0...6).lazy
            .compactMap { cal.date(byAdding: .day, value: $0, to: now) }
            .compactMap { self.block(for: $0)?.note }
            .first
        return .closed(note: note)
    }
}

func clock(_ minutes: Int) -> String {
    let m = ((minutes % 1440) + 1440) % 1440
    if m == 0 || m == 1439 { return "midnight" }
    if m == 720 { return "noon" }
    let h = m / 60, mm = m % 60
    let h12 = h % 12 == 0 ? 12 : h % 12
    let ap = h < 12 ? "AM" : "PM"
    return mm == 0 ? "\(h12) \(ap)" : String(format: "%d:%02d %@", h12, mm, ap)
}

extension OpenStatus {
    /// Two short lines for a list row: ("Open", "until 9 PM").
    var lines: (String, String) {
        switch self {
        case .open(let until):
            return ("Open", "until \(clock(until))")
        case .opensLater(let at, let day):
            if day == 0 { return ("Closed", "opens \(clock(at))") }
            if day == 1 { return ("Closed", "opens tmrw \(clock(at))") }
            let d = Campus.calendar.date(byAdding: .day, value: day, to: Date()) ?? Date()
            let f = DateFormatter(); f.timeZone = Campus.tz; f.dateFormat = "EEE"
            return ("Closed", "opens \(f.string(from: d)) \(clock(at))")
        case .closed(let note):
            return ("Closed", note ?? "")
        }
    }
}

// MARK: meal hours

/// "7–10 AM", "11 AM–3 PM", "9 PM–12 AM".
func compactRange(_ open: Int, _ close: Int) -> String {
    func parts(_ m: Int) -> (String, String) {
        let mm = ((m % 1440) + 1440) % 1440
        let h = mm / 60, mi = mm % 60
        let h12 = h % 12 == 0 ? 12 : h % 12
        return (mi == 0 ? "\(h12)" : String(format: "%d:%02d", h12, mi), h < 12 ? "AM" : "PM")
    }
    let (a, ap) = parts(open), (b, bp) = parts(close)
    return ap == bp ? "\(a)–\(b) \(bp)" : "\(a) \(ap)–\(b) \(bp)"
}

extension MenuStore {
    /// Meal windows for a hall on a date, worked out from its stations' hours.
    /// Sodexo publishes no meal times, but stations open per meal (Bistro Grille
    /// 7–10, 11–3, 5–9). All-day counters and long Grubhub-only windows are
    /// ignored by keeping spans of 5 hours or less. Late night runs from the end
    /// of dinner to the hall's close.
    func mealWindows(hall: String, date: Date) -> [String: (Int, Int)] {
        let spans = places.filter { $0.parent == hall }
            .flatMap { $0.hours.spans(for: date) }
            .filter { $0.close - $0.open <= 300 }
        func window(_ from: Int, _ to: Int) -> (Int, Int)? {
            let s = spans.filter { $0.open >= from && $0.open < to }
            guard let o = s.map(\.open).min(), let c = s.map(\.close).max() else { return nil }
            return (o, c)
        }
        var out: [String: (Int, Int)] = [:]
        if let b = window(0, 600) { out["breakfast"] = b }
        if let l = window(600, 840) { out["lunch"] = l; out["brunch"] = l }
        if let d = window(960, 1140) {
            out["dinner"] = d
            if let hallClose = place(hall)?.hours.spans(for: date).map(\.close).max(), hallClose > d.1 + 30 {
                out["late night"] = (d.1, hallClose)
            }
        }
        return out
    }
}
