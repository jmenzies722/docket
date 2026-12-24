import AppKit
import EventKit

/// Keeps Docket and the calendars you ticked in step. Off until you turn it on in Settings.
@MainActor final class Diary {
    private let feed: Feed, shelf = Shelf(); private var sent = Data(), working = false, again = false, watch: Any?, timer: Timer?
    init(_ f: Feed) { feed = f }
    private static let d = UserDefaults.standard
    static var on: Bool { get { d.bool(forKey: "calendar") } set { d.set(newValue, forKey: "calendar") } }
    static var picked: Set<String> { get { Set(d.stringArray(forKey: "calendars") ?? []) } set { d.set(newValue.sorted(), forKey: "calendars") } }
    static var into: String? { get { d.string(forKey: "calendarInto") } set { d.set(newValue, forKey: "calendarInto") } }
    /// A test copy, which runs on another port, never touches the real calendar.
    private var live: Bool { Self.on && Shelf.allowed && ProcessInfo.processInfo.environment["DOCKET_PORT"] == nil }

    func start() {
        watch = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.look() } }
        timer = .scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in Task { @MainActor in self?.look() } }
    }
    /// Docket's list changed: do what the plan asks of the calendar, and hand it over again if Docket has just started and lost it.
    func heard(_ s: ListState) { guard live, let day = s.day else { return }; if !day.calendar { sent = Data(); look() } else if !day.jobs.isEmpty { look() } }
    func turn(_ on: Bool) async {
        guard on else { Self.on = false; sent = Data(); _ = await feed.send("api/calendar", ["off": true]); return }
        if !Shelf.allowed { if Shelf.refused { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!); return }; guard await shelf.ask() else { return }; shelf.store.reset() }
        Self.on = true; look()
    }
    func pick(_ id: String, _ on: Bool) { var p = Self.picked; if on { p.insert(id) } else { p.remove(id) }; Self.picked = p; if on, Self.into == nil, shelf.books.contains(where: { $0.id == id && $0.writes }) { Self.into = id }; look() }
    func use(_ id: String) { Self.into = id; look() }
    /// For the Settings page.
    var info: [String: Any] { ["on": Self.on && Shelf.allowed, "refused": Shelf.refused, "into": Self.into ?? "", "books": Self.on && Shelf.allowed ? shelf.books.map { ["id": $0.id, "title": $0.title, "account": $0.account, "color": $0.color, "writes": $0.writes, "on": Self.picked.contains($0.id)] as [String: Any] } : []] }

    func look() {
        guard live, !working else { again = working; return }; working = true
        Task {
            repeat {
                again = false; let made = (feed.state?.day?.jobs ?? []).map { b -> [String: Any] in let wrong = b.state == "drop" ? shelf.drop(b) : shelf.add(b, to: Self.into); return wrong.map { ["id": b.id, "wrong": $0] } ?? ["id": b.id] }
                let body: [String: Any] = ["events": Self.plain(shelf.read(Self.picked)), "blocks": Self.plain(shelf.blocks()), "made": made], now = (try? JSONSerialization.data(withJSONObject: body, options: .sortedKeys)) ?? Data()
                if now != sent || !made.isEmpty { sent = await feed.send("api/calendar", body).wrong == nil ? now : Data() }
            } while again && live
            working = false
        }
    }
    private static func plain<T: Encodable>(_ v: [T]) -> Any { (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(v))) ?? [] }
}
