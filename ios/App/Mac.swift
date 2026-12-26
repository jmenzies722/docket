import CryptoKit
import Foundation
import Security
import SwiftUI

struct Trouble: LocalizedError { var text: String; /** The Mac couldn't be reached, so nothing was wrong with what was asked. */ var away = false; var errorDescription: String? { text } }

/// Your Mac makes its own certificate. The phone remembers the first one it meets when you connect, and from then on refuses anything else.
final class Pin: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let lock = NSLock(); private var mark: String?; private var no = false
    var known: String? { get { lock.withLock { mark } } set { lock.withLock { mark = newValue; no = false } } }
    var refused: Bool { lock.withLock { no } }
    static func mark(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
    func allow(_ m: String) -> Bool { lock.withLock { if mark == nil { mark = m }; no = mark != m; return !no } }
    func urlSession(_ s: URLSession, didReceive c: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard c.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust, let t = c.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
        guard let leaf = (SecTrustCopyCertificateChain(t) as? [SecCertificate])?.first, allow(Self.mark(SecCertificateCopyData(leaf) as Data)) else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(trust: t))
    }
}

/// Everything the phone says to your Mac. The list lives there; this only shows it.
@MainActor @Observable final class Mac {
    static let shared = Mac()
    var state: ListState?
    var trouble: String?
    var toast: String?; /** Something you asked to delete that needs a second yes. */ var sure: Sure?; /** Closes the page of a thing that is about to go, and says whether you were on it. */ var close: ((String) -> Bool)?
    var lastDone: String?; var lastGone: String?; /** A part of a step you just said you did. */ var lastPart: String?
    /// The one to show, when a notification was tapped.
    var opened: String?
    var waiting: Int { errands.count }
    /// Counts, so the screen can give a tap when one goes up.
    var finished = 0
    var given = 0
    private(set) var address: String
    private(set) var connected: Bool
    private var errands: [Errand] = []; @ObservationIgnored private var before: ListState?; @ObservationIgnored private var sending = false; @ObservationIgnored private let kept: Shelf
    /// Called with every new list, to set the reminders.
    @ObservationIgnored var arrived: (ListState) -> Void = { _ in }
    @ObservationIgnored private var key: String?; @ObservationIgnored let pin = Pin(); @ObservationIgnored let web: URLSession; @ObservationIgnored private let shelf: UserDefaults
    #if targetEnvironment(simulator)
    static let near = ProcessInfo.processInfo.environment["DOCKET_NEAR"] ?? "localhost:4400" // The simulator is on the Mac already, so it needs no code.
    #else
    static let near = ""
    #endif
    init(web: URLSession? = nil, shelf: UserDefaults = .standard, kept: Shelf = .usual) {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 12; c.waitsForConnectivity = false
        self.web = web ?? URLSession(configuration: c, delegate: pin, delegateQueue: nil); self.shelf = shelf; self.kept = kept; let a = shelf.string(forKey: "address")
        address = a ?? Self.near; connected = a != nil || !Self.near.isEmpty; if connected { let k = kept.read(); state = k.state?.fresh(Self.now); errands = k.errands }; unlock()
    }
    static var now: Double { (Date.now.timeIntervalSince1970 * 1000).rounded() }
    /// The key can't be read while the iPhone is locked, so it's looked for again when it's needed.
    @discardableResult private func unlock() -> Bool { guard key == nil, address != Self.near else { return true }; let p = Locker.read()?.split(separator: " ").map(String.init) ?? []; if p.count == 2 { key = p[0]; pin.known = p[1] }; return key != nil }
    private func keep() { kept.write(Kept(state: state, errands: errands)) }
    static func url(_ address: String, _ path: String) -> URL? {
        var a = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(); for p in ["https://", "http://"] where a.hasPrefix(p) { a.removeFirst(p.count) }; while a.hasSuffix("/") { a.removeLast() }
        guard !a.isEmpty, !a.contains("/"), !a.contains("@") else { return nil }; if !a.contains(":") { a += ":4401" }; return URL(string: "\(a == near ? "http" : "https")://\(a)\(path)")
    }
    private func ask(_ path: String, _ body: [String: String]? = nil) async throws -> Data {
        if path != "/api/pair", !unlock() { if Locker.gone { leave() }; throw Trouble(text: "Unlock this iPhone to reach your Mac.", away: true) }
        guard let u = Self.url(address, path) else { throw Trouble(text: "That address doesn't look right.") }
        var r = URLRequest(url: u); if let key { r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let d: Data, a: URLResponse
        do { (d, a) = try await web.data(for: r) } catch is CancellationError { throw CancellationError() } catch let e as URLError where e.code == .cancelled { if pin.refused { throw Trouble(text: "Something else answered instead of your Mac, so nothing was sent. If you reset Docket on your Mac, disconnect here in Settings and connect again.") }; throw CancellationError() } catch { throw Trouble(text: "Can't reach your Mac. Check that it's awake, Docket is running and you're on the same Wi-Fi.", away: true) }
        let code = (a as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { leave(); throw Trouble(text: "Your Mac disconnected this iPhone. Connect it again.") }
        guard code == 200 else { throw Trouble(text: (try? JSONDecoder().decode(Reply.self, from: d))?.error ?? "Your Mac sent something Docket couldn't read.") }; return d
    }
    func look() async {
        guard connected, !sending else { return }
        do { try await flush(); show(try JSONDecoder().decode(ListState.self, from: try await ask("/api/state"))); trouble = nil }
        catch is CancellationError {} catch { trouble = error.localizedDescription; if let s = state?.fresh(Self.now), s.items != state?.items || s.loop != state?.loop { show(s) } }
    }
    private func show(_ s: ListState) { var a = s, b = state; a.now = 0; b?.now = 0; guard a != b else { return }; withAnimation(.snappy) { state = s }; keep(); arrived(s) }
    /// Tells the Mac what you did while it was out of reach. If it says no to one, you hear why and the rest still go.
    private func flush() async throws {
        sending = true; defer { sending = false }
        while let e = errands.first { do { _ = try await ask(e.path, e.body) } catch let t as Trouble where !t.away { say(t.text) }; if errands.first == e { errands.removeFirst() }; keep() }
    }
    /// For what makes sense without the Mac: it happens here now, and there when the two meet again.
    private func later(_ path: String, _ body: [String: String]) async -> Reply? {
        if errands.isEmpty, !sending { do { return try await reply(path, body) } catch let t as Trouble where t.away { trouble = t.text } catch is CancellationError { return nil } catch { say(error.localizedDescription); return nil } }
        let e = Errand(path: path, body: body); before = state; errands.append(e); if var s = state { s.apply(e, now: Self.now); show(s) }; keep(); return Reply()
    }
    @discardableResult func act(_ key: String, _ action: String, _ value: String = "") async -> Bool { await send("/api/act", ["key": key, "action": action, "value": value]) != nil }
    func finish(_ key: String, value: String = "", seen: Double? = nil) async -> Bool { await later("/api/act", ["key": key, "action": "done", "value": value, "seen": seen.map { String(Int($0)) } ?? ""]) != nil }
    /// Set when it comes back, and how often if that changes too: "week", or "once" to stop it repeating.
    @discardableResult func remind(_ key: String, at: Date?, every: String = "") async -> Bool {
        let v = at.map { "@\(Int(($0.timeIntervalSince1970 * 1000).rounded()))" + (every.isEmpty ? "" : " " + every) } ?? ""
        guard await later("/api/act", ["key": key, "action": "when", "value": v]) != nil else { return false }; if let at { let ms = at.timeIntervalSince1970 * 1000; say("\(Words.day(ms)) at \(Words.clock(ms)).") } else { say("No reminder.") }; return true
    }
    func add(_ text: String, give: Bool = false, at: Date? = nil, goal: String = "") async -> Bool {
        let id = (0..<10).map { _ in String("0123456789abcdef".randomElement()!) }.joined()
        guard let r = await later("/api/tasks", ["text": text, "give": give ? "yes" : "", "id": id, "typed": String(Int(Self.now)), "goal": goal, "when": at.map { "@\(Int(($0.timeIntervalSince1970 * 1000).rounded()))" } ?? ""]) else { return false }
        if r.state == nil, r.task == nil, r.note == nil { say(give ? "Kept here. An agent gets it when you're back near your Mac." : "Kept here until you're back near your Mac.") } else if let n = r.note, !n.isEmpty { say("Added. \(n)") } else { say(give ? "An agent has it." : "Added.") }; if give { given += 1 }; return true
    }
    func goal(_ text: String) async -> String? { guard let r = await send("/api/goals", ["text": text]) else { return nil }; return r.goal.map { "goal:" + $0 } }
    func approve(_ i: Item, _ j: Job) async -> Bool {
        guard let r = await send("/api/act", ["key": i.key, "action": "approve", "value": j.tree]) else { return false }
        lastDone = j.lands == "local" ? i.key : nil; say(r.said ?? "Approved."); return true
    }
    func diff(_ key: String) async -> [Diff]? {
        var c = URLComponents(); c.queryItems = [URLQueryItem(name: "key", value: key)]
        do { return try JSONDecoder().decode(Reply.self, from: try await ask("/api/diff?\(c.percentEncodedQuery ?? "")")).files ?? [] } catch { say(error.localizedDescription); return nil }
    }
    private func reply(_ path: String, _ body: [String: String]) async throws -> Reply { let r = try JSONDecoder().decode(Reply.self, from: try await ask(path, body)); if let s = r.state { show(s) }; return r }
    private func send(_ path: String, _ body: [String: String]) async -> Reply? {
        do { try await flush(); return try await reply(path, body) } catch is CancellationError { return nil } catch let t as Trouble where t.away { say("This one needs your Mac. \(t.text)"); return nil } catch { say(error.localizedDescription); return nil }
    }
    func done(_ i: Item) async { if await finish(i.key, seen: i.due) { lastGone = nil; lastPart = nil; lastDone = i.key; finished += 1; say(i.isIssue ? "Hidden here. It's still open in Linear." : i.every != nil ? "Done until next time." : "Done.") } }
    func linear(_ i: Item) async -> Bool { guard await act(i.key, "linear") else { return false }; lastDone = i.key; finished += 1; say("Marked done in Linear."); return true }
    func delete(_ key: String, _ name: String = "") async -> Bool { if close?(key) == true { try? await Task.sleep(for: .milliseconds(450)) }; guard await act(key, "delete") else { return false }; lastDone = nil; lastPart = nil; lastGone = key; let n = name.components(separatedBy: "\n")[0]; say(n.isEmpty ? "Deleted." : "Deleted “\(n.count > 30 ? n.prefix(28).trimmingCharacters(in: .whitespaces) + "…" : n)”."); return true }
    func putBack(_ key: String) async { lastGone = nil; if let r = await send("/api/act", ["key": key, "action": "restore"]) { say(r.said ?? "It's back.") } }
    /// Your three things and the evening: swap, some, back, close, open, prep and smaller.
    @discardableResult func loop(_ a: String, _ v: String = "") async -> Bool { await act("day:close", a, v) }
    /// Gives things a time where there's room for them.
    @discardableResult func fit(_ v: String) async -> Bool { guard let r = await send("/api/act", ["key": "day:ahead", "action": "fit", "value": v]) else { return false }; finished += 1; say(r.said ?? "Set."); return true }
    func part(_ i: Item) async { if await loop("some", i.key) { lastDone = nil; lastGone = nil; lastPart = i.key; finished += 1; say("That counts. The next part comes back tomorrow.") } }
    func number(_ goal: String, _ v: String) async -> Bool { guard await act("goal:" + goal, "number", v) else { return false }; finished += 1; return true }
    func undo() async { if let p = lastPart { lastPart = nil; if await loop("back", p) { say("It's back.") }; return }; if let g = lastGone { return await putBack(g) }; guard let k = lastDone else { return }; lastDone = nil; if let e = errands.last, e.body["key"] == k, e.body["action"] == "done" { errands.removeLast(); if let before { show(before) }; keep(); say("It's back."); return }; if await act(k, "undo") { say("It's back.") } }
    func say(_ s: String) { withAnimation(.snappy) { toast = s }; Task { try? await Task.sleep(for: .seconds(lastGone ?? lastDone ?? lastPart == nil ? 4 : 8)); if toast == s { withAnimation(.snappy) { toast = nil; lastDone = nil; lastGone = nil; lastPart = nil } } } }
    func pair(_ to: String, code: String, name: String) async throws {
        let was = (address, key, pin.known); address = to; key = nil; pin.known = nil
        do {
            guard let k = try JSONDecoder().decode(Reply.self, from: try await ask("/api/pair", ["code": code, "name": name])).key else { throw Trouble(text: "That code didn't work. Get a new one on your Mac.") }
            guard let mark = pin.known, Locker.write("\(k) \(mark)") else { throw Trouble(text: "This iPhone couldn't keep the key. Unlock it and try again.") }
            key = k; shelf.set(to, forKey: "address"); connected = true; await look()
        } catch { (address, key, pin.known) = was; throw error }
    }
    func leave() { Locker.write(nil); kept.clear(); errands = []; before = nil; pin.known = nil; shelf.removeObject(forKey: "address"); key = nil; state = nil; connected = false; address = Self.near }
    func reset() { address = Self.near; connected = true; Task { await look() } }
}
/// The key that lets this iPhone in is kept in the keychain, on this device only.
enum Locker {
    private static let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "app.docketlist.ios", kSecAttrAccount: "mac"]
    static func read() -> String? { var o: AnyObject?; guard SecItemCopyMatching(q.merging([kSecReturnData: true]) { $1 } as CFDictionary, &o) == errSecSuccess, let d = o as? Data else { return nil }; return String(data: d, encoding: .utf8) }
    /// Nothing is kept at all, rather than kept but locked away.
    static var gone: Bool { SecItemCopyMatching(q as CFDictionary, nil) == errSecItemNotFound }
    @discardableResult static func write(_ s: String?) -> Bool { SecItemDelete(q as CFDictionary); guard let s else { return true }; return SecItemAdd(q.merging([kSecValueData: Data(s.utf8), kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 } as CFDictionary, nil) == errSecSuccess }
}
