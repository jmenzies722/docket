import Foundation

struct Link: Codable, Hashable { var label: String; var note: String; var url: String; var bad: Bool? }
struct Item: Codable, Hashable, Identifiable {
    var key: String, kind: String, group: String, title: String, project: String, why: String, at: Double
    var quote: String?, ask: String?, branch: String?, links: [Link]?, note: String?, started: Bool?, session: String?, job: Job?, issue: Issue?, mail: Mail?
    /// When it comes back to you, how often, which part of your life it's in, the goal it's a step of, who does it, and what proves it's done.
    var due: Double?, every: String?, area: String?, goal: GoalLink?, who: String?, check: String?, proof: String?, number: String?, prep: Prep?, cal: CalLink?
    var id: String { key }
    var isIssue: Bool { kind == "issue" && links == nil }
    var isOpen: Bool { kind == "task" && job == nil && (group == "next" || group == "need") }
    var canFinish: Bool { isOpen && number == nil }
    var canGive: Bool { (canFinish && every == nil && mail == nil) || (isIssue && group == "next") }
    /// Research and writing, which Claude does in a folder of its own instead of a project.
    var isDesk: Bool { kind == "task" && project.isEmpty && area != "Code" }
    var dueNow: Bool { isOpen && group == "need" }
}
/// What Claude got ready, so starting is easy.
struct Prep: Codable, Hashable { struct Card: Codable, Hashable { var front: String; var back: String }; var day: String, state: String, small: String, minutes: Double, finishes: Bool, cards: [Card], text: String, why: String; var ready: Bool { state == "ready" } }
/// Today as a loop: three things, then a minute in the evening. Worked out on the Mac.
struct Loop: Codable, Hashable {
    struct Pick: Codable, Hashable { var slot: String, key: String, title: String, state: String; var good: Bool { state == "done" || state == "some" } }
    struct Number: Codable, Hashable { var goal: String, title: String, what: String, now: Double, target: Double }
    struct Showed: Codable, Hashable { var day: String; var on: Bool }
    struct Next: Codable, Hashable { var title: String; var minutes: Double }
    var day: String, picks: [Pick], hour: Double, at: Double, open: Bool, closed: Bool, number: Number?, week: [Showed], next: Next?, results: [Moved]
}
/// What today did for one goal, in your own numbers.
struct Moved: Codable, Hashable, Identifiable { var goal: String, title: String, before: Double, after: Double, now: String, today: String, moved: Bool, left: String, on: Bool; var id: String { goal } }
struct GoalLink: Codable, Hashable { var id: String; var title: String }
struct Step: Codable, Hashable { var text: String; var who: String; var due: Double; var done: String; var every: String?; var project: String; /** The task it became, when it was started before the rest. */ var task: String? }
struct Goal: Codable, Hashable, Identifiable {
    struct Point: Codable, Hashable { var at: Double; var n: Double }
    struct Measure: Codable, Hashable { var what: String; var start: Double; var target: Double; var now: Double; var log: [Point] }
    var id: String, title: String, text: String, area: String, by: Double, state: String, why: String, note: String, draft: [Step], at: Double, measure: Measure?, progress: Double, steps: Int, finished: Int, proved: Int, late: Int, next: String, keys: [String], trail: Trail?
    /// Every number so far, and where it's going.
    struct Trail: Codable, Hashable { var from: Double, start: Double, target: Double, log: [Point] }
    var key: String { "goal:" + id }
}
/// The email a task came from.
struct Mail: Codable, Hashable { var from: String; var subject: String; var url: String; var want: String }
struct Issue: Codable, Hashable { var id: String; var name: String; var url: String }
struct Check: Codable, Hashable { var what: String; var command: String; var proof: String; var output: String? }
struct Change: Codable, Hashable, Identifiable { var path: String; var add: Int; var del: Int; var how: String; var id: String { path } }
/// One thing an agent did. `ok` is set on a check once it ends.
struct Did: Codable, Hashable { var at: Double; var text: String; var kind: String; var ok: Bool? }
/// What Docket itself can say about finished work.
struct Verdict: Codable, Hashable { var tone: String; var text: String }
struct Job: Codable, Hashable {
    var state: String, lands: String, branch: String, since: Double, plan: [String], steps: [String], summary: String, options: [String], checks: [Check], files: [Change], careful: [String], tree: String, unsaved: Int, url: String?, desk: Bool?
    /// Nil from a Mac that doesn't send these yet.
    var stage: String?, log: [Did]?, worked: Double?, place: Int?, limit: Double?, verdict: Verdict?
}
struct Give: Codable, Hashable { var lands: String; var branch: String; var main: String; var github: Bool; var unsaved: Int }
struct Diff: Codable { var path: String; var text: String }
/// Something on your calendar. `mine` is a block Docket put there.
/// The thing on your calendar this gets you ready for.
struct CalLink: Codable, Hashable { var id: String, title: String, from: Double }
struct CalEvent: Codable, Hashable, Identifiable { var id: String, title: String, from: Double, to: Double, allDay: Bool, busy: Bool, calendar: String, color: String, mine: String? }
struct Block: Codable, Hashable, Identifiable { var id: String, task: String, title: String, from: Double, to: Double, why: String, state: String, wrong: String? }
struct Idea: Codable, Hashable { var text: String, who: String, due: Double, why: String, area: String, task: String? }
struct DayPlan: Codable, Hashable { var day: String, state: String, at: Double, note: String, why: String, blocks: [Block], ideas: [Idea] }
struct Day: Codable, Hashable { struct Clash: Codable, Hashable { var what: String, at: Double, event: String }; var calendar: Bool, events: [CalEvent], plan: DayPlan?, blocks: [Block], jobs: [Block], mornings: Bool, hours: String, clash: Clash? }
struct Run: Codable, Hashable { var key: String; var from: Double; var to: Double; var state: String; var title: String }
struct Project: Codable, Hashable { var name: String; var color: String; var give: Give? }
struct Source: Codable, Hashable { var ok: Bool; var note: String }
struct Gone: Codable, Hashable, Identifiable { var key: String, title: String, at: Double, goal: Bool, steps: Int; var id: String { key } }
struct ListState: Codable, Equatable {
    var now: Double, items: [Item], runs: [Run], projects: [Project], sources: [String: Source], goals: [Goal]?, areas: [String]?, auto: Bool?, day: Day?, gone: [Gone]?, loop: Loop?, ahead: Ahead?, talk: Talk?
    func result(_ goal: String) -> Moved? { loop?.results.first { $0.goal == goal } }
    func pick(_ key: String) -> Loop.Pick? { loop?.picks.first { $0.key == key } }
    func group(_ g: String) -> [Item] { items.filter { $0.group == g } }
    /// The list as it stands at `now`, for a phone that can't see the Mac: what came due since then needs you.
    func fresh(_ now: Double) -> ListState { var s = self; s.now = now; for n in s.items.indices where s.items[n].isOpen && s.items[n].group == "next" && (s.items[n].due ?? .infinity) <= now { s.items[n].group = "need"; s.items[n].why = "Due now" }
        // The evening opens here too. A new day waits for the Mac, which is the one that picks.
        if let l = s.loop { if l.day != Words.iso(Words.start(Date(timeIntervalSince1970: now / 1000))) { s.loop = nil; s.items.removeAll { $0.key == "day:close" } } else if l.at > 0, l.at <= now, !l.closed, !l.picks.isEmpty { s.loop!.open = true } }
        return s }
}
struct Reply: Codable { var state: ListState?; var error: String?; var key: String?; var said: String?; var note: String?; var files: [Diff]?; var task: Added?; var goal: String? }
struct Added: Codable { var id: String; var project: String }

