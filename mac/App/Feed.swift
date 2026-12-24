import AppKit

/// The list, live. The menu bar, the box and notifications all read it from here.
@MainActor @Observable final class Feed {
    private(set) var state: ListState?; private(set) var up = false
    @ObservationIgnored let engine: Engine; @ObservationIgnored var arrived: (ListState) -> Void = { _ in }; @ObservationIgnored private var loop: Task<Void, Never>?
    init(_ e: Engine) { engine = e }
    var need: [Item] { state?.group("need") ?? [] }
    func start() {
        loop = Task { while !Task.isCancelled {
            if engine.problem != .keepsStopping { await engine.ensure() }
            // "quiet" tells Docket nobody is looking at the list itself, so it checks for changes less often.
            var r = URLRequest(url: Engine.home.appending(path: "api/events").appending(queryItems: [.init(name: "quiet", value: "1")])); r.timeoutInterval = 60
            if engine.problem == .none, let (bytes, a) = try? await URLSession.shared.bytes(for: r), (a as? HTTPURLResponse)?.statusCode == 200 {
                up = true; do { for try await l in bytes.lines where l.hasPrefix("data: ") { take(Data(l.dropFirst(6).utf8)) } } catch {}
            }
            up = false; try? await Task.sleep(for: engine.pause)
        } }
    }
    private func take(_ d: Data) { guard let s = try? JSONDecoder().decode(ListState.self, from: d) else { return }; state = s; arrived(s) }
    /// Returns what went wrong in plain words, or nil when it worked.
    @discardableResult func send(_ path: String, _ body: [String: Any]) async -> (reply: Reply?, wrong: String?) {
        var r = URLRequest(url: Engine.home.appending(path: path)); r.httpMethod = "POST"; r.timeoutInterval = 30; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (d, a) = try? await URLSession.shared.data(for: r) else { return (nil, "Docket is still starting. Try again in a moment.") }
        let v = try? JSONDecoder().decode(Reply.self, from: d); if let s = v?.state { state = s; arrived(s) }; return (a as? HTTPURLResponse)?.statusCode == 200 ? (v, nil) : (nil, v?.error ?? "That didn't work. Try again.")
    }
}
/// The project a task will land in, guessed the same way Docket does it: "#name" wins, then a name in the words, longest first.
enum Guess {
    static func project(_ text: String, _ names: [String]) -> String? {
        let flat = { (s: String) in s.lowercased().filter { $0.isLetter || $0.isNumber } }, by = names.sorted { $0.count > $1.count }
        if let m = text.firstMatch(of: /(?:^|\s)#([\w.\-]+)/) { let want = flat(String(m.1)); if let p = by.first(where: { flat($0) == want }) ?? by.last(where: { flat($0).hasPrefix(want) }) { return p } }
        return by.first { n in text.range(of: "(^|[^\\w-])\(NSRegularExpression.escapedPattern(for: n))($|[^\\w-])", options: [.regularExpression, .caseInsensitive]) != nil }
    }
}
