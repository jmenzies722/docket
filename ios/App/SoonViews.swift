import SwiftUI

/// What's left of the week after you pick a day, a kind or an area. Worked out on its own so it can be tested.
struct Week {
    static let kinds = [("event", "Calendar", "calendar"), ("mail", "Mail", "envelope"), ("goal", "Goals", "target"), ("todo", "To-dos", "circle"), ("agent", "Claude", "sparkles")]
    var days: [Ahead.Day], show: [Ahead.Day], later: [Ahead.Thing], owed: [Ahead.Thing], counts: [String: Int], top: Double, tight: Bool; var fits: [Ahead.Thing] { show.flatMap(\.items).filter { $0.fit != nil } }
    init(_ a: Ahead, _ items: [Item], only: String?, kinds: Set<String>, day: Double?, now: Double) {
        let here = Dictionary(items.map { ($0.key, $0) }) { x, _ in x }, today = Words.bucket(now)
        // What you finished while the Mac was out of reach is gone from here too.
        let place = { (x: Ahead.Thing) in if x.event { return only == nil }; guard let i = here[x.key], i.isOpen else { return false }; return only == nil || (only!.hasPrefix("#") ? i.project == only!.dropFirst() : i.area == only) }, kind = { (x: Ahead.Thing) in kinds.isEmpty || kinds.contains(x.kind) }
        days = a.days.filter { $0.at >= today }.map { d in var d = d; d.items = d.items.filter(place); return d }
        let pool = days.filter { day == nil || $0.at == day }.flatMap(\.items) + (day == nil ? a.owed.filter(place) : []); counts = Dictionary(pool.map { ($0.kind, 1) }, uniquingKeysWith: +); tight = day != nil || only != nil || !kinds.isEmpty
        top = max(240, days.map { $0.items.reduce(0) { $0 + ($1.allDay == true ? 0 : $1.minutes) } }.max() ?? 0)
        days = days.map { d in var d = d; d.items = d.items.filter(kind); return d }; show = days.filter { day == nil || $0.at == day }; if tight, day == nil { show = show.filter { !$0.items.isEmpty } }
        later = day == nil ? a.later.filter { place($0) && kind($0) } : []; owed = day == nil ? a.owed.filter { place($0) && kind($0) } : []
    }
    static func value(_ a: [Ahead.Thing]) -> String { a.compactMap { x in x.fit.map { "\(x.key)@\(Int($0))" } }.joined(separator: ",") }
    static func name(_ at: Double) -> String { let n = Words.day(at + 21_600_000); return n == "Today" || n == "Tomorrow" ? n : Date(timeIntervalSince1970: at / 1000).formatted(.dateTime.weekday(.wide)) }
}
/// Upcoming: press a day or a kind, or both, and the rest steps aside.
struct SoonPage: View {
    @Bindable var mac: Mac; var only: String?; @Binding var jump: String?; var open: (String) -> Void; @State private var day: Double?; @State private var kinds: Set<String> = []; @State private var late = false; @State private var full: Set<Double> = []
    var body: some View {
        if let s = mac.state, let a = s.ahead {
            let w = Week(a, s.items, only: only, kinds: kinds, day: day, now: s.now)
            Rows(mac: mac) { VStack(alignment: .leading, spacing: 14) { Hero(title: "Upcoming", sub: next(a)); bars(w); chips(w, a) } } content: {
                if !w.tight { noticed(s, a, w) }
                if !w.owed.isEmpty { head("Waiting for your answer", at: nil, note: "", first: true); ForEach(w.owed) { SoonRow(mac: mac, x: $0, item: item($0), last: $0 == w.owed.last, open: open) } }
                else if kinds.contains("mail"), let m = a.mail, day == nil { HStack(spacing: 10) { Text("Nobody is waiting for an answer. Checked \(Words.ago(m.at).lowercased()).").font(.footnote).foregroundStyle(Color.mute); Spacer(minLength: 0); Button("Check") { Task { if await mac.act("day:ahead", "mail") { mac.say("Looking through your mail…") } } }.buttonStyle(Chip()) }.quietRow(top: 6, bottom: 6) }
                ForEach(Array(w.show.enumerated()), id: \.element.id) { n, d in
                    let all = day != nil || full.contains(d.at) || d.items.count <= 6, some = all ? d.items : Array(d.items.prefix(5)), end = n == w.show.count - 1
                    head(Week.name(d.at), at: d.at, note: d.items.isEmpty ? "Free" : d.busy > 0 && (kinds.isEmpty || kinds.contains("event")) ? "\(Words.long(d.busy)) of meetings" : "", first: n == 0, last: end && d.items.isEmpty, fits: d.items.filter { $0.fit != nil })
                    ForEach(some) { x in SoonRow(mac: mac, x: x, item: item(x), last: end && all && x == some.last, open: open) }
                    if !all { Button("Show \(d.items.count - 5) more") { withAnimation(.snappy) { _ = full.insert(d.at) } }.buttonStyle(.plain).font(.footnote.weight(.medium)).foregroundStyle(Color.mute).frame(minHeight: 36).padding(.leading, 88).quietRow(top: 0, bottom: 0) }
                }
                if !w.later.isEmpty {
                    Button { withAnimation(.snappy) { late.toggle() } } label: { HStack { VStack(alignment: .leading, spacing: 2) { Text("Later").font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text("\(Words.count(w.later.count, "thing")) after this week").font(.footnote).foregroundStyle(Color.mute) }; Spacer(); Turn(on: late) }.frame(minHeight: 52).contentShape(.rect) }.buttonStyle(.plain).accessibilityValue(late ? "Open" : "Closed").quietRow(top: 14, bottom: 0)
                    if late { ForEach(w.later) { SoonRow(mac: mac, x: $0, item: item($0), last: $0 == w.later.last, far: true, open: open) } }
                }
                if w.owed.isEmpty, w.later.isEmpty, w.show.allSatisfy(\.items.isEmpty) { Quiet(text: w.tight ? "Nothing matches that." : "Nothing ahead yet. Type something with a day in it and it lands here.") }
            }.sensoryFeedback(.selection, trigger: day).sensoryFeedback(.selection, trigger: kinds).onChange(of: jump, initial: true) { _, j in guard let j else { return }; if Week.kinds.contains(where: { $0.0 == j }) { day = nil; kinds = [j] } else if let d = a.days.first(where: { $0.day == j }) { day = d.at; kinds = [] } else { return }; jump = nil }
        } else if mac.state != nil { Rows(mac: mac) { Hero(title: "Upcoming", sub: "") } content: { Quiet(text: "Update Docket on your Mac to see your week here.") } }
    }
    private func item(_ x: Ahead.Thing) -> Item? { mac.state?.items.first { $0.key == (x.help ?? x.key) } }
    private func next(_ a: Ahead) -> String { guard let x = a.days.flatMap(\.items).filter({ $0.loose != true && $0.allDay != true && $0.kind != "agent" && $0.from > Mac.now }).min(by: { $0.from < $1.from }) else { return "" }; let d = Week.name(Words.bucket(x.from)); return "Next: \(x.title), \(["Today", "Tomorrow"].contains(d) ? d.lowercased() : d) at \(Words.clock(x.from))" }
    private func bars(_ w: Week) -> some View {
        HStack(spacing: 4) { ForEach(w.days) { d in
            let on = day == d.at, sum = { (k: [String]) in d.items.filter { k.contains($0.kind) && $0.allDay != true }.reduce(0) { $0 + $1.minutes } }, h = { (m: Double) in max(4, CGFloat(m / w.top) * 56) }, e = sum(["event"]), y = sum(["mail", "goal", "todo"]), c = sum(["agent"])
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.2)) { day = on ? nil : d.at } } label: { VStack(spacing: 5) {
                Text(d.items.isEmpty ? " " : "\(d.items.count)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText())
                VStack(spacing: 2) { Spacer(minLength: 0); if c > 0 { RoundedRectangle(cornerRadius: 4).fill(Color.g2).frame(height: h(c)) }; if y > 0 { RoundedRectangle(cornerRadius: 4).fill(Color.g1).frame(height: h(y)) }; if e > 0 { RoundedRectangle(cornerRadius: 4).fill(Color.faint.opacity(0.38)).frame(height: h(e)) }; Color.track.frame(height: 1.5) }.frame(width: 24, height: 68)
                Text(Week.name(d.at) == "Today" ? "Today" : Date(timeIntervalSince1970: d.at / 1000).formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(on ? .semibold : .regular)).foregroundStyle(on ? Color.blue : .faint).lineLimit(1).minimumScaleFactor(0.8)
            }.padding(.vertical, 7).frame(maxWidth: .infinity).background(on ? Color.action.opacity(0.13) : .clear, in: .rect(cornerRadius: 14)).opacity(day == nil || on ? 1 : 0.5).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("\(Week.name(d.at)): \(Words.count(d.items.count, "thing"))" + (d.busy > 0 ? ", \(Words.long(d.busy)) of meetings" : "")).accessibilityAddTraits(on ? .isSelected : [])
        } }.padding(.horizontal, -6).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    private func chips(_ w: Week, _ a: Ahead) -> some View {
        HStack(spacing: 7) {
            ForEach(Week.kinds.filter { w.counts[$0.0] != nil || kinds.contains($0.0) || $0.0 == "mail" && a.mail != nil && day == nil }, id: \.0) { k, name, icon in
                let on = kinds.contains(k)
                Tile(name: name, n: w.counts[k] ?? 0, on: on) { Image(systemName: icon).font(.footnote).foregroundStyle(on ? .white : Color.kind(k)) } act: { if on { kinds.remove(k) } else { kinds.insert(k) } }
            }
            if day != nil || !kinds.isEmpty { Button { withAnimation(.snappy) { day = nil; kinds = [] } } label: { Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute).frame(width: 34, height: 54).background(Color.up, in: .rect(cornerRadius: 16)).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Show everything").transition(.scale.combined(with: .opacity)) }
        }.dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    /// What Claude noticed, in one line with one button. Only the most useful one.
    @ViewBuilder private func noticed(_ s: ListState, _ a: Ahead, _ w: Week) -> some View {
        let done = s.group("need").filter { $0.job != nil }
        if a.held, let one = done.first { note("Claude paused. \(done.count == 1 ? "One finished thing waits" : "\(done.count) finished things wait") for you.", "Read") { open(one.key) } }
        else if let p = s.day?.plan, p.state == "review" { note("Your plan is ready.", "Look") { open("day:plan") } }
        else if w.fits.count > 1 { note("There's room for \(w.fits.count) things this week.", "Set them all") { set(w.fits) } }
    }
    private func note(_ t: String, _ b: String, _ go: @escaping () -> Void) -> some View { HStack(spacing: 10) { Image(systemName: "sparkles").foregroundStyle(Color.blue).accessibilityHidden(true); Text(t).font(.subheadline.weight(.medium)).foregroundStyle(Color.ink); Spacer(minLength: 0); Button(b, action: go).buttonStyle(Chip(on: true)) }.padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8).background(Color.action.opacity(0.1), in: .rect(cornerRadius: 22)).quietRow(top: 8, bottom: 6) }
    private func set(_ f: [Ahead.Thing]) { Task { await mac.fit(Week.value(f)) } }
    private func head(_ t: String, at: Double?, note: String, first: Bool, last: Bool = false, fits: [Ahead.Thing] = []) -> some View {
        HStack(spacing: 10) {
            Text(at.map(Words.date) ?? "").font(.caption).foregroundStyle(Color.faint).frame(width: 56, alignment: .trailing)
            Color.clear.frame(width: 22, height: 18).accessibilityHidden(true)
            Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(note == "Free" ? Color.mute : .ink); if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Color.faint) }; Spacer(minLength: 0)
            if fits.count > 1 { Button("Set all \(fits.count)") { set(fits) }.buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(Color.blue).frame(minHeight: 36) }
        }.lineLimit(1).frame(minHeight: 38).padding(.top, first ? 0 : 8).week(!first, !last).quietRow(top: 0, bottom: 0).accessibilityElement(children: .contain).accessibilityAddTraits(.isHeader)
    }
}
extension View { /** The line the week hangs on, with a gap where the mark goes, so nothing has to cover it. */ func week(_ up: Bool, _ down: Bool) -> some View { background(alignment: .leading) { VStack(spacing: 28) { (up ? Color.track : .clear).frame(maxHeight: .infinity); (down ? Color.track : .clear).frame(maxHeight: .infinity) }.frame(width: 2).padding(.leading, 76).accessibilityHidden(true) } } }
extension Color { static func kind(_ k: String) -> Color { ["event": Color.area("Health"), "mail": Color.area("Home"), "goal": .g2, "agent": .blue][k] ?? .blue } }
/// One thing on the line: when, what, a few words, and the one press that moves it on.
struct SoonRow: View {
    @Bindable var mac: Mac; var x: Ahead.Thing; var item: Item?; var last: Bool; var far = false; var open: (String) -> Void; @State private var hit = false; @State private var busy = false
    private var on: Bool { x.event && x.allDay != true && x.from <= Mac.now }
    private var when: String { far ? Words.date(x.from) : x.allDay == true ? "All day" : on ? "Now" : x.loose == true || x.from == 0 || x.from < Mac.now ? "Any time" : Words.clock(x.from) }
    private var sub: String { switch x.kind { case "event": return x.over.map { "Overlaps \($0)" } ?? (x.allDay == true ? "" : on ? "Until \(Words.clock(x.to ?? 0))" : Words.long(x.minutes)); case "mail": return item?.mail?.from ?? ""; case "goal": return item?.goal?.title ?? ""; case "agent": return "Claude does this one"; default: return item?.every.flatMap { Words.every[$0] }.map { "E" + $0.dropFirst() } ?? "" } }
    var body: some View {
        HStack(spacing: 10) {
            Text(when).font(.caption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(on ? Color.blue : x.loose == true || x.allDay == true ? .faint : .mute).frame(width: 56, alignment: .trailing)
            mark.frame(width: 22)
            VStack(alignment: .leading, spacing: 1) { Text(x.title).font(.callout.weight(.medium)).foregroundStyle(Color.ink).lineLimit(1); if !sub.isEmpty { Text(sub).font(.footnote).foregroundStyle(x.over != nil ? Color.dawn : .faint).lineLimit(1) } }.frame(maxWidth: .infinity, alignment: .leading)
            button
        }.padding(.vertical, 3).frame(minHeight: 48).week(true, !last).contentShape(.rect).onTapGesture { if let k = goes { open(k) } }.quietRow(top: 0, bottom: 0).disabled(busy)
            .accessibilityElement(children: .contain).accessibilityActions { if let k = goes { Button("Open") { open(k) } } }
            .swipeActions(edge: .trailing) { if let i = item, !x.event, i.canFinish { Button("Done", systemImage: "checkmark") { Task { await mac.done(i) } }.tint(Color.good); Button("Tomorrow", systemImage: "sun.horizon") { Task { await mac.remind(i.key, at: Soon.tomorrow.date()) } }.tint(Color.dot) } }
    }
    private var goes: String? { x.event ? x.help : x.key }
    @ViewBuilder private var mark: some View {
        if x.event { Capsule().fill((x.color ?? "").isEmpty ? Color.action : Color(hex: x.color!)).frame(width: 4, height: 18).accessibilityHidden(true) }
        else if let i = item, i.canFinish, x.kind != "agent" { Button { hit = true; Task { await mac.done(i) } } label: { Group { if hit { Ring(group: "done") } else { Ring(group: x.kind == "mail" ? "mail" : "next") } }.frame(width: 20, height: 22).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).padding(-11).accessibilityLabel("Mark done").onChange(of: i.due) { hit = false } }
        else { Ring(group: x.kind == "agent" ? "claude" : item?.number != nil ? "need" : "next").frame(width: 20, height: 22).accessibilityHidden(true) }
    }
    @ViewBuilder private var button: some View {
        if x.event { if x.help != nil { small(item?.prep?.ready == true ? "Notes" : "Getting ready…") { if let k = x.help { open(k) } } } else if x.allDay != true, x.from < Mac.now + 4 * 86_400_000 { Button { run { if await mac.act("day:ahead", "ready", x.key) { mac.say("Claude is getting you ready.") } } } label: { Image(systemName: "sparkles").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.faint).frame(width: 36, height: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Get me ready") } }
        else if let f = x.fit, !far { small("Set \(Words.clock(f))") { run { await mac.fit(Week.value([x])) } } }
        else if x.kind == "mail" { small(item?.prep?.ready == true ? "Read reply" : "Reply") { open(x.key) } }
    }
    private func small(_ t: String, _ go: @escaping () -> Void) -> some View { Button(t, action: go).buttonStyle(Chip()) }
    private func run(_ f: @escaping () async -> Void) { busy = true; Task { await f(); busy = false } }
}
/// The reply Claude wrote. Docket can't send it: you copy it, and press send in Gmail.
struct ReplyBlock: View {
    @Bindable var mac: Mac; var item: Item; @Environment(\.openURL) private var visit
    var body: some View {
        let r = item.prep
        VStack(alignment: .leading, spacing: 12) {
            if r?.ready == true, !r!.text.isEmpty {
                Text("A reply, ready to send").font(.footnote.weight(.semibold)).foregroundStyle(Color.blue); Prose(text: r!.text)
                HStack(spacing: 8) { Button("Copy and open Gmail") { UIPasteboard.general.string = r!.text; mac.say("Copied. Paste it into the reply."); if let m = item.mail, let u = URL(string: m.url), u.scheme == "https" { visit(u) } }.buttonStyle(Chip(on: true)); ask("Write another") }
            } else if r?.state == "thinking" { HStack(spacing: 10) { ProgressView(); Text("Claude is writing a reply.").font(.subheadline).foregroundStyle(Color.mute) } }
            else { Text(r?.state == "stuck" ? r!.why : "Claude can write the reply for you to check.").font(.subheadline).foregroundStyle(Color.mute); ask(r == nil ? "Write it" : "Try again") }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.action.opacity(0.1), in: .rect(cornerRadius: 20))
    }
    private func ask(_ t: String) -> some View { Button(t) { Task { await mac.loop("prep", item.key) } }.buttonStyle(Chip()) }
}
