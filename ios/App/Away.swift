import Foundation
import JavaScriptCore

/// What the words you typed say about when and where, read by the same code as on the Mac so the two never disagree.
struct Heard: Decodable, Equatable { var text: String; var due: Double?; var every: String?; var area: String }
@MainActor enum Reader {
    private final class Here {}
    private static let words: JSValue? = { guard let u = Bundle(for: Here.self).url(forResource: "words", withExtension: "js"), let s = try? String(contentsOf: u, encoding: .utf8), let c = JSContext() else { return nil }; c.evaluateScript(s); return c.objectForKeyedSubscript("Words") }()
    static func hear(_ t: String, now: Date = .now) -> Heard? { guard let s = words?.invokeMethod("read", withArguments: [t, (now.timeIntervalSince1970 * 1000).rounded()])?.toString() else { return nil }; return try? JSONDecoder().decode(Heard.self, from: Data(s.utf8)) }
    static func next(_ due: Double, _ every: String, now: Double) -> Double? { guard let n = words?.invokeMethod("next", withArguments: [due, every, now])?.toDouble(), n.isFinite else { return nil }; return n }
}

/// Something you did while your Mac was out of reach. It's sent, in order, the next time the two meet.
struct Errand: Codable, Equatable { var path: String; var body: [String: String] }
/// The last list this iPhone saw and what it still has to tell the Mac.
struct Kept: Codable { var state: ListState?; var errands: [Errand] = [] }
struct Shelf {
    var file: URL?
    static var usual: Shelf { let d = URL.applicationSupportDirectory; try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return Shelf(file: d.appending(path: "list.json")) }
    func read() -> Kept { file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Kept.self, from: $0) } ?? Kept() }
    func write(_ k: Kept) { guard let file, let d = try? JSONEncoder().encode(k) else { return }; try? d.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    func clear() { if let file { try? FileManager.default.removeItem(at: file) } }
}
extension ListState {
    /// Does here what the Mac will do when it hears about it, so the list is right in the meantime.
    @MainActor mutating func apply(_ e: Errand, now: Double) {
        if e.path == "/api/tasks" {
            let h = Reader.hear(e.body["text"] ?? "", now: Date(timeIntervalSince1970: now / 1000)), set = Double((e.body["when"] ?? "").dropFirst())
            items.insert(Item(key: "task:" + (e.body["id"] ?? ""), kind: "task", group: "next", title: h?.text ?? e.body["text"] ?? "", project: "", why: "Only on this iPhone so far", at: now, due: set ?? h?.due, every: set == nil ? h?.every : nil, area: h.flatMap { $0.area.isEmpty ? nil : $0.area }), at: 0)
        } else if let n = items.firstIndex(where: { $0.key == e.body["key"] }) {
            let v = e.body["value"] ?? ""
            if e.body["action"] == "done" { if let every = items[n].every, let due = items[n].due { items[n].due = Reader.next(due, every, now: now); items[n].group = "next"; items[n].why = "" } else { items[n].group = "done"; items[n].at = now; items[n].why = "" } }
            if let k = loop?.picks.firstIndex(where: { $0.key == e.body["key"] }) { let at = Double(v.dropFirst().split(separator: " ").first ?? "") ?? .infinity; loop!.picks[k].state = e.body["action"] == "done" ? "done" : at >= Words.bucket(now) + 86_400_000 ? "moved" : "open" }
            if e.body["action"] == "when" { let p = v.dropFirst().split(separator: " "); items[n].due = p.first.flatMap { Double($0) }; if v.isEmpty || p.last == "once" { items[n].every = nil } else if p.count == 2 { items[n].every = String(p[1]) }; items[n].group = "next"; items[n].why = "" }
        }
    }
}
