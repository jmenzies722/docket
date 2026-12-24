import XCTest

final class MacTests: XCTestCase {
    private func item(_ key: String, _ group: String, _ state: String? = nil, ask: String? = nil, at: Double = 1, kind: String = "task") -> Item {
        let job = state.map { "\"job\":{\"state\":\"\($0)\",\"lands\":\"local\",\"branch\":\"main\",\"since\":1,\"plan\":[],\"steps\":[],\"summary\":\"\",\"options\":[],\"checks\":[],\"files\":[],\"careful\":[],\"tree\":\"\",\"unsaved\":0}," } ?? "", q = ask.map { "\"ask\":\"\($0)\"," } ?? ""
        return try! JSONDecoder().decode(Item.self, from: Data("{\(job)\(q)\"key\":\"\(key)\",\"kind\":\"\(kind)\",\"group\":\"\(group)\",\"title\":\"T\",\"project\":\"\",\"why\":\"\",\"at\":\(at)}".utf8))
    }
    func testOldNewsStaysQuietAndEachThingIsSaidOnce() {
        var w = Watcher(); XCTAssertEqual(w.news([item("task:a", "need", "review")], every: false).count, 0)
        XCTAssertEqual(w.news([item("task:a", "need", "review"), item("task:b", "need", "question", ask: "Which?")], every: false).map(\.key), ["task:b"]); XCTAssertEqual(w.news([item("task:a", "need", "review"), item("task:b", "need", "question", ask: "Which?")], every: false).count, 0)
        // Sent back and finished again is news again.
        XCTAssertEqual(w.news([item("task:a", "work", "working")], every: false).count, 0); XCTAssertEqual(w.news([item("task:a", "need", "review", at: 9)], every: false).map(\.key), ["task:a"])
    }
    func testOtherSessionsOnlyWhenAsked() { var w = Watcher(), e = Watcher(); _ = w.news([], every: false); _ = e.news([], every: true); let s = [item("claude:x", "need", kind: "session"), item("prs:y", "need", kind: "pr")]; XCTAssertEqual(w.news(s, every: false).count, 0); XCTAssertEqual(e.news(s, every: true).map(\.key), ["claude:x"]) }
    func testRemindersAndPlansAreNews() {
        func due(_ at: Double) -> Item { try! JSONDecoder().decode(Item.self, from: Data("{\"key\":\"task:d\",\"kind\":\"task\",\"group\":\"need\",\"title\":\"T\",\"project\":\"\",\"why\":\"Due now\",\"at\":\(at),\"due\":5}".utf8)) }
        var w = Watcher(); _ = w.news([], every: false); let plan = item("goal:g", "need", kind: "goal")
        XCTAssertEqual(w.news([due(5), plan, item("task:plain", "need")], every: false).map(\.key), ["task:d", "goal:g"]); XCTAssertEqual(w.news([due(5), plan], every: false).count, 0); XCTAssertEqual(w.news([due(9), plan], every: false).map(\.key), ["task:d"])
    }
    func testReminderButtons() {
        let now = Date(timeIntervalSince1970: 1_800_000_000); XCTAssertEqual(Notify.reminder("done", "task:d", 5, nil)?["seen"] as? Double, 5); XCTAssertNil(Notify.reminder("number", "k", 5, "  ")); XCTAssertEqual(Notify.reminder("number", "k", 5, " 7 ")?["value"] as? String, "7")
        XCTAssertEqual(Notify.reminder("hour", "k", 5, nil, now: now)?["value"] as? String, "@1800003600000"); XCTAssertNil(Notify.reminder("pick:0", "k", 5, nil))
        let v = Notify.reminder("tomorrow", "k", 5, nil, now: now)?["value"] as? String ?? "", d = Date(timeIntervalSince1970: (Double(v.dropFirst()) ?? 0) / 1000); XCTAssertEqual(Calendar.current.component(.hour, from: d), 9); XCTAssertTrue(d > now)
    }
    func testAnswersFromABanner() { XCTAssertEqual(Notify.answer("pick:1", ["a", "b"], nil), "b"); XCTAssertNil(Notify.answer("pick:7", ["a"], nil)); XCTAssertEqual(Notify.answer("say", [], " later "), "later"); XCTAssertNil(Notify.answer("say", [], "  ")); XCTAssertNil(Notify.answer("com.apple.UNNotificationDefaultActionIdentifier", ["a"], nil)) }
    func testGuessesTheProjectLikeDocketDoes() { let n = ["atlas", "atlas-ops", "ember"]; XCTAssertEqual(Guess.project("#ember fix it", n), "ember"); XCTAssertEqual(Guess.project("update atlas-ops notes", n), "atlas-ops"); XCTAssertNil(Guess.project("fix the members button", n)); XCTAssertNil(Guess.project("close #12", n)) }
    func testReadsThePathOutOfANoisyShell() { let p = Engine.merge("zoxide: hello\n<<PATH:/a/bin:/opt/homebrew/bin:relative>>\n"); XCTAssertTrue(p.hasPrefix("/a/bin:/opt/homebrew/bin:")); XCTAssertFalse(p.contains("relative")); XCTAssertEqual(p.components(separatedBy: "/opt/homebrew/bin").count, 2); XCTAssertTrue(Engine.merge("").contains("/usr/bin")) }
    func testOnlyDocketsOwnBlocksAreKnownAsSuch() {
        XCTAssertEqual(Shelf.block(Shelf.link("0123456789")), "0123456789"); XCTAssertNil(Shelf.block(URL(string: "https://block/0123456789"))); XCTAssertNil(Shelf.block(URL(string: "docket://block/zz"))); XCTAssertNil(Shelf.block(nil))
        XCTAssertFalse(Shelf.kept("Acme standup", ["acme"])); XCTAssertFalse(Shelf.kept("Work me@ACME.example", ["acme"])); XCTAssertTrue(Shelf.kept("Dentist", ["acme"])); XCTAssertTrue(Shelf.kept("Dentist", [])); XCTAssertFalse(Shelf.kept("Dentist", nil)); XCTAssertEqual(Shelf.words(Data(#"{"never":["acme"]}"#.utf8)), ["acme"]); XCTAssertEqual(Shelf.words(Data("{}".utf8)), []); XCTAssertNil(Shelf.words(Data("{".utf8))); XCTAssertNil(Shelf.words(Data(#"{"never":"acme"}"#.utf8))); XCTAssertEqual(Shelf.hex(CGColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1)), "#ff8000")
    }
    func testAPlanIsNews() { var w = Watcher(); _ = w.news([], every: false); XCTAssertEqual(w.news([item("day:plan", "need", kind: "day")], every: false).map(\.key), ["day:plan"]) }
}
