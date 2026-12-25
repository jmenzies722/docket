import SwiftUI

/// The indigo card everything important sits on.
struct Indigo: View { var body: some View { RoundedRectangle(cornerRadius: 30, style: .continuous).fill(LinearGradient(colors: [.duo(0x5a6ef0, 0x5b6ff2), .duo(0x3c4cc4, 0x4052d2)], startPoint: .topLeading, endPoint: .bottomTrailing)).overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).fill(RadialGradient(colors: [.white.opacity(0.18), .clear], center: .topTrailing, startRadius: 0, endRadius: 260)) }.overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 0.8) }.shadow(color: Color(hex: "#4052d2").opacity(0.35), radius: 16, y: 10) } }
/// Joins one row to the next with a line that runs from circle to circle. It turns green behind you.
struct Strand: ViewModifier {
    var up: Bool?; var down: Bool?; var card = false
    func body(content: Content) -> some View {
        content.background(alignment: .leading) { VStack(spacing: card ? nil : 30) { bit(up); if card { Spacer(minLength: 0) }; bit(down) }.frame(width: 2).padding(.leading, 8).padding(.vertical, card ? -12 : 0).accessibilityHidden(true) }
    }
    @ViewBuilder private func bit(_ on: Bool?) -> some View { let c = on == nil ? Color.clear : on! ? Color.good.opacity(0.75) : .track; if card { c.frame(height: 40) } else { c.frame(maxHeight: .infinity) } }
}
extension View {
    func strand(_ up: Bool?, _ down: Bool?, card: Bool = false) -> some View { modifier(Strand(up: up, down: down, card: card)) }
    /// A goal grows out of its row and shrinks back into it.
    @ViewBuilder func glides(_ k: String?, _ space: Namespace.ID) -> some View { if let k { navigationTransition(.zoom(sourceID: k, in: space)) } else { self } }
}
/// Your three things, then the evening, as one line. The card sits on the one to do now and moves down as you go.
struct Thread3: View {
    @Bindable var mac: Mac; var loop: Loop; var open: (String) -> Void
    private func item(_ p: Loop.Pick) -> Item? { mac.state?.items.first { $0.key == p.key } }
    static func waits(_ p: Loop.Pick, _ i: Item?) -> Bool { guard p.state == "open", let i else { return false }; return i.group != "work" && !["working", "waiting"].contains(i.job?.state ?? "") }
    /// The one to do now. In the evening it only asks about your own two.
    static func now(_ l: Loop, _ find: (Loop.Pick) -> Item?) -> Loop.Pick? { l.closed ? nil : l.picks.first { p in let i = find(p); return waits(p, i) && (!l.open || (p.slot != "claude" && i?.kind == "task" && i?.job == nil)) } }
    static func title(_ l: Loop) -> String { title(l) { p in Mac.shared.state?.items.first { $0.key == p.key } } }
    static func title(_ l: Loop, _ find: (Loop.Pick) -> Item?) -> String {
        let cur = now(l, find), left = l.picks.filter { waits($0, find($0)) }.count
        return l.closed ? "That's today done." : l.open && (cur != nil || l.number != nil) ? "How did today go?" : cur == nil ? "Today is settled." : left == l.picks.count ? "\(Words.small[min(3, left)]) thing\(left == 1 ? "" : "s") today." : "\(Words.small[min(3, left)]) to go."
    }
    var body: some View {
        let l = loop, cur = Self.now(l, item), wrap = l.closed || cur == nil, tail = wrap || l.at > 0
        ForEach(Array(l.picks.enumerated()), id: \.element.slot) { n, p in
            let i = item(p), up = n == 0 ? nil : Optional(l.picks[n - 1].good), down = n < l.picks.count - 1 || tail ? Optional(p.good) : nil
            Group {
                if cur == p, let i { Focus(mac: mac, item: i, open: open, skip: l.open ? nil : { Task { await mac.loop("swap", p.slot) } }, pick: p, ask: l.open).id("card " + p.key).padding(.vertical, 6).strand(up, down, card: true).transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity)).quietRow(top: 4, bottom: 4) }
                else if p.state != "open" || i == nil { Settled(mac: mac, pick: p, item: i, open: open).strand(up, down).quietRow(top: 0, bottom: 0) }
                else if let i { Line(mac: mac, item: i, open: open, up: up, down: down) }
            }
        }
        if wrap { Group { if !l.closed, let n = l.number { NumberCard(mac: mac, number: n) } else { SumCard(mac: mac, loop: l, open: open) } }.padding(.vertical, 6).strand(l.picks.last?.good, nil, card: true).transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity)).quietRow(top: 4, bottom: 6) }
        else if l.at > 0 { Still(mark: "eve", title: l.open ? "Then, what today did" : "Tonight at \(Words.clock(l.at))", note: l.open ? "Your real numbers, and what comes tomorrow" : "One minute: say how it went, and see what moved").strand(l.picks.last?.good, nil).quietRow(top: 0, bottom: 0) }
    }
}
/// A place on the line that you don't press.
struct Still: View { var mark: String; var title: String; var note: String; var body: some View { HStack(spacing: 12) { Ring(group: mark); VStack(alignment: .leading, spacing: 2) { Text(title).font(.callout.weight(.medium)).foregroundStyle(Color.mute); if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Color.faint) } }; Spacer(minLength: 0) }.frame(minHeight: 52).accessibilityElement(children: .combine) } }
/// Your answer stays on the line, and can be taken back.
struct Settled: View {
    @Bindable var mac: Mac; var pick: Loop.Pick; var item: Item?; var open: (String) -> Void
    var body: some View {
        let p = pick, back = item?.due.map { d in let w = Words.day(d); return "Back \(w == "Tomorrow" ? "tomorrow" : w), made smaller." } ?? "Moved, made smaller."
        HStack(spacing: 12) {
            Button { if item != nil { open(p.key) } } label: { HStack(spacing: 12) { Ring(group: p.state == "open" ? "done" : p.state); VStack(alignment: .leading, spacing: 2) { Text(p.title).font(.callout.weight(.medium)).foregroundStyle(Color.mute).lineLimit(1); Text(p.state == "some" ? "You put time in. More tomorrow." : p.state == "moved" ? back : "Done").font(.footnote).foregroundStyle(Color.faint).lineLimit(1) }; Spacer(minLength: 0) }.contentShape(.rect) }.buttonStyle(.plain)
            if item?.kind == "task", p.slot != "claude", mac.state?.loop?.closed == false { Button("Undo") { Task { if p.state == "done" { await mac.act(p.key, "undo") } else { await mac.loop("back", p.key) } } }.buttonStyle(Chip()) }
        }.frame(minHeight: 52)
    }
}
/// One goal and what today did to it, on the indigo card.
struct Toward: View {
    var result: Moved; var quiet = false; var go: () -> Void
    var body: some View {
        let r = result
        Button(action: go) { VStack(alignment: .leading, spacing: 7) {
            if quiet { Color.white.opacity(0.2).frame(height: 0.7).padding(.bottom, 6) }
            HStack(alignment: .firstTextBaseline) { Text(r.title).fontWeight(quiet ? .regular : .semibold).lineLimit(1); Spacer(minLength: 10); Text(r.now).lineLimit(1).layoutPriority(1).contentTransition(.numericText()) }.font(.footnote).foregroundStyle(.white.opacity(quiet ? 0.88 : 1))
            Meter(value: r.after, from: r.before, card: true)
            if !quiet { HStack { Text(r.today).fontWeight(r.moved ? .semibold : .regular).foregroundStyle(r.moved ? Color.mint1 : .white.opacity(0.8)); Spacer(minLength: 10); Text(r.left).foregroundStyle(.white.opacity(0.8)) }.font(.footnote).lineLimit(1) }
        }.contentShape(.rect) }.buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}
/// What today did, in your own numbers. Never points, never a streak.
struct SumCard: View {
    @Bindable var mac: Mac; var loop: Loop; var open: (String) -> Void; @State private var busy = false
    static func said(_ l: Loop) -> String { let n = l.picks.count, d = l.picks.filter(\.good).count; return d == 0 ? "Nothing today, and that's fine." : d == n ? n == 1 ? "Done." : "All \(Words.small[min(3, n)].lowercased()) done." : "\(Words.small[min(3, d)]) of \(Words.small[min(3, n)].lowercased()) done." }
    var body: some View {
        let l = loop
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text(l.closed ? "Today" : "What today did").font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.88)); Spacer(); HStack(spacing: 4) { ForEach(l.week, id: \.day) { d in Text(Self.letter(d.day)).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(d.on ? Color(hex: "#3040b0") : .white.opacity(0.75)).frame(width: 18, height: 18).background(.white.opacity(d.on ? 1 : 0.15), in: .circle) } }.accessibilityElement().accessibilityLabel("You showed up \(l.week.filter(\.on).count) of the last seven days") }
            Text(Self.said(l)).font(.title2.bold()).tracking(-0.4).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            ForEach(l.results.filter(\.on).prefix(3)) { r in Toward(result: r) { open("goal:" + r.goal) } }
            if l.closed, let n = l.next { Text("Tomorrow starts with “\(n.title)”, about \(Words.num(n.minutes)) minutes.").font(.subheadline).foregroundStyle(.white.opacity(0.88)) }
            Button(l.closed ? "Change an answer" : "Finish the day") { busy = true; Task { if await mac.loop(l.closed ? "open" : "close"), !l.closed { mac.finished += 1 }; busy = false } }.buttonStyle(OnCard(strong: !l.closed)).disabled(busy).padding(.top, 2)
        }.padding(20).background { Indigo() }.accessibilityElement(children: .contain)
    }
    static func letter(_ day: String) -> String { let p = day.split(separator: "-").compactMap { Int($0) }; guard p.count == 3, let d = Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) else { return "" }; return d.formatted(.dateTime.weekday(.narrow)) }
}
/// The goal's own number, asked once in the evening.
struct NumberCard: View {
    @Bindable var mac: Mac; var number: Loop.Number; @State private var text = ""; @State private var busy = false; @FocusState private var typing: Bool
    var body: some View {
        let n = number, was = Words.num(n.now)
        VStack(alignment: .leading, spacing: 6) {
            Label(n.title, systemImage: "target").labelStyle(Tight()).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
            Text("How many \(n.what) now?").font(.title2.bold()).tracking(-0.4).foregroundStyle(.white).padding(.top, 6); Text("It was \(was). You're going for \(Words.num(n.target)).").font(.subheadline).foregroundStyle(.white.opacity(0.86))
            HStack(spacing: 8) { TextField("", text: $text, prompt: Text(was).foregroundStyle(.white.opacity(0.6))).keyboardType(.decimalPad).focused($typing).font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(.white).tint(.white).padding(.horizontal, 18).frame(height: 46).background(.white.opacity(0.17), in: .capsule).accessibilityLabel("\(n.what) now"); Button("Save") { save(text) }.buttonStyle(OnCard()).disabled(text.isEmpty).opacity(text.isEmpty ? 0.6 : 1); Button("Still \(was)") { save(String(n.now)) }.buttonStyle(OnCard(strong: false)) }.disabled(busy).padding(.top, 14)
        }.padding(20).background { Indigo() }.accessibilityElement(children: .contain)
    }
    private func save(_ v: String) { busy = true; typing = false; Task { _ = await mac.number(number.goal, v); busy = false } }
}
/// What Claude got ready: the small part, questions to answer from memory, and anything to copy.
struct ReadyBlock: View {
    @Bindable var mac: Mac; var item: Item; @State private var shown: Set<Int> = []
    static func fits(_ i: Item) -> Bool { i.isOpen && i.number == nil && i.mail == nil && i.who != "claude" }
    var body: some View {
        let r = item.prep
        VStack(alignment: .leading, spacing: 12) {
            switch r?.state {
            case "ready":
                Text("Your part, about \(Words.num(r!.minutes)) min").font(.footnote.weight(.semibold)).foregroundStyle(Color.blue)
                Text(r!.small).font(.headline).foregroundStyle(Color.ink)
                ForEach(Array(r!.cards.enumerated()), id: \.offset) { n, c in
                    Button { withAnimation(.snappy) { if shown.remove(n) == nil { shown.insert(n) } } } label: { VStack(alignment: .leading, spacing: 8) { HStack(alignment: .firstTextBaseline, spacing: 10) { Text("\(n + 1)").font(.footnote.weight(.semibold)).foregroundStyle(Color.blue); Text(c.front).font(.callout.weight(.medium)).foregroundStyle(Color.ink); Spacer(minLength: 0); Turn(on: shown.contains(n)) }; if shown.contains(n) { Text(c.back).font(.callout).foregroundStyle(Color.mute).padding(.leading, 20).transition(.opacity) } }.multilineTextAlignment(.leading).padding(14).background(Color.bg.opacity(0.75), in: .rect(cornerRadius: 14)).contentShape(.rect) }.buttonStyle(.plain).accessibilityHint(shown.contains(n) ? "" : "Shows the answer")
                }
                if !r!.text.isEmpty { Prose(text: r!.text) }
                ScrollView(.horizontal) { HStack(spacing: 8) { ask("Make it smaller", "smaller"); ask("Give me a new one", "prep"); if !r!.text.isEmpty { Button("Copy") { UIPasteboard.general.string = r!.text; mac.say("Copied.") }.buttonStyle(Chip()) } } }.scrollIndicators(.hidden).scrollClipDisabled()
            case "thinking": HStack(spacing: 10) { ProgressView(); Text("Claude is getting this ready. It usually takes under a minute.").font(.subheadline).foregroundStyle(Color.mute) }
            case "none": Text("This one is small enough already. Just do it.").font(.subheadline).foregroundStyle(Color.mute)
            case "stuck": Text(r!.why).font(.subheadline).foregroundStyle(Color.mute); ask("Try again", "prep")
            default: Text("Claude can turn this into a small first part, with the questions, draft or checklist ready.").font(.subheadline).foregroundStyle(Color.mute); ask("Get it ready", "prep")
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.action.opacity(0.1), in: .rect(cornerRadius: 20)).onChange(of: r?.small) { shown = [] }
    }
    private func ask(_ t: String, _ a: String) -> some View { Button(t) { Task { await mac.loop(a, item.key) } }.buttonStyle(Chip()) }
}
/// Where a goal has been, and where it's going. Worked out on its own so it can be tested.
struct Way1: Equatable {
    var points: [CGPoint] = [], aim: CGPoint?; var last: CGPoint { points.last ?? .zero }
    init(_ g: Goal, now: Double) {
        guard let t = g.trail else { return }; let day = 86_400_000.0, end = g.state == "done" ? max(g.at, t.from + 1) : g.by > now ? g.by : now + day
        var p = t.log; if (t.log.first?.at ?? .infinity) > t.from { p.insert(.init(at: t.from, n: t.start), at: 0) }; p.append(.init(at: min(now, end), n: p.last!.n))
        let all = p.map(\.n) + [t.start, t.target], hi = all.max()!, lo = all.min()!, y = { (n: Double) in 0.08 + (1 - (n - lo) / (hi == lo ? 1 : hi - lo)) * 0.84 }
        points = p.map { CGPoint(x: min(1, max(0, ($0.at - t.from) / (end - t.from))), y: y($0.n)) }; if g.state == "on", g.by > now { aim = CGPoint(x: 1, y: y(t.target)) }
    }
}
struct Curve: Shape {
    var points: [CGPoint]; var shut = false
    func path(in r: CGRect) -> Path { Path { p in
        guard let a = points.first else { return }; let at = { (c: CGPoint) in CGPoint(x: r.minX + c.x * r.width, y: r.minY + c.y * r.height) }; p.move(to: at(a))
        for (b, c) in zip(points, points.dropFirst()) { let m = (b.x + c.x) / 2; p.addCurve(to: at(c), control1: at(.init(x: m, y: b.y)), control2: at(.init(x: m, y: c.y))) }
        if shut { p.addLine(to: at(.init(x: points.last!.x, y: 1))); p.addLine(to: at(.init(x: a.x, y: 1))); p.closeSubpath() }
    } }
}
struct Road: View {
    var goal: Goal; var up = false; var tiny = false; @State private var drawn = false; @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let w = Way1(goal, now: Mac.now), on = drawn || still || tiny
        VStack(spacing: 6) {
            GeometryReader { g in
                let at = { (c: CGPoint) in CGPoint(x: c.x * g.size.width, y: c.y * g.size.height) }
                ZStack {
                    Curve(points: w.points, shut: true).fill(LinearGradient(colors: [Color.g1.opacity(0.26), .clear], startPoint: .top, endPoint: .bottom)).opacity(on ? 1 : 0)
                    if let a = w.aim { Path { p in p.move(to: at(w.last)); p.addLine(to: at(a)) }.stroke(Color.faint, style: .init(lineWidth: tiny ? 1 : 1.5, lineCap: .round, dash: [tiny ? 2 : 3, tiny ? 3 : 5])).opacity(on ? 1 : 0); if !tiny { Circle().fill(Color.bg).stroke(Color.mute, lineWidth: 2).frame(width: 9, height: 9).position(at(a)) } }
                    Curve(points: w.points).trim(from: 0, to: on ? 1 : 0).stroke(Color.g1, style: .init(lineWidth: tiny ? 1.6 : 2.4, lineCap: .round, lineJoin: .round))
                    Circle().fill(up ? Color.good : .g1).frame(width: tiny ? 5 : 12).background { if !tiny { Circle().fill((up ? Color.good : .g1).opacity(0.22)).frame(width: 26) } }.position(at(w.last)).opacity(on ? 1 : 0)
                }
            }.frame(height: tiny ? 26 : 150)
            if !tiny, let t = goal.trail { GeometryReader { g in ZStack(alignment: .topLeading) {
                if w.last.x > 0.2 { Text(Words.date(t.from)) }; if w.last.x < 0.7 { Text("Today").fixedSize().position(x: max(20, w.last.x * g.size.width), y: 7) }
                Text(goal.state == "done" ? "Reached \(Words.date(goal.at))" : w.aim != nil ? "\(Words.num(t.target)) by \(Words.date(goal.by))" : "Today").frame(maxWidth: .infinity, alignment: .trailing)
            } }.frame(height: 18).font(.caption).foregroundStyle(Color.faint).dynamicTypeSize(...DynamicTypeSize.xLarge) }
        }.onAppear { withAnimation(.easeOut(duration: 0.9).delay(0.15)) { drawn = true } }.accessibilityHidden(true)
    }
}
/// The week behind you, counted by day and by who. Worked out on its own so it can be tested.
struct Past: Equatable {
    struct Bar: Equatable, Identifiable { var day: Double; var you: Int; var claude: Int; var id: Double { day }; var all: Int { you + claude } }
    struct Step: Equatable, Identifiable { var goal: String, title: String, what: String, from: Double, to: Double; var id: String { goal } }
    var bars: [Bar], top: Int, show: [Item], moved: [Step]
    static func claude(_ i: Item) -> Bool { i.job?.state == "kept" || i.kind == "session" }
    static func fits(_ i: Item, _ by: String) -> Bool { by.isEmpty || (by == "you" ? !claude(i) : by == "claude" ? claude(i) : i.goal?.id == by) }
    /// `by` is empty for everything, "you", "claude", or a goal.
    init(_ all: [Item], _ goals: [Goal], day: Double?, by: String, now: Double) {
        let today = Words.bucket(now), days = (0..<7).map { Words.bucket(today - Double(6 - $0) * 86_400_000 + 21_600_000) }, kept = all.filter { Self.fits($0, by) }, of = Dictionary(grouping: kept) { Words.bucket($0.at) }
        bars = days.map { d in let a = of[d] ?? [], c = a.filter(Self.claude).count; return Bar(day: d, you: a.count - c, claude: c) }
        let most = Dictionary(grouping: all) { Words.bucket($0.at) }; top = max(3, days.map { most[$0]?.count ?? 0 }.max() ?? 0); show = (day.map { of[$0] ?? [] } ?? kept).sorted { $0.at > $1.at }
        let from = day ?? days[0], to = day.map { Words.bucket($0 + 108_000_000) } ?? .infinity
        moved = goals.filter { ($0.state == "on" || $0.state == "done") && (["", "you", "claude"].contains(by) || by == $0.id) }.compactMap { g in guard let t = g.trail else { return nil }; let a = t.log.last { $0.at < from }?.n ?? t.start, b = t.log.last { $0.at < to }?.n ?? t.start; return a == b ? nil : Step(goal: g.id, title: g.title, what: g.measure?.what ?? "steps", from: a, to: b) }
    }
}
/// Done: a week you can press. Pick a day, a person or a goal, and everything below follows.
struct DonePage: View {
    @Bindable var mac: Mac; var only: String?; var open: (String) -> Void; @State private var gone = false; @State private var day: Double?; @State private var by = ""
    var body: some View {
        if let s = mac.state {
            let all = s.shown("done", only), goals = s.goals(only), p = Past(all, goals, day: day, by: by, now: s.now), you = p.show.filter { !Past.claude($0) }.count, days = Array(Set(p.show.map { Words.bucket($0.at) })).sorted(by: >)
            Rows(mac: mac) { VStack(alignment: .leading, spacing: 16) { Hero(title: "Done", sub: ""); count(p, you); bars(p); chips(all, goals) } } content: {
                if !p.moved.isEmpty { Head(name: "What it moved"); ForEach(p.moved) { m in Button { open("goal:" + m.goal) } label: { moved(m) }.buttonStyle(.plain).quietRow(top: 0, bottom: 0) } }
                if only == nil, !s.runs.isEmpty, by.isEmpty || by == "claude", day == nil || day == Words.bucket(s.now) { Head(name: "Claude's day so far"); DayView(state: s) { k in if s.items.contains(where: { $0.key == k }) { open(k) } }.quietRow(top: 6, bottom: 4) }
                if p.show.isEmpty { Quiet(text: all.isEmpty ? "Nothing yet. What you and Claude finish shows up here." : "Nothing here \(when).") }
                ForEach(days, id: \.self) { d in let a = p.show.filter { Words.bucket($0.at) == d }; Head(name: name(d), n: a.count); ForEach(a) { Line(mac: mac, item: $0, open: open) } }
                if only == nil, let old = s.gone, !old.isEmpty {
                    Button { withAnimation(.snappy) { gone.toggle() } } label: { HStack { VStack(alignment: .leading, spacing: 2) { Text("Recently deleted").font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text("\(Words.count(old.count, "thing")) you can put back, for 30 days").font(.footnote).foregroundStyle(Color.mute) }; Spacer(); Turn(on: gone) }.frame(minHeight: 52).contentShape(.rect) }.buttonStyle(.plain).accessibilityValue(gone ? "Open" : "Closed").quietRow(top: 14, bottom: 0)
                    if gone { ForEach(old.prefix(30)) { g in HStack(spacing: 12) { VStack(alignment: .leading, spacing: 2) { Text(g.title).font(.callout).foregroundStyle(Color.ink).lineLimit(2); Text((g.goal ? "Goal\(g.steps > 0 ? ", " + Words.count(g.steps, "open step") : ""). " : "") + "Deleted \(Words.ago(g.at))").font(.footnote).foregroundStyle(Color.mute) }; Spacer(minLength: 0); Button("Put back") { Task { await mac.putBack(g.key) } }.buttonStyle(Chip()) }.quietRow(top: 8, bottom: 8) } }
                }
            }.sensoryFeedback(.selection, trigger: day).sensoryFeedback(.selection, trigger: by)
        }
    }
    private var when: String { guard let day else { return "this week" }; let n = name(day); return n == "Today" || n == "Yesterday" ? n.lowercased() : "on \(n)" }
    private func name(_ d: Double) -> String { let n = Words.day(d + 21_600_000); return n == "Today" || n == "Yesterday" ? n : Date(timeIntervalSince1970: d / 1000).formatted(.dateTime.weekday(.wide)) }
    private func count(_ p: Past, _ you: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(p.show.count)").font(.system(size: 46, weight: .bold)).tracking(-1.5).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText()); Text("finished \(when)").font(.callout).foregroundStyle(Color.mute) }.accessibilityElement(children: .combine)
            HStack(spacing: 14) { who("\(you) by you", .g1); who("\(p.show.count - you) by Claude", .g2) }
        }.dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
    private func who(_ t: String, _ c: Color) -> some View { HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 9, height: 9); Text(t).monospacedDigit().foregroundStyle(Color.mute).contentTransition(.numericText()) }.font(.footnote) }
    private func bars(_ p: Past) -> some View {
        HStack(spacing: 4) { ForEach(p.bars) { b in
            let h = { (n: Int) in CGFloat(n) / CGFloat(p.top) * 84 }, on = day == b.day
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.2)) { day = on ? nil : b.day } } label: { VStack(spacing: 6) {
                Text(b.all > 0 ? "\(b.all)" : " ").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText())
                VStack(spacing: 2) { Spacer(minLength: 0); if b.claude > 0 { RoundedRectangle(cornerRadius: 5).fill(Color.g2).frame(height: h(b.claude)) }; if b.you > 0 { RoundedRectangle(cornerRadius: 5).fill(Color.g1).frame(height: h(b.you)) }; Color.track.frame(height: 1.5) }.frame(width: 24, height: 92)
                Text(name(b.day) == "Today" ? "Today" : Date(timeIntervalSince1970: b.day / 1000).formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(on ? .semibold : .regular)).foregroundStyle(on ? Color.blue : .faint).lineLimit(1).minimumScaleFactor(0.8)
            }.padding(.vertical, 8).frame(maxWidth: .infinity).background(on ? Color.action.opacity(0.13) : .clear, in: .rect(cornerRadius: 14)).opacity(day == nil || on ? 1 : 0.5).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("\(name(b.day)): \(Words.count(b.you, "thing")) by you, \(b.claude) by Claude").accessibilityAddTraits(on ? .isSelected : [])
        } }.padding(.horizontal, -6).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    private func chips(_ all: [Item], _ goals: [Goal]) -> some View {
        let some = goals.filter { g in all.contains { $0.goal?.id == g.id } }
        return ScrollView(.horizontal) { HStack(spacing: 8) { ForEach([("", "Everything"), ("you", "You"), ("claude", "Claude")] + some.map { ($0.id, $0.title) }, id: \.0) { k, t in
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.2)) { by = by == k ? "" : k } } label: { HStack(spacing: 6) { Text(t); Text("\(all.filter { Past.fits($0, k) }.count)").monospacedDigit().opacity(0.65) } }.buttonStyle(Chip(on: by == k)).accessibilityAddTraits(by == k ? .isSelected : [])
        } } }.scrollIndicators(.hidden).scrollClipDisabled()
    }
    private func moved(_ m: Past.Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) { Text(m.title).font(.callout.weight(.medium)).foregroundStyle(Color.ink).lineLimit(1); Spacer(minLength: 10); Text(Words.num(m.from)).foregroundStyle(Color.mute); Image(systemName: "arrow.right").font(.caption2.weight(.semibold)).foregroundStyle(Color.faint).accessibilityLabel("to"); Text(Words.num(m.to)).font(.title3.weight(.semibold)).foregroundStyle(Color.good).contentTransition(.numericText()); Text(m.what).foregroundStyle(Color.mute).lineLimit(1) }.font(.footnote).monospacedDigit().frame(minHeight: 46).contentShape(.rect).accessibilityElement(children: .combine)
    }
}