enum Words {
    static func need(_ n: Int) -> String {
        let w = ["Nothing needs", "One thing needs", "Two things need", "Three things need", "Four things need", "Five things need", "Six things need", "Seven things need", "Eight things need", "Nine things need"]
        return (n < w.count ? w[n] : "\(n) things need") + " you."
    }
    static let every = ["day": "every day", "weekday": "every weekday", "week": "every week", "month": "every month"]
    static func count(_ n: Int, _ w: String) -> String { "\(n) \(w)\(n == 1 ? "" : "s")" }
    static func long(_ min: Double) -> String { let m = Int(min.rounded()), h = m / 60, r = m % 60; return [h > 0 ? "\(h) hr" : "", r > 0 || h == 0 ? "\(r) min" : ""].filter { !$0.isEmpty }.joined(separator: " ") }
    static func num(_ n: Double) -> String { n.formatted(.number.precision(.fractionLength(0...1))) }
    static func date(_ ms: Double) -> String { Date(timeIntervalSince1970: ms / 1000).formatted(.dateTime.month(.abbreviated).day()) }
    static func clock(_ ms: Double) -> String { short(Date(timeIntervalSince1970: ms / 1000).formatted(date: .omitted, time: .shortened)) }
    /// "2 PM" says it as well as "2:00 PM". Where the clock has 24 hours, 14:00 stays 14:00.
    static func short(_ s: String) -> String { s.contains(where: \.isLetter) ? s.replacingOccurrences(of: ":00", with: "") : s }
    /// Your day starts at 5 AM, as on the Mac.
    static func start(_ d: Date, _ c: Calendar = .current) -> Date { let e = c.component(.hour, from: d) < 5 ? c.date(byAdding: .day, value: -1, to: d)! : d; return c.date(bySettingHour: 5, minute: 0, second: 0, of: e)! }
    static func iso(_ d: Date, _ c: Calendar = .current) -> String { let p = c.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!) }
    /// The start of the day a moment belongs to, in the same milliseconds.
    static func bucket(_ ms: Double) -> Double { start(Date(timeIntervalSince1970: ms / 1000)).timeIntervalSince1970 * 1000 }
    static let small = ["No", "One", "Two", "Three"]
    static func day(_ ms: Double, now: Date = .now, _ c: Calendar = .current) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000), n = c.dateComponents([.day], from: c.startOfDay(for: start(now, c)), to: c.startOfDay(for: start(d, c))).day ?? 0
        return n == 0 ? "Today" : n == 1 ? "Tomorrow" : n == -1 ? "Yesterday" : n > 1 && n < 7 ? d.formatted(.dateTime.weekday(.wide)) : date(ms)
    }
    static func working(_ n: Int) -> String { n == 0 ? "No agents are working right now." : n == 1 ? "1 agent is working." : "\(n) agents are working." }
    static func ago(_ ms: Double, now: Date = .now) -> String {
        guard ms > 0 else { return "" }; let m = Int((now.timeIntervalSince1970 - ms / 1000) / 60)
        return m < 2 ? "just now" : m < 60 ? "\(m) min ago" : m < 1440 ? "\(Int((Double(m) / 60).rounded())) hr ago" : m < 2880 ? "yesterday" : "\(Int((Double(m) / 1440).rounded())) days ago"
    }
}

