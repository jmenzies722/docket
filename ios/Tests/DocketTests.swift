import XCTest

final class Stub: URLProtocol {
    nonisolated(unsafe) static var answer: (URLRequest) -> (Int, String) = { _ in (200, "{}") }
    override class func canInit(with r: URLRequest) -> Bool { true }; override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }; override func stopLoading() {}
    nonisolated(unsafe) static var away = false
    override func startLoading() { if Self.away { client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)); return }; let (c, b) = Self.answer(request); client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: c, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed); client?.urlProtocol(self, didLoad: Data(b.utf8)); client?.urlProtocolDidFinishLoading(self) }
}
@MainActor final class DocketTests: XCTestCase {
    let json = ##"{"now":1000,"items":[{"key":"claude:1","kind":"session","group":"need","title":"Fix it","project":"ember","why":"Has a question","at":5,"ask":"Push it?","session":"local_1","new":"field"},{"key":"task:2","kind":"task","group":"next","title":"Docs","project":"","why":"","at":6,"canStart":true}],"runs":[],"projects":[{"name":"ember","path":null,"color":"#6cc9a0"}],"sources":{"GitHub":{"ok":true,"note":""}}}"##
    override func setUp() async throws { Stub.away = false }
    func mac(_ kept: Shelf = Shelf()) -> Mac { let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [Stub.self]; let n = "t\(UUID())"; return Mac(web: URLSession(configuration: c), shelf: UserDefaults(suiteName: n)!, kept: kept) }
    func testReadsTheListAndIgnoresNewFields() async { Stub.answer = { _ in (200, self.json) }; let m = mac(); await m.look(); XCTAssertEqual(m.state?.group("need").first?.ask, "Push it?"); XCTAssertNil(m.trouble) }
    func testSaysWhyInPlainWords() async { Stub.answer = { _ in (400, #"{"error":"That one is already gone."}"#) }; let m = mac(); let ok = await m.act("x", "done"); XCTAssertFalse(ok); XCTAssertEqual(m.toast, "That one is already gone.") }
    func testBeingDisconnectedGoesBackToConnect() async { Stub.answer = { _ in (401, "{}") }; let m = mac(); XCTAssertTrue(m.connected); await m.look(); XCTAssertFalse(m.connected) }
    func testAddress() { XCTAssertEqual(Mac.url("My-Mac.local", "/a")?.absoluteString, "https://my-mac.local:4401/a"); XCTAssertEqual(Mac.url(" http://x.local:4401/ ", "/a")?.absoluteString, "https://x.local:4401/a"); XCTAssertNil(Mac.url("a@b", "/a")); XCTAssertNil(Mac.url("", "/a")) }
    func testWords() { XCTAssertEqual(Words.need(0), "Nothing needs you."); XCTAssertEqual(Words.need(1), "One thing needs you."); XCTAssertEqual(Words.need(12), "12 things need you."); XCTAssertEqual(Words.ago(Date.now.timeIntervalSince1970 * 1000 - 3 * 3_600_000), "3 hr ago") }
    func testDayLineKeepsASessionInOneLane() {
        let h = 3_600_000.0, n = 100 * h, r = { Run(key: $0, from: n - $1 * h, to: n - $2 * h, state: "quiet", title: "") }, d = DayLine(runs: [r("a", 10, 8), r("b", 9, 7), r("a", 2, 1), r("c", 5, 4)], now: n)
        XCTAssertEqual(d.bars.map(\.lane), [0, 1, 0, 1]); XCTAssertEqual(d.bars[0].x, 0, accuracy: 0.001); XCTAssertEqual(d.bars[2].x + d.bars[2].w, 0.9, accuracy: 0.001); XCTAssertLessThanOrEqual(d.ticks.count, 5); XCTAssertTrue(DayLine(runs: [], now: n).bars.isEmpty)
    }
    func testReadsAReply() { XCTAssertEqual(Passage.read("Hi **you**\n\n- one\n2. two\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n```sh\nls\n```\n## End"), [.text("Hi **you**"), .item("•", "one"), .item("2.", "two"), .table([["A", "B"], ["1", "2"]]), .code("ls"), .head("End")]) }
    let job = ##"{"now":1000,"items":[{"key":"task:9","kind":"task","group":"need","title":"Fix","project":"tiny","why":"Ready to review","at":5,"job":{"state":"review","lands":"local","branch":"main","since":1,"plan":["Works"],"steps":[],"summary":"Fixed.","options":[],"checks":[{"what":"Tests pass","command":"npm test","proof":"ran","output":"ok"}],"files":[{"path":"a b.js","add":1,"del":1,"how":"changed"}],"careful":[],"tree":"abc","unsaved":0}}],"runs":[],"projects":[{"name":"tiny","color":"#6cc9a0","give":{"lands":"local","branch":"main","main":"main","github":false,"unsaved":2}}],"sources":{}}"##
    func body(_ r: URLRequest) -> String { if let b = r.httpBody { return String(decoding: b, as: UTF8.self) }; guard let s = r.httpBodyStream else { return "" }; s.open(); var d = Data(), b = [UInt8](repeating: 0, count: 4096); while case let n = s.read(&b, maxLength: 4096), n > 0 { d.append(b, count: n) }; return String(decoding: d, as: UTF8.self) }
    func testApprovesExactlyWhatWasShown() async {
        Stub.answer = { _ in (200, self.job) }; let m = mac(); await m.look(); let i = m.state!.items[0], j = i.job!; XCTAssertEqual(j.checks.first?.proof, "ran"); XCTAssertEqual(m.state?.projects.first?.give?.unsaved, 2)
        nonisolated(unsafe) var sent = ""; Stub.answer = { sent = self.body($0); return (200, #"{"said":"Added to main."}"#) }; let ok = await m.approve(i, j); XCTAssertTrue(ok); XCTAssertTrue(sent.contains(#""value":"abc""#), sent); XCTAssertTrue(sent.contains(#""action":"approve""#)); XCTAssertEqual(m.toast, "Added to main."); XCTAssertEqual(m.lastDone, "task:9")
    }
    func testSaysWhereAnAgentIs() throws {
        let read = { (more: String) in try JSONDecoder().decode(Job.self, from: Data(#"{"state":"review","lands":"local","branch":"main","since":0,"plan":[],"steps":[],"summary":"","options":[],"checks":[],"files":[],"careful":[],"tree":"","unsaved":0\#(more)}"#.utf8)) }
        let old = try read(""); XCTAssertNil(old.stage); XCTAssertEqual(old.headline, "Ready to review"); XCTAssertEqual(old.spent(5), "", "an older Mac doesn't say how long it took")
        var j = try read(#","stage":"yours","worked":1320000,"verdict":{"tone":"good","text":"Docket saw both checks pass."},"log":[{"at":1,"text":"a","kind":"look"},{"at":2,"text":"b","kind":"make"}]"#)
        XCTAssertEqual(j.part, 3); XCTAssertEqual([0, 1, 2].map(j.did), [true, true, false], "a part it skipped isn't shown as done"); XCTAssertEqual(j.spent(0), "Took 22 min"); XCTAssertEqual(j.tone, "good")
        j.state = "question"; XCTAssertEqual(j.part, 1); XCTAssertEqual(j.tone, "look"); j.state = "waiting"; j.stage = "line"; j.place = 2; XCTAssertEqual(j.part, -1); XCTAssertEqual(j.headline, "Number 2 in line"); j.state = "working"; j.stage = "check"; j.worked = 0; XCTAssertEqual(j.headline, "Checking its work"); XCTAssertEqual(j.spent(120_000), "2 min so far")
    }
    func testSaysWhyAnAgentCouldNotStart() async { Stub.answer = { _ in (200, #"{"note":"Pick a project first."}"#) }; let m = mac(); let ok = await m.add("x", give: true); XCTAssertTrue(ok); XCTAssertEqual(m.toast, "Added. Pick a project first.") }
    func testReadsTheChanges() async { nonisolated(unsafe) var asked = ""; Stub.answer = { asked = $0.url!.absoluteString; return (200, #"{"files":[{"path":"a b.js","text":"+x"}]}"#) }; let m = mac(); let d = await m.diff("task:9"); XCTAssertEqual(d?.first?.text, "+x"); XCTAssertTrue(asked.contains("key=task")) }
    func testOnlyTrustsTheMacItMet() { let p = Pin(); XCTAssertTrue(p.allow("one")); XCTAssertTrue(p.allow("one")); XCTAssertFalse(p.allow("two")); XCTAssertTrue(p.refused); XCTAssertEqual(p.known, "one"); p.known = nil; XCTAssertTrue(p.allow("two")) }
    private func item(_ key: String, _ kind: String, _ group: String, _ more: String = "") -> String { #"{"key":"\#(key)","kind":"\#(kind)","group":"\#(group)","title":"T","project":"","why":"","at":1\#(more)}"# }
    func testWhatYouCanHandOver() throws {
        let read = { (j: String) in try JSONDecoder().decode(Item.self, from: Data(j.utf8)) }, issue = try read(item("linear:a", "issue", "next", #","issue":{"id":"a","name":"HAR-1","url":"https://linear.app/x"}"#)), more = try read(item("linear:more", "issue", "next", #","links":[]"#)), task = try read(item("task:a", "task", "next"))
        XCTAssertTrue(issue.canGive); XCTAssertFalse(issue.canFinish, "finishing an issue has its own button, so a tap can't do it by accident"); XCTAssertFalse(more.canGive); XCTAssertTrue(task.canGive && task.canFinish); XCTAssertFalse(try read(item("claude:a", "session", "need")).canGive)
    }
    func testHidingAnIssueSaysItIsStillOpen() async throws { Stub.answer = { _ in (200, "{}") }; let m = mac(), i = try JSONDecoder().decode(Item.self, from: Data(item("linear:a", "issue", "next").utf8)); await m.done(i); XCTAssertTrue(m.toast?.contains("still open in Linear") == true); XCTAssertEqual(m.finished, 1) }
    private func at(_ s: String) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)! }
    private func ms(_ s: String) -> Double { at(s).timeIntervalSince1970 * 1000 }
    func testHearsDatesLikeTheMac() {
        let now = at("2026-12-24 10:00"), h = Reader.hear("pay rent every month on the 1st", now: now); XCTAssertEqual(h, Heard(text: "pay rent", due: ms("2027-01-01 09:00"), every: "month", area: "Money"))
        XCTAssertEqual(Reader.hear("call the bank tomorrow 9am", now: now)?.due, ms("2026-12-25 09:00")); XCTAssertNil(Reader.hear("show today on the widget", now: now)?.due)
    }
    func testWorksAwayFromTheMacAndTellsItLaterInOrder() async {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json"); defer { try? FileManager.default.removeItem(at: file) }
        Stub.answer = { _ in (200, self.json) }; let m = mac(Shelf(file: file)); await m.look(); Stub.away = true
        let ok = await m.add("call mom tomorrow 9am"); XCTAssertTrue(ok); let mine = m.state!.items.first { $0.title == "call mom" }; XCTAssertEqual(mine?.area, "People"); XCTAssertNotNil(mine?.due)
        await m.done(m.state!.items.first { $0.key == "task:2" }!); XCTAssertEqual(m.state?.group("done").map(\.key), ["task:2"]); XCTAssertEqual(m.waiting, 2); let no = await m.act("task:2", "give"); XCTAssertFalse(no, "agents need the Mac")
        // Closed and opened again, still away.
        let n = mac(Shelf(file: file)); XCTAssertEqual(n.waiting, 2); XCTAssertTrue(n.state!.items.contains { $0.title == "call mom" })
        nonisolated(unsafe) var sent: [String] = []; Stub.away = false; Stub.answer = { sent.append($0.url!.path + " " + self.body($0)); return (200, self.json) }; await n.look()
        XCTAssertEqual(sent.map { $0.prefix { $0 != " " } }, ["/api/tasks", "/api/act", "/api/state"]); XCTAssertTrue(sent[0].contains(String(mine!.key.dropFirst(5)))); XCTAssertTrue(sent[0].contains("typed")); XCTAssertEqual(n.waiting, 0)
    }
    func testUndoAwayFromTheMacSendsNothing() async { Stub.answer = { _ in (200, self.json) }; let m = mac(); await m.look(); Stub.away = true; await m.done(m.state!.items.first { $0.key == "task:2" }!); XCTAssertEqual(m.waiting, 1); await m.undo(); XCTAssertEqual(m.waiting, 0); XCTAssertEqual(m.state?.group("next").map(\.key), ["task:2"]) }
    func testANoFromTheMacDoesNotBlockTheRest() async { Stub.answer = { _ in (200, self.json) }; let m = mac(); await m.look(); Stub.away = true; await m.done(m.state!.items.first { $0.key == "task:2" }!); _ = await m.add("x"); Stub.away = false; Stub.answer = { $0.url!.path == "/api/act" ? (400, #"{"error":"Already gone."}"#) : (200, self.json) }; await m.look(); XCTAssertEqual(m.waiting, 0); XCTAssertEqual(m.toast, "Already gone."); XCTAssertNil(m.trouble) }
    private func list(_ items: [String]) throws -> ListState { try JSONDecoder().decode(ListState.self, from: Data("{\"now\":1,\"items\":[\(items.joined(separator: ","))],\"runs\":[],\"projects\":[],\"sources\":{}}".utf8)) }
    func testRemindersRingFromThePhone() throws {
        let now = ms("2026-12-24 10:00"), hour = 3_600_000.0, s = try list([item("task:a", "task", "next", ",\"due\":\(now + hour)"), item("task:b", "task", "next", ",\"due\":\(now + 2 * hour),\"every\":\"day\""), item("task:c", "task", "need", ",\"due\":\(now - hour)"), item("task:d", "task", "done", ",\"due\":\(now + hour)"), item("task:e", "task", "next")])
        let r = Bell.rings(s, now: now); XCTAssertEqual(r.prefix(3).map(\.key), ["task:a", "task:b", "task:c"]); XCTAssertEqual(r.filter { $0.key == "task:b" }.count, 7); XCTAssertEqual(r.first { $0.key == "task:c" }?.at, now + 23 * hour, "it asks again tomorrow"); XCTAssertEqual(Set(r.map(\.key)).count, 3)
        XCTAssertEqual(s.fresh(now + 90 * 60_000).group("need").map(\.key), ["task:a", "task:c"])
    }
    func testAnswersAReminderFromTheLockScreen() async {
        nonisolated(unsafe) var sent = ""; Stub.answer = { sent = self.body($0); return (200, "{}") }; let m = mac(), b = Bell(m, live: false); await b.answer("done", "task:9", 1_798_000_000_000); XCTAssertTrue(sent.contains(#""action":"done""#) && sent.contains("1798000000000"), sent)
        await b.answer("tomorrow", "task:9", 1); XCTAssertTrue(sent.contains("@\(Int(Soon.tomorrow.date().timeIntervalSince1970 * 1000))"), sent); await b.answer("com.apple.UNNotificationDefaultActionIdentifier", "task:9", 1); XCTAssertEqual(m.opened, "task:9")
    }
    func testTheTimesYouPick() { let now = at("2026-12-24 20:00"); XCTAssertEqual(Soon.tonight.date(now), at("2026-12-24 21:00")); XCTAssertEqual(Soon.tomorrow.date(now), at("2026-12-25 09:00")); XCTAssertEqual(Soon.week.date(now), at("2026-12-28 09:00")); XCTAssertEqual(Soon.week.date(at("2026-12-28 08:00")), at("2027-01-04 09:00")) }
    func testYourDayInOrderAndNothingTwice() throws {
        let j = ##"{"calendar":true,"mornings":false,"hours":"","jobs":[],"events":[{"id":"1","title":"Call","from":200,"to":300,"allDay":false,"busy":true,"calendar":"Home","color":"#ff0000"},{"id":"2","title":"Write","from":100,"to":150,"allDay":false,"busy":true,"calendar":"Home","color":"","mine":"b1"},{"id":"3","title":"Trip","from":0,"to":900,"allDay":true,"busy":false,"calendar":"Home","color":""}],"blocks":[{"id":"b1","task":"t","title":"Write","from":100,"to":150,"why":"","state":"on"}]}"##
        let d = try JSONDecoder().decode(Day.self, from: Data(j.utf8)); XCTAssertEqual(d.slots(0, 1000).map(\.title), ["Trip", "Write", "Call"]); XCTAssertEqual(d.slots(160, 1000).map(\.title), ["Trip", "Call"]); XCTAssertEqual(d.slots(0, 1000)[1].task, "t")
        XCTAssertEqual(Day.length(45 * 60000), "45 min"); XCTAssertEqual(Day.length(90 * 60000), "1 hr 30 min"); let (a, b) = Day.span("2026-12-24"); XCTAssertEqual(b - a, 86_400_000); XCTAssertEqual(Words.day(a + 43_200_000, now: at("2026-12-24 20:00")), "Today")
    }
    func testShortTimes() { XCTAssertEqual(Words.short("2:00\u{202F}PM"), "2\u{202F}PM"); XCTAssertEqual(Words.short("2:15 PM"), "2:15 PM"); XCTAssertEqual(Words.short("14:00"), "14:00") }
    func testReadsAGoal() throws { let g = ##"{"id":"a","title":"Ten customers","text":"t","area":"Business","by":5,"state":"on","why":"","note":"","draft":[],"at":1,"measure":{"what":"customers","start":2,"target":10,"now":6,"log":[{"at":1,"n":6}]},"progress":0.5,"steps":2,"finished":1,"proved":0,"late":0,"next":"x","keys":["task:a"]}"##, s = try JSONDecoder().decode(ListState.self, from: Data("{\"now\":1,\"items\":[],\"runs\":[],\"projects\":[],\"sources\":{},\"goals\":[\(g)]}".utf8)); XCTAssertEqual(s.goals?.first?.key, "goal:a"); XCTAssertEqual(s.goals("Business").count, 1); XCTAssertEqual(s.goals("Home").count, 0) }
    @MainActor func testAListUpdateAtTheVeryMomentCantSilenceAReminder() {
        let have: Set = ["task:a|1000000", "task:b|1000000", "task:a|500", "task:c|9000000"]
        XCTAssertEqual(Set(Bell.stale(have, ["task:c|9000000"], ["task:a"], 1_001_000)), ["task:b|1000000", "task:a|500"])
    }
    func testAnEmailIsATaskYouAnswerYourself() throws {
        let i = try JSONDecoder().decode(Item.self, from: Data(#"{"key":"task:a","kind":"task","group":"next","title":"Reply to Dana","project":"","why":"From Dana Reyes","at":1,"mail":{"from":"Dana Reyes","subject":"Venue dates","url":"https://mail.google.com/mail/#all/a","want":"Two dates"}}"#.utf8))
        XCTAssertEqual(i.mail?.from, "Dana Reyes"); XCTAssertTrue(i.canFinish); XCTAssertFalse(i.canGive, "an agent never gets someone else's email")
    }
    // MARK: the daily loop
    private func day(_ items: [String], _ loop: String, now: Double, goals: String = "") throws -> ListState { try JSONDecoder().decode(ListState.self, from: Data("{\"now\":\(now),\"items\":[\(items.joined(separator: ","))],\"runs\":[],\"projects\":[],\"sources\":{},\"goals\":[\(goals)],\"loop\":\(loop)}".utf8)) }
    private func loop(_ picks: [(String, String, String)], at: Double = 0, open: Bool = false, closed: Bool = false, day: String = "2026-12-24") -> String { "{\"day\":\"\(day)\",\"picks\":[\(picks.map { "{\"slot\":\"\($0.0)\",\"key\":\"\($0.1)\",\"title\":\"T\",\"state\":\"\($0.2)\"}" }.joined(separator: ","))],\"hour\":20,\"at\":\(at),\"open\":\(open),\"closed\":\(closed),\"week\":[{\"day\":\"2026-12-24\",\"on\":true}],\"results\":[{\"goal\":\"g\",\"title\":\"G\",\"before\":0.5,\"after\":0.6,\"now\":\"6 of 10\",\"today\":\"Up 1\",\"moved\":true,\"left\":\"4 to go\",\"on\":true}]}" }
    private let three = [("goal", "task:a", "open"), ("work", "task:b", "open"), ("claude", "task:c", "open")]
    func testTodayIsThreeThingsAndTheCardMovesDown() throws {
        let now = ms("2026-12-24 10:00"), items = [item("task:a", "task", "next"), item("task:b", "task", "next"), item("task:c", "task", "work")], s = try day(items, loop(three, at: now + 1), now: now), find = { (p: Loop.Pick) in s.items.first { $0.key == p.key } }
        XCTAssertEqual(Thread3.now(s.loop!, find)?.key, "task:a"); XCTAssertEqual(Thread3.title(s.loop!, find), "Today"); XCTAssertEqual(s.result("g")?.after, 0.6)
        var l = s.loop!; l.picks[0].state = "some"; XCTAssertEqual(Thread3.now(l, find)?.key, "task:b"); l.picks[1].state = "done"; XCTAssertNil(Thread3.now(l, find)); XCTAssertFalse(Thread3.wraps(s.loop!, find)); XCTAssertEqual(SumCard.said(l), "Two of three done.")
        l.picks[0].state = "moved"; l.picks[1].state = "moved"; XCTAssertEqual(SumCard.said(l), "Nothing today, and that's fine."); l.closed = true; XCTAssertEqual(Thread3.title(l, find), "That's today done.")
    }
    func testTodayIsInFourPlaces() throws {
        let now = ms("2026-12-24 10:00"), late = item("task:late", "task", "need"), plan = item("goal:g", "goal", "need"), undated = item("task:c", "task", "next"), working = item("task:w", "task", "work"), chat = item("chat:x", "session", "need")
        let o = Places(try day([undated, late, plan, working, chat], loop([]), now: now), now: Date(timeIntervalSince1970: now / 1000))
        XCTAssertEqual(o.ask.map(\.key), ["goal:g"], "only what waits for an answer"); XCTAssertEqual(o.todo.map(\.key), ["task:late"]); XCTAssertEqual(o.claude.map(\.key), ["task:w"]); XCTAssertEqual(o.later.map(\.key), ["task:c"]); XCTAssertEqual(o.chats.map(\.key), ["chat:x"], "a chat you haven't opened is not a question")
    }
    func testTheEveningOpensOnThePhoneAndANewDayWaitsForTheMac() throws {
        let now = ms("2026-12-24 19:00"), at = now + 3_600_000, s = try day([item("task:a", "task", "next"), item("day:close", "day", "need")], loop([("goal", "task:a", "open")], at: at), now: now)
        XCTAssertFalse(s.fresh(now).loop!.open); XCTAssertTrue(s.fresh(at + 1).loop!.open); XCTAssertTrue(s.shown("need", nil).isEmpty, "the evening question is on the line, not in the list")
        let next = s.fresh(ms("2026-12-25 08:00")); XCTAssertNil(next.loop); XCTAssertFalse(next.items.contains { $0.key == "day:close" }); XCTAssertNotNil(s.fresh(ms("2026-12-24 23:59")).loop); XCTAssertNil(s.fresh(ms("2026-12-25 02:00")).loop, "the day ends at midnight")
    }
    func testAsksEachEveningEvenWithoutTheMac() throws {
        let now = ms("2026-12-24 10:00"), at = ms("2026-12-24 20:00"), rings = { (l: String) in try Bell.rings(self.day([self.item("task:a", "task", "next")], l, now: now), now: now).map(\.at) }
        XCTAssertEqual(try rings(loop([("goal", "task:a", "open")], at: at)).prefix(2), [at, ms("2026-12-25 20:00")]); XCTAssertEqual(try rings(loop([("goal", "task:a", "done")], at: at, closed: true)).first, ms("2026-12-25 20:00"), "not again tonight"); XCTAssertEqual(try rings(loop([("goal", "task:a", "open")], at: 0)), [], "switched off")
    }
    func testAnswersAwayFromTheMacMoveTheLine() throws {
        let now = ms("2026-12-24 10:00"); var s = try day([item("task:a", "task", "next"), item("task:b", "task", "next")], loop(three), now: now)
        s.apply(Errand(path: "/api/act", body: ["key": "task:a", "action": "done", "value": ""]), now: now); s.apply(Errand(path: "/api/act", body: ["key": "task:b", "action": "when", "value": "@\(Int(ms("2026-12-25 09:00")))"]), now: now); XCTAssertEqual(s.loop?.picks.map(\.state), ["done", "moved", "open"])
        s.apply(Errand(path: "/api/act", body: ["key": "task:b", "action": "when", "value": "@\(Int(now + 3_600_000))"]), now: now); XCTAssertEqual(s.loop?.picks[1].state, "open", "later today is still today")
    }
    func testAPartCountsAndCanBeTakenBack() async throws {
        nonisolated(unsafe) var sent: [String] = []; Stub.answer = { sent.append(self.body($0)); return (200, "{}") }; let m = mac(), i = try JSONDecoder().decode(Item.self, from: Data(item("task:a", "task", "next").utf8))
        await m.part(i); XCTAssertTrue(sent.last!.contains(#""action":"some""#) && sent.last!.contains("day:close")); XCTAssertEqual(m.lastPart, "task:a"); await m.undo(); XCTAssertTrue(sent.last!.contains(#""action":"back""#)); XCTAssertNil(m.lastPart)
    }
    func testTheWeekByDayAndByWho() throws {
        let now = ms("2026-12-24 20:00"), kept = #","job":{"state":"kept","lands":"local","branch":"","since":1,"plan":[],"steps":[],"summary":"","options":[],"checks":[],"files":[],"careful":[],"tree":"","unsaved":0}"#, one = { (k: String, at: String, more: String) in self.item(k, "task", "done", more).replacingOccurrences(of: #""at":1"#, with: "\"at\":\(self.ms(at))") }
        let goal = "{\"id\":\"g\",\"title\":\"G\",\"text\":\"t\",\"area\":\"\",\"by\":\(now + 864_000_000),\"state\":\"on\",\"why\":\"\",\"note\":\"\",\"draft\":[],\"at\":1,\"progress\":0.5,\"steps\":4,\"finished\":2,\"proved\":0,\"late\":0,\"next\":\"\",\"keys\":[],\"trail\":{\"from\":\(ms("2026-12-10 08:00")),\"start\":0,\"target\":4,\"log\":[{\"at\":\(ms("2026-12-12 08:00")),\"n\":1},{\"at\":\(ms("2026-12-23 09:00")),\"n\":2}]}}"
        let s = try day([one("task:a", "2026-12-24 09:00", ""), one("task:b", "2026-12-23 23:59", kept), one("task:c", "2026-12-23 09:00", #","goal":{"id":"g","title":"G"}"#)], loop([]), now: now, goals: goal), all = s.items, d23 = Words.bucket(ms("2026-12-23 12:00")), p = Past(all, s.goals!, day: nil, by: "", now: now)
        XCTAssertEqual(p.bars.count, 7); XCTAssertEqual(p.bars[6], .init(day: Words.bucket(now), you: 1, claude: 0)); XCTAssertEqual(p.bars[5].claude, 1, "one minute to midnight is still that day"); XCTAssertEqual(p.show.map(\.key), ["task:a", "task:b", "task:c"]); XCTAssertEqual(p.moved, [.init(goal: "g", title: "G", what: "steps", from: 1, to: 2)])
        XCTAssertEqual(Past(all, s.goals!, day: d23, by: "claude", now: now).show.map(\.key), ["task:b"]); XCTAssertEqual(Past(all, s.goals!, day: nil, by: "g", now: now).show.map(\.key), ["task:c"]); XCTAssertTrue(Past(all, s.goals!, day: Words.bucket(now), by: "", now: now).moved.isEmpty)
        let w = Way1(s.goals![0], now: now); XCTAssertEqual(w.points.count, 4); XCTAssertEqual(w.points[0].x, 0); XCTAssertEqual(w.points[0].y, 0.92, accuracy: 0.001); XCTAssertEqual(w.last.y, 0.5, accuracy: 0.001); XCTAssertEqual(w.aim?.y ?? 1, 0.08, accuracy: 0.001)
    }
    func testTheWeekAheadByDayKindAndArea() throws {
        let now = ms("2026-12-24 20:00"), d0 = Words.bucket(now), d1 = Words.bucket(ms("2026-12-25 12:00")), old = Words.bucket(ms("2026-12-23 12:00")), t = { (k: String, kind: String, more: String) in "{\"key\":\"\(k)\",\"kind\":\"\(kind)\",\"title\":\"T\",\"from\":\(now + 3_600_000),\"minutes\":30\(more)}" }
        let json = "{\"days\":[{\"day\":\"a\",\"at\":\(old),\"busy\":0,\"items\":[\(t("task:a", "todo", ""))]},{\"day\":\"b\",\"at\":\(d0),\"busy\":30,\"items\":[\(t("cal:x@1", "event", "")),\(t("task:a", "todo", ",\"fit\":5000,\"loose\":true")),\(t("task:gone", "goal", ""))]},{\"day\":\"c\",\"at\":\(d1),\"busy\":0,\"items\":[\(t("task:b", "goal", ""))]}],\"later\":[],\"owed\":[\(t("task:m", "mail", ""))],\"held\":false,\"new\":1}"
        let a = try JSONDecoder().decode(Ahead.self, from: Data(json.utf8)), items = try [item("task:a", "task", "next", #","area":"Home""#), item("task:b", "task", "next"), item("task:m", "task", "next")].map { try JSONDecoder().decode(Item.self, from: Data($0.utf8)) }
        let w = Week(a, items, only: nil, kinds: [], day: nil, now: now); XCTAssertEqual(w.days.map(\.at), [d0, d1], "yesterday is over"); XCTAssertEqual(w.show[0].items.map(\.key), ["cal:x@1", "task:a"], "what's finished is gone"); XCTAssertEqual(w.counts, ["event": 1, "todo": 1, "goal": 1, "mail": 1]); XCTAssertEqual(Week.value(w.fits), "task:a@5000"); XCTAssertFalse(w.tight)
        let k = Week(a, items, only: nil, kinds: ["goal", "mail"], day: nil, now: now); XCTAssertEqual(k.show.map(\.at), [d1]); XCTAssertEqual(k.owed.count, 1); XCTAssertEqual(k.counts["event"], 1, "counts stay, so you can add another")
        let d = Week(a, items, only: nil, kinds: [], day: d1, now: now); XCTAssertEqual(d.show.map(\.at), [d1]); XCTAssertTrue(d.owed.isEmpty); XCTAssertEqual(d.counts, ["goal": 1]); let h = Week(a, items, only: "Home", kinds: [], day: nil, now: now); XCTAssertEqual(h.show.flatMap(\.items).map(\.key), ["task:a"])
        XCTAssertEqual(Words.long(90), "1 hr 30 min"); XCTAssertEqual(Words.long(60), "1 hr"); XCTAssertEqual(Words.long(5), "5 min")
    }
    func testTheConversationTakesYouThereOnlyForANewAnswer() throws {
        let t = try JSONDecoder().decode(Talk.self, from: Data(#"{"busy":false,"said":[{"id":"1","who":"you","text":"goals","at":1},{"id":"2","who":"docket","text":"Here","at":2,"show":"goals","did":[{"text":"Moved it","key":"task:a"}],"undo":true}]}"#.utf8))
        XCTAssertEqual(Spot("soon:2026-12-26")?.filter, "2026-12-26"); XCTAssertEqual(Spot("area:Health")?.only, "Health"); XCTAssertEqual(Spot("project:atlas")?.only, "#atlas"); XCTAssertEqual(Spot("agents")?.filter, "claude"); XCTAssertNil(Spot("task:a")); XCTAssertNil(Spot("goal:a"))
        XCTAssertEqual(t.goes(after: "1"), "goals"); XCTAssertNil(t.goes(after: "2")); XCTAssertEqual(t.said[1].did?.first?.key, "task:a")
    }
}
