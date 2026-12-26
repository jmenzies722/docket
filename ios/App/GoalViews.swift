import SwiftUI

struct GoalsPage: View {
    @Bindable var mac: Mac; var only: String?; var space: Namespace.ID; var open: (String) -> Void
    var body: some View {
        if let s = mac.state {
            let up = s.loop?.results.filter(\.moved).count ?? 0, all = s.goals(only)
            Rows(mac: mac) { Hero(title: "Goals", sub: all.isEmpty ? "" : up > 0 ? "\(up < 4 ? Words.small[up] : "\(up)") of \(all.count) moved today." : "They move when the real number moves, or a step is finished.") } content: {
                if all.isEmpty { Quiet(text: "Say what you want to achieve. Claude makes the plan, you approve it, and the steps land in your days.") }
                ForEach(all.sorted { ($0.state == "done" ? 1 : 0) < ($1.state == "done" ? 1 : 0) }) { g in
                    let step = s.step(g)
                    GoalRow(goal: g, result: s.result(g.id), step: step, finish: { if let step { Task { await mac.done(step) } } }).onTapGesture { open(g.key) }.accessibilityAddTraits(.isButton).accessibilityAction { open(g.key) }.matchedTransitionSource(id: g.key, in: space)
                        .swipeActions(edge: .leading) { if let step { Button("Next step done", icon: "check") { Task { await mac.done(step) } }.tint(Color.good) } }.swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Delete", icon: "trash") { mac.bin(g) }.tint(Color.bad) }
                        .contextMenu { if let step { Button("Next step done", icon: "check") { Task { await mac.done(step) } } }; Button("Delete goal", icon: "trash", role: .destructive) { mac.bin(g) } }.listRowInsets(.init(top: 19, leading: 36, bottom: 19, trailing: 36)).listRowBackground(Seat().padding(.horizontal, 20).padding(.vertical, 5)).listRowSeparator(.hidden)
                }
            }
        }
    }
}
struct GoalRow: View {
    var goal: Goal; var result: Moved?; var step: Item?; var finish: () -> Void = {}; @State private var hit = false
    var body: some View {
        let g = goal, m = g.measure, live = g.state == "on" || g.state == "done"
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { Text(g.title).font(.callout.weight(.medium)).foregroundStyle(Color.ink).lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 0); if live { if g.trail != nil { Road(goal: g, tiny: true).frame(width: 64).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 } }; Text(Words.num(m?.now ?? Double(g.finished))).font(.title2.weight(.medium)).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText()) } }
            if live { Meter(value: result?.after ?? g.progress, done: g.state == "done", from: result?.before) }
            HStack(spacing: 12) {
                switch g.state {
                case "planning": Text("Claude is writing the plan").foregroundStyle(Color.mute); Spacer(); ProgressView().controlSize(.small)
                case "review": Text("The plan is ready for you").foregroundStyle(Color.dawn); Spacer(); Text(Words.count(g.draft.count, "step")).foregroundStyle(Color.faint)
                case "stuck": Text(g.why).foregroundStyle(Color.dawn); Spacer()
                default: if g.state == "on", let r = result, r.moved { Text("\(r.today) today").fontWeight(.medium).foregroundStyle(Color.good) } else { Text(g.state == "done" ? "You got there" : g.next.isEmpty ? "Every step is done" : step != nil ? (result?.left ?? "") : "Next: \(g.next)").foregroundStyle(Color.mute) }; Spacer(); Text("of \(Words.num(m?.target ?? Double(g.steps))) \(m?.what ?? "steps")").foregroundStyle(Color.faint).layoutPriority(1)
                }
            }.font(.footnote).lineLimit(1)
            if let step { HStack(spacing: 10) { Button { hit = true; finish() } label: { Ring(group: hit ? "done" : step.dueNow ? "due" : "next", size: 17).scaleEffect(hit ? 1.2 : 1).animation(.spring(duration: 0.35, bounce: 0.6), value: hit).frame(width: 44, height: 40).contentShape(.rect) }.buttonStyle(.plain).padding(.leading, -13).padding(.trailing, -14).padding(.vertical, -10).accessibilityLabel("Mark done: \(step.title)").onChange(of: step.key) { hit = false }.onChange(of: step.due) { hit = false }; Text(step.title.components(separatedBy: "\n")[0]).font(.subheadline).foregroundStyle(Color.ink).lineLimit(1) }.padding(.top, 2) }
        }.contentShape(.rect).accessibilityElement(children: .contain)
    }
}
struct GoalPage: View {
    @Bindable var mac: Mac; var key: String; var open: (String) -> Void; @State private var off: Set<Int> = []; @State private var words = ""; @State private var number = ""; @State private var busy = false; @State private var counting = false; @State private var fresh = ""; @State private var past = false; @AppStorage("plan") private var way = "cards"; @FocusState private var typing: Bool; @Environment(\.dismiss) private var dismiss
    var body: some View {
        if let g = mac.state?.goals?.first(where: { $0.key == key }) {
            ScrollView { VStack(alignment: .leading, spacing: 14) {
                Label(g.area.isEmpty ? "Goal" : g.area, glyph: g.area.isEmpty ? "goals" : g.area.areaIcon, 16).labelStyle(Tight()).font(.footnote.weight(.medium)).foregroundStyle(g.area.isEmpty ? Color.mute : .area(g.area))
                Text(g.title).font(.title2.weight(.medium)).tracking(-0.3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                switch g.state { case "planning": planning(g); case "stuck": Text(g.why).foregroundStyle(Color.ink); case "review": plan(g); default: live(g) }
            }.font(.callout).padding(.horizontal, 20).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading) }
                .scrollDismissesKeyboard(.interactively).safeAreaBar(edge: .bottom) { bar(g) }.toolbar { Button("Delete goal", icon: "trash") { mac.bin(g) }.tint(Color.mute) }.toolbarTitleDisplayMode(.inline)
        } else { ContentUnavailableView("This goal is gone", image: "i.goals") }
    }
    private func planning(_ g: Goal) -> some View { VStack(alignment: .leading, spacing: 16) { Text(g.text).foregroundStyle(Color.mute); HStack(spacing: 10) { ProgressView(); Text("Claude is writing the plan. It usually takes under a minute.").foregroundStyle(Color.mute) } } }
    @ViewBuilder private func plan(_ g: Goal) -> some View {
        Text([g.measure.map { "From \(Words.num($0.start)) to \(Words.num($0.target)) \($0.what), by \(Words.date(g.by))." } ?? "By \(Words.date(g.by)).", g.note].joined(separator: " ")).foregroundStyle(Color.mute)
        HStack { Text("The plan").font(.footnote.weight(.medium)).foregroundStyle(Color.mute).accessibilityAddTraits(.isHeader); Spacer(); Way() }.padding(.top, 4)
        if way == "cards" { Deck(cards: g.draft.enumerated().map { n, s in card(g, n, s) }, open: open).padding(.horizontal, -20) } else { VStack(spacing: 0) { ForEach(Array(g.draft.enumerated()), id: \.offset) { n, s in
            if let t = s.task { Button { if let i = mac.item(t) { open(i.key) } } label: { StepRow(mark: mac.item(t)?.group ?? "done", text: s.text, more: "Already started", quiet: true) }.buttonStyle(.plain) } else { Button { withAnimation(.snappy) { if off.remove(n) == nil { off.insert(n) } } } label: { StepRow(mark: off.contains(n) ? "next" : "pick", text: s.text, claude: s.who == "claude", more: s.done + (s.every.flatMap { Words.every[$0] }.map { ", " + $0 } ?? ""), time: Words.day(s.due), quiet: off.contains(n)) }.buttonStyle(.plain).accessibilityAddTraits(off.contains(n) ? [] : .isSelected) }
        } } }
        TextField("Want it different? Say how", text: $words, axis: .vertical).lineLimit(1...5).focused($typing).padding(12).background(Color.panel, in: .rect(cornerRadius: 14))
    }
    private func card(_ g: Goal, _ n: Int, _ s: Step) -> Card {
        let agent = s.who == "claude" && s.every == nil, out = off.contains(n)
        return Card(id: "\(n)", title: s.text, when: Words.day(s.due) + (s.every.flatMap { Words.every[$0] }.map { ", " + $0 } ?? ""), claude: s.who == "claude", more: s.done.isEmpty ? "" : "Done when: \(s.done)", off: out, item: mac.item(s.task), started: s.task != nil,
                    act: .init(title: agent ? "Start with an agent" : "Start it now", icon: agent ? "agents" : "start") { await mac.begin(key, n, s.text, claude: agent) }, other: .init(title: out ? "Put it back" : "Leave it out", moves: !out) { withAnimation(.snappy) { if off.remove(n) == nil { off.insert(n) } }; return true })
    }
    /// A step that's already on your list: hand it over, or say it's done.
    private func card(_ g: Goal, _ i: Item) -> Card {
        let give = Card.Do(title: "Start with an agent", icon: "agents") { await mac.hand(i) }, did = Card.Do(title: i.every == nil ? "I did it" : "Done for now", icon: "check") { await mac.done(i); return true }, see = Card.Do(title: "Open", moves: false) { open(i.key); return true }
        let agent = i.canGive && (i.who == "claude" || !i.project.isEmpty)
        return Card(id: i.key, title: i.title, when: i.due.map { Words.day($0) } ?? "", claude: i.who == "claude", more: i.check.flatMap { $0.isEmpty ? nil : "Done when: \($0)" } ?? "", item: i, started: i.job != nil, act: agent ? give : did, other: agent ? did : i.canGive ? Card.Do(title: "Have an agent help") { await mac.hand(i) } : see)
    }
    @ViewBuilder private func live(_ g: Goal) -> some View {
        let m = g.measure, steps = g.keys.compactMap { k in mac.state?.items.first { $0.key == k } }.filter { $0.number == nil }
        let r = mac.state?.result(g.id), sum = [m != nil && g.steps > 0 ? "\(g.finished) of \(Words.count(g.steps, "step")) finished." : "", g.proved > 0 ? "Docket saw the work behind \(g.proved)." : ""].filter { !$0.isEmpty }.joined(separator: " ")
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { HStack(alignment: .firstTextBaseline, spacing: 8) { Text(Words.num(m?.now ?? Double(g.finished))).font(.system(size: 38, weight: .regular)).tracking(-1.5).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText()); Text("of \(Words.num(m?.target ?? Double(g.steps))) \(m?.what ?? "steps")").foregroundStyle(Color.mute) }.accessibilityElement(children: .combine)
                if m != nil, g.state == "on" { Button { withAnimation(.snappy) { counting.toggle() }; typing = counting } label: { Glyph(counting ? "close" : "edit", 18).foregroundStyle(Color.mute).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).padding(-10).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }.accessibilityLabel(counting ? "Close" : "Update the number") } }
            Meter(value: r?.after ?? g.progress, done: g.state == "done", from: r?.before)
            if g.state == "done" { Text("You got there.").fontWeight(.medium).foregroundStyle(Color.good) } else if let r { HStack { if r.moved { Text("\(r.today) today").fontWeight(.medium).foregroundStyle(Color.good) }; Text(r.left).foregroundStyle(Color.mute) }.lineLimit(1).minimumScaleFactor(0.8) }
            if let m, g.state == "on", counting { HStack(spacing: 10) { TextField("\(m.what.prefix(1).uppercased() + m.what.dropFirst()) now", text: $number).keyboardType(.decimalPad).focused($typing).padding(.horizontal, 16).frame(height: 40).background(Color.panel, in: .capsule); Button("Update") { let n = number; run("number", n) { number = ""; typing = false; withAnimation(.snappy) { counting = false }; mac.finished += 1 } }.buttonStyle(Chip(on: true)).disabled(number.isEmpty).opacity(number.isEmpty ? 0.45 : 1) }.transition(.opacity.combined(with: .move(edge: .top))) }
        }.font(.subheadline)
        let left = steps.filter { $0.group != "done" }
        HStack { Text(left.isEmpty ? "The path" : "Next steps").font(.footnote.weight(.medium)).foregroundStyle(Color.mute).accessibilityAddTraits(.isHeader); Spacer(); if !left.isEmpty { Way() } }.padding(.top, 8)
        if way == "cards", !left.isEmpty { Deck(cards: left.map { card(g, $0) }, open: open).padding(.horizontal, -20) } else { path(g, steps) }
        if g.state == "on" { HStack(spacing: 10) { Glyph("plus", 17).foregroundStyle(Color.faint); TextField("Add a step", text: $fresh).font(.callout).submitLabel(.done).onSubmit { let t = fresh.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; Task { if await mac.add(t, goal: g.id) { fresh = "" } } } }.padding(.horizontal, 14).frame(minHeight: 40).background(Color.panel, in: .rect(cornerRadius: 14)) }
        if g.trail != nil { Text("How it's going").font(.footnote.weight(.medium)).foregroundStyle(Color.mute).padding(.top, 8).accessibilityAddTraits(.isHeader); Road(goal: g, up: r?.moved == true) }
        if !sum.isEmpty { Text(sum).font(.footnote).foregroundStyle(Color.mute) }
        if g.text != g.title { Text("In your words").font(.footnote.weight(.medium)).foregroundStyle(Color.mute).padding(.top, 8); Text(g.text).foregroundStyle(Color.mute) }
        if g.state == "on", g.progress < 1 { Button("I got there") { run("done") { mac.finished += 1 } }.buttonStyle(Chip()).padding(.top, 8) }
    }
    /// The steps on the same line Today uses: what's behind you, the one to do now, and the goal at the end.
    @ViewBuilder private func path(_ g: Goal, _ steps: [Item]) -> some View {
        let did = steps.filter { $0.group == "done" }.sorted { $0.at < $1.at }, open1 = steps.filter { $0.group != "done" }, set = Set((mac.state?.loop?.picks ?? []).filter { $0.state != "open" }.map(\.key)), tonight = (Words.start(.now).timeIntervalSince1970 + 86400) * 1000
        let cur = g.state == "on" ? open1.first { $0.isOpen && !set.contains($0.key) && $0.who != "claude" && !($0.every != nil && ($0.due ?? 0) >= tonight) } : nil, n = max(g.finished, did.count)
        VStack(spacing: 0) {
            if n > 0 { Button { withAnimation(.snappy) { past.toggle() } } label: { HStack(spacing: 12) { Ring(group: "done"); Text("\(Words.count(n, "step")) finished").font(.callout.weight(.medium)).foregroundStyle(Color.ink); Spacer(); if !did.isEmpty { Turn(on: past) } }.frame(minHeight: 42).contentShape(.rect) }.buttonStyle(.plain).disabled(did.isEmpty).accessibilityValue(past ? "Open" : "Closed").strand(nil, true) }
            if past { ForEach(did) { i in Button { open(i.key) } label: { StepRow(mark: "done", text: i.title, more: i.proof ?? "", quiet: true, line: false) }.buttonStyle(.plain).contextMenu { Acts.menu(mac, i) }.strand(true, true) } }
            ForEach(Array(open1.enumerated()), id: \.element.key) { k, i in
                let before = k > 0 ? Optional(false) : n > 0 ? Optional(true) : nil
                if i.key == cur?.key { Focus(mac: mac, item: i, open: open, pick: mac.state?.pick(i.key) ?? .init(slot: "", key: i.key, title: i.title, state: "open"), leads: false).padding(.vertical, 12).strand(before, false, card: true) }
                else if let p = mac.state?.pick(i.key), p.state != "open" { Settled(mac: mac, pick: p, item: i, open: open).strand(before, false) }
                else { Button { open(i.key) } label: { StepRow(mark: i.dueNow ? "due" : i.group, text: i.title, claude: i.who == "claude", more: i.job != nil ? i.why : i.check ?? "", time: i.due.map { Words.day($0) } ?? "", line: false) }.buttonStyle(.plain).contextMenu { Acts.menu(mac, i) }.strand(before, false) }
            }
            Still(mark: g.state == "done" ? "done" : "goal", title: g.state == "done" ? "You got there" : "\(Words.num(g.measure?.target ?? Double(g.steps))) \(g.measure?.what ?? "steps")", note: g.state == "done" ? Words.date(g.at) : g.by > 0 ? "By \(Words.date(g.by))" : "No date").strand(open1.isEmpty && n > 0, nil)
        }.raised(14, 6)
    }
    private func bar(_ g: Goal) -> some View {
        HStack(spacing: 10) {
            switch g.state {
            case "review": let said = words.trimmingCharacters(in: .whitespacesAndNewlines), kept = g.draft.indices.filter { !off.contains($0) && g.draft[$0].task == nil }, begun = g.draft.contains { $0.task != nil }
                if said.isEmpty { Button(!begun ? "Add all \(Words.count(kept.count, "step")) to my list" : kept.isEmpty ? "That's all of it" : "Add the other \(kept.count) to my list") { run("accept", kept.isEmpty ? "none" : kept.map(String.init).joined(separator: ",")) { off = [] } }.buttonStyle(Main(strong: way == "list")).disabled(kept.isEmpty && !begun) } else { Button("Change the plan") { run("tell", said) { words = ""; typing = false; off = [] } }.buttonStyle(Main()) }
            case "stuck": Button("Try again") { run("again") {} }.buttonStyle(Main())
            case "on": if g.progress >= 1 { Button("I got there") { run("done") { mac.finished += 1 } }.buttonStyle(Main()) } // before that it waits at the end of the page, so it never covers a step
            case "done": Button("Not yet") { run("undo") {} }.buttonStyle(Main(strong: false))
            default: EmptyView()
            }
        }.disabled(busy).padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func run(_ a: String, _ v: String = "", _ then: @escaping () -> Void) { guard !busy else { return }; busy = true; Task { if await mac.act(key, a, v) { then() }; busy = false } }
}
struct StepRow: View {
    var mark: String; var text: String; var claude = false; var more = ""; var time = ""; var quiet = false; /** On a path the line between the circles does the separating. */ var line = true
    var body: some View {
        HStack(alignment: line ? .top : .center, spacing: line ? 14 : 12) {
            Ring(group: mark).padding(.top, line ? 1 : 0)
            VStack(alignment: .leading, spacing: 3) { Text(text).foregroundStyle(quiet ? Color.mute : .ink); if claude { Label("Claude can do this", glyph: "agents", 15).labelStyle(Tight()).font(.footnote).foregroundStyle(Color.blue) }; if !more.isEmpty { Text(more).font(.footnote).foregroundStyle(Color.mute) } }.multilineTextAlignment(.leading)
            Spacer(minLength: 0); if !time.isEmpty { Text(time).font(.footnote).foregroundStyle(mark == "due" ? Color.dawn : .faint) }
        }.font(.callout).padding(.vertical, 10).contentShape(.rect).frame(minHeight: line ? nil : 48).overlay(alignment: .bottom) { if line { Color.line.frame(height: 0.5).padding(.leading, 32) } }.accessibilityElement(children: .combine)
    }
}