/// The day line, worked out once here so it can be tested without drawing anything. Matches the Mac.
struct DayLine: Equatable {
    struct Bar: Equatable, Identifiable { var id: Int; var key: String; var x: Double; var w: Double; var lane: Int; var state: String }
    struct Tick: Equatable { var x: Double; var name: String }
    var bars: [Bar] = [], lanes = 0, ticks: [Tick] = []
    init(runs: [Run], now: Double, calendar: Calendar = .current) {
        guard !runs.isEmpty else { return }; let hour = 3_600_000.0, from = min(now - 3 * hour, runs.map(\.from).min()!), x = { (t: Double) in (min(t, now) - from) / (now - from) }
        var ends: [Double] = [], of: [String: Int] = [:]
        for r in runs.sorted(by: { $0.from < $1.from }) where of[r.key] == nil {
            let mine = runs.filter { $0.key == r.key }, a = mine.map(\.from).min()!, b = mine.map(\.to).max()!
            if let i = ends.firstIndex(where: { $0 < a - (now - from) * 0.02 }) { ends[i] = b; of[r.key] = i } else if ends.count < 5 { of[r.key] = ends.count; ends.append(b) } else { of[r.key] = 4; ends[4] = max(ends[4], b) }
        }
        lanes = ends.count; bars = runs.enumerated().map { Bar(id: $0, key: $1.key, x: x($1.from), w: x($1.to) - x($1.from), lane: of[$1.key]!, state: $1.state) }
        let step = [1, 2, 3, 4, 6].first { (now - from) / hour / Double($0) <= 4.5 } ?? 6
        var d = calendar.dateInterval(of: .hour, for: Date(timeIntervalSince1970: from / 1000))!.start
        while d.timeIntervalSince1970 * 1000 < now { let ms = d.timeIntervalSince1970 * 1000, h = calendar.component(.hour, from: d); if ms >= from, h % step == 0, x(ms) > 0.04, x(ms) < 0.84 { ticks.append(Tick(x: x(ms), name: h == 0 ? "12 AM" : h == 12 ? "Noon" : "\(h % 12) \(h < 12 ? "AM" : "PM")")) }; d += 3600 }
    }
}

