import CoreGraphics
import EventKit

/// The Mac's own calendars, through Apple's EventKit: iCloud, Google, Outlook and whatever else you've added in System Settings.
/// Docket reads only the calendars you tick, and only changes events it made itself, which it knows by their docket://block link.
@MainActor final class Shelf {
    struct Entry: Encodable, Equatable { var id: String, title: String, from: Double, to: Double, allDay: Bool, busy: Bool, calendar: String, color: String, mine: String? }
    struct Spot: Encodable, Equatable { var id: String; var from: Double; var to: Double }
    struct Book: Equatable { var id: String, title: String, account: String, color: String, writes: Bool }
    let store = EKEventStore()
    static var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    static var refused: Bool { [.denied, .restricted, .writeOnly].contains(EKEventStore.authorizationStatus(for: .event)) }
    func ask() async -> Bool { (try? await store.requestFullAccessToEvents()) ?? false }

    /// The words you keep out of Docket, from config.json. A calendar with one isn't even offered. If the file can't be read, no calendar is.
    nonisolated static let never: [String]? = {
        let dir = ProcessInfo.processInfo.environment["DOCKET_DATA"].map { URL(filePath: $0) } ?? URL.applicationSupportDirectory.appending(path: "Docket"), file = dir.appending(path: "config.json")
        return FileManager.default.fileExists(atPath: file.path) ? (try? Data(contentsOf: file)).flatMap(words) : []
    }()
    nonisolated static func words(_ d: Data) -> [String]? { guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }; return o["never"] == nil ? [] : o["never"] as? [String] }
    nonisolated static func kept(_ s: String) -> Bool { kept(s, never) }
    nonisolated static func kept(_ s: String, _ never: [String]?) -> Bool { never.map { !$0.contains { s.range(of: $0.trimmingCharacters(in: .whitespaces), options: .caseInsensitive) != nil } } ?? false }
    nonisolated static func link(_ id: String) -> URL { URL(string: "docket://block/\(id)")! }
    nonisolated static func block(_ u: URL?) -> String? { guard let u, u.scheme == "docket", u.host() == "block" else { return nil }; let id = u.lastPathComponent; return id.wholeMatch(of: /[0-9a-f]{10}/) == nil ? nil : id }
    nonisolated static func hex(_ c: CGColor?) -> String { guard let c = c?.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil), let v = c.components, v.count >= 3 else { return "" }; return "#" + v.prefix(3).map { String(format: "%02x", Int((max(0, min(1, $0)) * 255).rounded())) }.joined() }

    private var calendars: [EKCalendar] { store.calendars(for: .event).filter { Self.kept($0.title + " " + ($0.source?.title ?? "")) } }
    var books: [Book] { calendars.map { Book(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", color: Self.hex($0.cgColor), writes: $0.allowsContentModifications) }.sorted { ($0.account, $0.title) < ($1.account, $1.title) } }
    /// Today and the two weeks after it.
    private func span(_ now: Date) -> (Date, Date) { let a = Calendar.current.startOfDay(for: now); return (a.addingTimeInterval(-86400), a.addingTimeInterval(15 * 86400)) }
    private func events(_ from: [EKCalendar], _ now: Date) -> [EKEvent] { guard !from.isEmpty else { return [] }; let (a, b) = span(now); return store.events(matching: store.predicateForEvents(withStart: a, end: b, calendars: from)) }

    /// Titles and times only. Notes, places and who's coming never leave the calendar.
    func read(_ ids: Set<String>, now: Date = .now) -> [Entry] {
        events(calendars.filter { ids.contains($0.calendarIdentifier) }, now).filter { e in e.status != .canceled && !(e.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined } && Self.kept(e.title ?? "") }.sorted { $0.startDate < $1.startDate }.prefix(200).map { e in
            Entry(id: "\(e.eventIdentifier ?? "")@\(Int(e.startDate.timeIntervalSince1970))", title: String((e.title ?? "").prefix(120)), from: e.startDate.timeIntervalSince1970 * 1000, to: e.endDate.timeIntervalSince1970 * 1000, allDay: e.isAllDay, busy: e.availability != .free, calendar: e.calendar.title, color: Self.hex(e.calendar.cgColor), mine: Self.block(e.url))
        }
    }
    private func own(_ now: Date) -> [(String, EKEvent)] { events(calendars.filter(\.allowsContentModifications), now).compactMap { e in Self.block(e.url).map { ($0, e) } } }
    /// Every block Docket has on a calendar, wherever you've moved it.
    func blocks(now: Date = .now) -> [Spot] { own(now).map { Spot(id: $0.0, from: $0.1.startDate.timeIntervalSince1970 * 1000, to: $0.1.endDate.timeIntervalSince1970 * 1000) } }
    /// Adding the same block twice leaves one. Returns what went wrong in plain words, or nil.
    func add(_ b: Block, to book: String?, now: Date = .now) -> String? {
        if own(now).contains(where: { $0.0 == b.id }) { return nil }
        guard let c = calendars.first(where: { $0.calendarIdentifier == book && $0.allowsContentModifications }) else { return "Pick a calendar for Docket to add to, in Settings." }
        let e = EKEvent(eventStore: store); e.calendar = c; e.title = b.title; e.startDate = Date(timeIntervalSince1970: b.from / 1000); e.endDate = Date(timeIntervalSince1970: b.to / 1000); e.url = Self.link(b.id); e.notes = "Time you set aside in Docket."; e.availability = .busy
        do { try store.save(e, span: .thisEvent, commit: true); return nil } catch { return error.localizedDescription }
    }
    /// Takes off only the event Docket made for this block.
    func drop(_ b: Block, now: Date = .now) -> String? { for (id, e) in own(now) where id == b.id { do { try store.remove(e, span: .thisEvent, commit: true) } catch { return error.localizedDescription } }; return nil }
}
