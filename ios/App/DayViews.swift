import SwiftUI

extension Day {
    /// One line of the day: something on the calendar, or time you set aside for a task.
    struct Slot: Identifiable, Hashable { var id: String, title: String, from: Double, to: Double, allDay = false, color = "", task: String? = nil, wrong: String? = nil }
    /// In order, whole days first, and nothing twice: a block that's on the calendar shows once.
    func slots(_ from: Double, _ to: Double) -> [Slot] {
        let e = events.filter { $0.mine == nil }.map { Slot(id: "e" + $0.id, title: $0.title, from: $0.from, to: $0.to, allDay: $0.allDay, color: $0.color, task: nil, wrong: nil) }, b = blocks.map { Slot(id: "b" + $0.id, title: $0.title, from: $0.from, to: $0.to, task: $0.task, wrong: $0.wrong) }
        return (e + b).filter { $0.from < to && $0.to > from }.sorted { $0.allDay != $1.allDay ? $0.allDay : $0.from < $1.from }
    }
    static func length(_ ms: Double) -> String { let m = Int((ms / 60000).rounded()), h = m / 60; return m < 60 ? "\(m) min" : "\(h) hr" + (m % 60 > 0 ? " \(m % 60) min" : "") }
    /// Midnight to midnight for a day written as 2026-12-24.
    static func span(_ day: String, _ c: Calendar = .current) -> (Double, Double) { let p = day.split(separator: "-").compactMap { Int($0) }, d = p.count == 3 ? c.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) ?? .now : .now; return (d.timeIntervalSince1970 * 1000, (c.date(byAdding: .day, value: 1, to: d) ?? d).timeIntervalSince1970 * 1000) }
}
struct SlotRow: View {
    var slot: Day.Slot; var done = false; var picked: Bool?; var why = ""
    var body: some View {
        let now = Date.now.timeIntervalSince1970 * 1000, past = slot.to < now, on = slot.from <= now && !past && !slot.allDay, mine = slot.task != nil
        HStack(alignment: .top, spacing: 10) {
            Text(slot.allDay ? "All day" : Words.clock(slot.from)).font(.footnote).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(on ? Color.blue : .faint).frame(width: 58, alignment: .leading).padding(.top, 1)
            RoundedRectangle(cornerRadius: 2).fill(mine ? AnyShapeStyle(LinearGradient(colors: [.g1, .g2], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(slot.color.isEmpty ? Color.faint : Color(hex: slot.color))).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(slot.title).font(.subheadline.weight(mine ? .medium : .regular)).foregroundStyle(Color.ink).lineLimit(picked == nil ? 1 : 2).multilineTextAlignment(.leading)
                if !slot.allDay { Text(on ? "Until \(Words.clock(slot.to))" : [Day.length(slot.to - slot.from), why].filter { !$0.isEmpty }.joined(separator: ". ")).font(.caption).foregroundStyle(Color.faint).multilineTextAlignment(.leading) }
                if let w = slot.wrong { Text(w).font(.caption).foregroundStyle(Color.dawn) }
            }
            Spacer(minLength: 0); if let picked { Ring(group: picked ? "pick" : "unpick") }
        }.fixedSize(horizontal: false, vertical: true).padding(.vertical, 6).opacity((past || done) && picked == nil ? 0.45 : 1).contentShape(.rect).accessibilityElement(children: .combine)
    }
}
/// What's left of today, at the top of the list, with the way in to planning it.
struct DayStrip: View {
    @Bindable var mac: Mac; var day: Day; var open: (String) -> Void
    var body: some View {
        let a = Words.start(.now).timeIntervalSince1970 * 1000, now = Date.now.timeIntervalSince1970 * 1000, all = day.slots(max(now, a), a + 19 * 3_600_000), p = day.plan
        if all.isEmpty, p == nil || p?.state == "on" {
            Button { Task { if await mac.act("day:plan", "plan") { open("day:plan") } } } label: { HStack(spacing: 12) { Image(systemName: "calendar").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.blue).frame(width: 18); Text("Plan my day").font(.callout.weight(.medium)).foregroundStyle(Color.ink); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.faint) }.frame(minHeight: 46).contentShape(.rect) }.buttonStyle(.plain).quietRow(top: 8, bottom: 0)
        } else {
        HStack(spacing: 0) {
            Text("Your day").fontWeight(.semibold).foregroundStyle(Color.mute).accessibilityAddTraits(.isHeader); Spacer()
            Button(p?.state == "thinking" ? "Planning…" : p?.state == "review" ? "See the plan" : day.blocks.contains { $0.to > now } ? "Open" : "Plan it") { if p?.state == nil || p?.state == "on" && !day.blocks.contains(where: { $0.to > now }) { Task { if await mac.act("day:plan", "plan") { open("day:plan") } } } else { open("day:plan") } }.buttonStyle(.plain).fontWeight(.medium).foregroundStyle(Color.blue).frame(minHeight: 32).contentShape(.rect)
        }.font(.footnote).quietRow(top: 14, bottom: 0)
        ForEach(all.prefix(2)) { s in Button { if let t = s.task { open("task:" + t) } else { open("day:plan") } } label: { SlotRow(slot: s, done: s.task.map { t in mac.state?.items.first { $0.key == "task:" + t }?.group == "done" } ?? false) }.buttonStyle(.plain).allowsHitTesting(s.task != nil || p != nil).quietRow(top: 0, bottom: 0) }
        if all.count > 2 { Text("\(all.count - 2) more after that").font(.caption).foregroundStyle(Color.faint).padding(.leading, 81).quietRow(top: 0, bottom: 2) }
        }
    }
}
extension View { func quietRow(top: CGFloat, bottom: CGFloat) -> some View { listRowInsets(.init(top: top, leading: 20, bottom: bottom, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear) } }

/// The plan for the day, laid over what's already on the calendar. Nothing moves until you say so.
struct DayPage: View {
    @Bindable var mac: Mac; var open: (String) -> Void; @AppStorage("plan") private var way = "cards"; @State private var off: Set<String> = []; @State private var words = ""; @State private var busy = false; @FocusState private var typing: Bool; @Environment(\.dismiss) private var dismiss
    var body: some View {
        if let d = mac.state?.day {
            let p = d.plan, clash = p?.state == "review" || p?.state == "thinking" ? nil : d.clash
            ScrollView { VStack(alignment: .leading, spacing: 12) {
                if let clash { title("\(clash.event) landed on your plan"); Text("It overlaps “\(clash.what)” at \(Words.clock(clash.at)).").foregroundStyle(Color.mute); box } else if let p { plan(d, p) } else { title("Your day"); Text("Claude looks at your calendar, your list and your goals, and suggests when to do what. You approve it first.").foregroundStyle(Color.mute) }
            }.font(.callout).padding(.horizontal, 20).padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading) }
                .scrollDismissesKeyboard(.interactively).safeAreaBar(edge: .bottom) { bar(d, clash != nil) }.toolbarTitleDisplayMode(.inline)
        }
    }
    private func title(_ t: String) -> some View { Text(t).font(.title2.bold()).tracking(-0.3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader) }
    private var box: some View { TextField("Want it different? Say how", text: $words, axis: .vertical).lineLimit(1...5).focused($typing).padding(12).background(Color.panel, in: .rect(cornerRadius: 14)) }
    @ViewBuilder private func plan(_ d: Day, _ p: DayPlan) -> some View {
        let (a, b) = Day.span(p.day); title(Date(timeIntervalSince1970: a / 1000 + 43200).formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
        switch p.state {
        case "thinking": HStack(spacing: 10) { ProgressView(); Text("Claude is reading your day and your list. It usually takes under a minute.").foregroundStyle(Color.mute) }
        case "stuck": Text(p.why).foregroundStyle(Color.ink)
        case "review":
            if !p.note.isEmpty { Text(p.note).foregroundStyle(Color.mute) }
            HStack { Text("The plan").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute).accessibilityAddTraits(.isHeader); Spacer(); Way() }.padding(.top, 4)
            if way == "cards" { Deck(cards: p.blocks.enumerated().map { card($0, $1) } + p.ideas.enumerated().map { card($0, $1) }, open: open).padding(.horizontal, -20) } else {
            let set = d.events.filter { $0.mine == nil && $0.from < b && $0.to > a }.map { (Day.Slot(id: "e" + $0.id, title: $0.title, from: $0.from, to: $0.to, allDay: $0.allDay, color: $0.color), "", "") } + p.blocks.enumerated().map { (Day.Slot(id: "p" + $1.id, title: $1.title, from: $1.from, to: $1.to, task: $1.task), "b\($0)", $1.why) }
            VStack(spacing: 0) { ForEach(set.sorted { $0.0.allDay != $1.0.allDay ? $0.0.allDay : $0.0.from < $1.0.from }, id: \.0.id) { s, id, why in if id.isEmpty { SlotRow(slot: s) } else { Button { flip(id) } label: { SlotRow(slot: s, picked: !off.contains(id), why: why).padding(.vertical, 3) }.buttonStyle(.plain).accessibilityAddTraits(off.contains(id) ? [] : .isSelected) } } }
            if !p.ideas.isEmpty { Text("Worth adding").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute).padding(.top, 6).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) { ForEach(Array(p.ideas.enumerated()).filter { $0.element.task == nil }, id: \.offset) { n, i in Button { flip("i\(n)") } label: { StepRow(mark: off.contains("i\(n)") ? "next" : "pick", text: i.text, claude: i.who == "claude", more: i.why, time: Words.day(i.due), quiet: off.contains("i\(n)")) }.buttonStyle(.plain).accessibilityAddTraits(off.contains("i\(n)") ? [] : .isSelected) } } } }
            box
        default: if !p.note.isEmpty { Text(p.note).foregroundStyle(Color.mute) }; VStack(spacing: 0) { ForEach(d.slots(a, b)) { SlotRow(slot: $0) } }; box
        }
    }
    private func out(_ id: String) -> Card.Do { .init(title: off.contains(id) ? "Put it back" : "Leave it out", moves: !off.contains(id)) { flip(id); return true } }
    /// Time set aside for something already on your list.
    private func card(_ n: Int, _ b: Block) -> Card {
        let i = mac.item(b.task), id = "b\(n)", busy = i?.job != nil || i?.group == "done", at = "\(Words.clock(b.from)) to \(Words.clock(b.to))"
        return Card(id: id, title: b.title, when: at, claude: i?.who == "claude", more: b.why, off: off.contains(id), item: i, started: busy, act: i.flatMap { i in i.canGive ? .init(title: i.who == "claude" || !i.project.isEmpty ? "Start with an agent" : "Have an agent help", icon: "sparkles") { guard await mac.hand(i) else { return false }; off.insert(id); return true } : nil }, other: out(id))
    }
    /// Something Claude thinks is worth adding.
    private func card(_ n: Int, _ x: Idea) -> Card {
        let id = "i\(n)", agent = x.who == "claude"
        return Card(id: id, title: x.text, when: "\(Words.day(x.due)) \(Words.clock(x.due))", claude: agent, more: x.why, off: off.contains(id), item: mac.item(x.task), started: x.task != nil, act: .init(title: agent ? "Start with an agent" : "Start it now", icon: agent ? "sparkles" : "play.fill") { await mac.begin("day:plan", n, x.text, claude: agent) }, other: out(id))
    }
    private func flip(_ id: String) { withAnimation(.snappy) { if off.remove(id) == nil { off.insert(id) } } }
    private func bar(_ d: Day, _ clash: Bool) -> some View {
        let said = words.trimmingCharacters(in: .whitespacesAndNewlines), p = d.plan
        return HStack(spacing: 10) {
            if !said.isEmpty { Button("Change the plan") { run("tell", said) { words = ""; typing = false; off = [] } }.buttonStyle(Main()) }
            else if clash { Button("Leave it") { run("fine") { dismiss() } }.buttonStyle(Main(strong: false)); Button("Plan around it") { run("again") {} }.buttonStyle(Main()) }
            else if p?.state == "review" { let ids = p!.blocks.indices.map { "b\($0)" } + p!.ideas.indices.filter { p!.ideas[$0].task == nil }.map { "i\($0)" }, kept = ids.filter { !off.contains($0) }
                Button("Not today") { run("drop") { dismiss() } }.buttonStyle(Main(strong: false)); Button(d.calendar && kept.contains { $0.hasPrefix("b") } ? "Add to calendar" : "Use this plan") { run("accept", kept.isEmpty ? "none" : kept.joined(separator: ",")) { off = []; mac.say(d.calendar ? "Going on your calendar." : "Your day is set."); dismiss() } }.buttonStyle(Main(strong: way == "list")).disabled(kept.isEmpty && !p!.ideas.contains { $0.task != nil }) }
            else if p?.state == "thinking" { Button("Stop") { run("drop") { dismiss() } }.buttonStyle(Main(strong: false)) }
            else { if d.blocks.contains(where: { $0.from > Date.now.timeIntervalSince1970 * 1000 }) { Button("Clear it") { run("clear") { dismiss() } }.buttonStyle(Main(strong: false)) }; Button(p?.state == "stuck" ? "Try again" : p == nil ? "Plan my day" : "Plan again") { run("again") {} }.buttonStyle(Main()) }
        }.disabled(busy).padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func run(_ a: String, _ v: String = "", _ then: @escaping () -> Void) { guard !busy else { return }; busy = true; Task { if await mac.act("day:plan", a, v) { then() }; busy = false } }
}