/// Just enough formatting to read an agent's reply on a phone.
enum Passage: Equatable {
    case text(String), head(String), item(String, String), code(String), table([[String]])
    static func read(_ s: String) -> [Passage] {
        var out: [Passage] = [], para: [String] = [], code: [String]? = nil, table: [[String]] = []
        func flush() { if !para.isEmpty { out.append(.text(para.joined(separator: "\n"))); para = [] }; if !table.isEmpty { out.append(.table(table)); table = [] } }
        for raw in s.components(separatedBy: "\n") {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") { if let c = code { out.append(.code(c.joined(separator: "\n"))); code = nil } else { flush(); code = [] }; continue }
            if code != nil { code!.append(raw); continue }
            if l.isEmpty { flush() } else if l.hasPrefix("|") { if !para.isEmpty { flush() }; if l.allSatisfy({ "|:- ".contains($0) }) { continue }; table.append(l.trimmingCharacters(in: ["|"]).components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }) }
            else if let m = l.firstMatch(of: /^#{1,6} (.+)$/) { flush(); out.append(.head(String(m.1))) }
            else if let m = l.firstMatch(of: /^[-*] (.+)$/) { flush(); out.append(.item("•", String(m.1))) }
            else if let m = l.firstMatch(of: /^(\d+)\. (.+)$/) { flush(); out.append(.item("\(m.1).", String(m.2))) }
            else { para.append(l) }
        }
        if let c = code { out.append(.code(c.joined(separator: "\n"))) }; flush(); return out
    }
}
/// The next seven days as one line: calendar, mail, goal steps, to-dos and what Claude does. Worked out on the Mac.
struct Ahead: Codable, Hashable {
    struct Thing: Codable, Hashable, Identifiable { var key: String, kind: String, title: String, from: Double, to: Double?, minutes: Double, color: String?, allDay: Bool?, loose: Bool?, fit: Double?, over: String?, help: String?; var id: String { key }; var event: Bool { kind == "event" } }
    struct Day: Codable, Hashable, Identifiable { var day: String, at: Double, busy: Double, items: [Thing]; var id: Double { at } }
    struct Mail: Codable, Hashable { var at: Double }
    var days: [Day], later: [Thing], owed: [Thing], mail: Mail?, held: Bool
}
/// What you and Docket said. It lives on the Mac, so both screens show the same conversation.
struct Talk: Codable, Hashable {
    struct Did: Codable, Hashable { var text: String, key: String?, bad: Bool? }
    struct To: Codable, Hashable { var text: String, key: String }
    struct Said: Codable, Hashable, Identifiable { var id: String, who: String, text: String, at: Double, did: [Did]?, undone: Bool?, undo: Bool?, wait: [String]?, show: String?, to: [To]?, bad: Bool? }
    var busy: Bool, said: [Said]
    /// Where an answer you were waiting for wants to take you.
    func goes(after id: String?) -> String? { guard let l = said.last, l.who == "docket", l.id != id else { return nil }; return l.show }
}
