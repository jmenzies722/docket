import Charts
import SwiftUI

struct GoalsPage: View {
    @Bindable var mac: Mac; var only: String?; var open: (String) -> Void
    var body: some View {
        if let s = mac.state {
            let all = s.goals(only)
            Rows(mac: mac) { Hero(title: "Goals", sub: all.isEmpty ? "" : "They move when the real number moves, or a step is finished.") } content: {
                if all.isEmpty { Quiet(text: "Say what you want to achieve. Claude makes the plan, you approve it, and the steps land in your days.") }
                ForEach(all.sorted { ($0.state == "done" ? 1 : 0) < ($1.state == "done" ? 1 : 0) }) { g in
                    Button { open(g.key) } label: { GoalRow(goal: g) }.buttonStyle(.plain).listRowInsets(.init(top: 13, leading: 20, bottom: 13, trailing: 20)).listRowBackground(Color.clear).listRowSeparatorTint(Color.line)
                }
            }
        }
    }
}
struct GoalRow: View {
    var goal: Goal
    var body: some View {
        let g = goal, m = g.measure, live = g.state == "on" || g.state == "done"
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { Text(g.title).font(.callout.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 0); if live { Text(m.map { Words.num($0.now) } ?? "\(Int((g.progress * 100).rounded()))%").font(.title3.bold()).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText()) } }
            if live { Meter(value: g.progress, done: g.state == "done") }
            HStack(spacing: 12) {
                switch g.state {
                case "planning": Text("Claude is writing the plan").foregroundStyle(Color.mute); Spacer(); ProgressView().controlSize(.small)
                case "review": Text("The plan is ready for you").foregroundStyle(Color.dawn); Spacer(); Text(Words.count(g.draft.count, "step")).foregroundStyle(Color.faint)
                case "stuck": Text(g.why).foregroundStyle(Color.dawn); Spacer()
                default: Text(g.state == "done" ? "You got there" : g.next.isEmpty ? "No steps left" : "Next: \(g.next)").foregroundStyle(Color.mute); Spacer(); Text((m.map { "of \(Words.num($0.target))" } ?? "\(g.finished) of \(g.steps)") + (g.by > 0 ? " by \(Words.date(g.by))" : "")).foregroundStyle(Color.faint).layoutPriority(1)
                }
            }.font(.footnote).lineLimit(1)
        }.contentShape(.rect).accessibilityElement(children: .combine)
    }
}
struct GoalPage: View {
    @Bindable var mac: Mac; var key: String; var open: (String) -> Void; @State private var off: Set<Int> = []; @State private var words = ""; @State private var number = ""; @State private var busy = false; @State private var sure = false; @AppStorage("plan") private var way = "cards"; @FocusState private var typing: Bool; @Environment(\.dismiss) private var dismiss
    var body: some View {
        if let g = mac.state?.goals?.first(where: { $0.key == key }) {
            ScrollView { VStack(alignment: .leading, spacing: 14) {
                Label(g.area.isEmpty ? "Goal" : g.area, systemImage: g.area.isEmpty ? "target" : g.area.areaIcon).labelStyle(Tight()).font(.footnote.weight(.medium)).foregroundStyle(g.area.isEmpty ? Color.mute : .area(g.area))
                Text(g.title).font(.title2.bold()).tracking(-0.3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                switch g.state { case "planning": planning(g); case "stuck": Text(g.why).foregroundStyle(Color.ink); case "review": plan(g); default: live(g) }
            }.font(.callout).padding(.horizontal, 20).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading) }
                .scrollDismissesKeyboard(.interactively).safeAreaBar(edge: .bottom) { bar(g) }.toolbar { Menu("More", systemImage: "ellipsis") { if g.state == "on", g.progress < 1 { Button("I got there", systemImage: "flag.checkered") { run("done") { mac.finished += 1 } } }; Button("Delete goal", systemImage: "trash", role: .destructive) { sure = true } } }.toolbarTitleDisplayMode(.inline)
                .confirmationDialog("Delete this goal and its open steps? You can put them back for 30 days.", isPresented: $sure, titleVisibility: .visible) { Button("Delete", role: .destructive) { guard !busy else { return }; busy = true; Task { if await mac.delete(key) { dismiss() }; busy = false } } }
        } else { ContentUnavailableView("This goal is gone", systemImage: "target") }
    }
    private func planning(_ g: Goal) -> some View { VStack(alignment: .leading, spacing: 16) { Text(g.text).foregroundStyle(Color.mute); HStack(spacing: 10) { ProgressView(); Text("Claude is writing the plan. It usually takes under a minute.").foregroundStyle(Color.mute) } } }
    @ViewBuilder private func plan(_ g: Goal) -> some View {
        Text([g.measure.map { "From \(Words.num($0.start)) to \(Words.num($0.target)) \($0.what), by \(Words.date(g.by))." } ?? "By \(Words.date(g.by)).", g.note].joined(separator: " ")).foregroundStyle(Color.mute)
        HStack { Text("The plan").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute).accessibilityAddTraits(.isHeader); Spacer(); Way() }.padding(.top, 4)
        if way == "cards" { Deck(cards: g.draft.enumerated().map { n, s in card(g, n, s) }, open: open).padding(.horizontal, -20) } else { VStack(spacing: 0) { ForEach(Array(g.draft.enumerated()), id: \.offset) { n, s in
            if let t = s.task { Button { if let i = mac.item(t) { open(i.key) } } label: { StepRow(mark: mac.item(t)?.group ?? "done", text: s.text, more: "Already started", quiet: true) }.buttonStyle(.plain) } else { Button { withAnimation(.snappy) { if off.remove(n) == nil { off.insert(n) } } } label: { StepRow(mark: off.contains(n) ? "next" : "pick", text: s.text, claude: s.who == "claude", more: s.done + (s.every.flatMap { Words.every[$0] }.map { ", " + $0 } ?? ""), time: Words.day(s.due), quiet: off.contains(n)) }.buttonStyle(.plain).accessibilityAddTraits(off.contains(n) ? [] : .isSelected) }
        } } }
        TextField("Want it different? Say how", text: $words, axis: .vertical).lineLimit(1...5).focused($typing).padding(12).background(Color.panel, in: .rect(cornerRadius: 14))
    }
    private func card(_ g: Goal, _ n: Int, _ s: Step) -> Card {
        let agent = s.who == "claude" && s.every == nil, out = off.contains(n)
        return Card(id: "\(n)", title: s.text, when: Words.day(s.due) + (s.every.flatMap { Words.every[$0] }.map { ", " + $0 } ?? ""), claude: s.who == "claude", more: s.done.isEmpty ? "" : "Done when: \(s.done)", off: out, item: mac.item(s.task), started: s.task != nil,
                    act: .init(title: agent ? "Start with an agent" : "Start it now", icon: agent ? "sparkles" : "play.fill") { await mac.begin(key, n, s.text, claude: agent) }, other: .init(title: out ? "Put it back" : "Leave it out", moves: !out) { withAnimation(.snappy) { if off.remove(n) == nil { off.insert(n) } }; return true })
    }
    /// A step that's already on your list: hand it over, or say it's done.
    private func card(_ g: Goal, _ i: Item) -> Card {
        let give = Card.Do(title: "Start with an agent", icon: "sparkles") { await mac.hand(i) }, did = Card.Do(title: i.every == nil ? "I did it" : "Done for now", icon: "checkmark") { await mac.done(i); return true }, see = Card.Do(title: "Open", moves: false) { open(i.key); return true }
        let agent = i.canGive && (i.who == "claude" || !i.project.isEmpty)
        return Card(id: i.key, title: i.title, when: i.due.map { Words.day($0) } ?? "", claude: i.who == "claude", more: i.check.flatMap { $0.isEmpty ? nil : "Done when: \($0)" } ?? "", item: i, started: i.job != nil, act: agent ? give : did, other: agent ? did : i.canGive ? Card.Do(title: "Have an agent help") { await mac.hand(i) } : see)
    }
    @ViewBuilder private func live(_ g: Goal) -> some View {
        let m = g.measure, steps = g.keys.compactMap { k in mac.state?.items.first { $0.key == k } }.filter { $0.number == nil }
        HStack(alignment: .firstTextBaseline, spacing: 8) { Text(m.map { Words.num($0.now) } ?? "\(Int((g.progress * 100).rounded()))%").font(.system(.title, weight: .bold)).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText()); Text(m.map { "of \(Words.num($0.target)) \($0.what)" } ?? "\(g.finished) of \(Words.count(g.steps, "step"))").foregroundStyle(Color.mute) }
        Meter(value: g.progress, done: g.state == "done")
        if let m, m.log.count > 1 { chart(m, g.by).padding(.top, 8) }
        Text([g.state == "done" ? "You got there." : g.by > 0 ? "Due \(Words.date(g.by))." : "", m != nil ? "\(g.finished) of \(Words.count(g.steps, "step")) finished." : "", g.proved > 0 ? "Docket saw the work behind \(g.proved)." : ""].filter { !$0.isEmpty }.joined(separator: " ")).font(.footnote).foregroundStyle(Color.mute)
        if let m, g.state == "on" { HStack(spacing: 10) { TextField("\(m.what.prefix(1).uppercased() + m.what.dropFirst()) now", text: $number).keyboardType(.decimalPad).focused($typing).padding(.horizontal, 16).frame(height: 40).background(Color.panel, in: .capsule); Button("Update") { let n = number; run("number", n) { number = ""; typing = false } }.buttonStyle(Chip(on: true)).disabled(number.isEmpty).opacity(number.isEmpty ? 0.45 : 1) } }
        let left = steps.filter { $0.group != "done" }
        HStack { Text("Steps").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute).accessibilityAddTraits(.isHeader); Spacer(); if !left.isEmpty { Way() } }.padding(.top, 8)
        if way == "cards", !left.isEmpty { Deck(cards: left.map { card(g, $0) }, open: open).padding(.horizontal, -20) } else { VStack(spacing: 0) { ForEach(steps) { t in Button { open(t.key) } label: { StepRow(mark: t.dueNow ? "due" : t.group, text: t.title, claude: t.who == "claude" && t.group != "done", more: t.group == "done" ? (t.proof.flatMap { $0.isEmpty ? nil : $0 } ?? "Done") : t.job != nil ? t.why : t.check ?? "", time: t.group == "done" ? "" : t.due.map { Words.day($0) } ?? "", quiet: t.group == "done") }.buttonStyle(.plain) } } }
        if g.text != g.title { Text("In your words").font(.footnote.weight(.semibold)).foregroundStyle(Color.mute).padding(.top, 8); Text(g.text).foregroundStyle(Color.mute) }
    }
    private func chart(_ m: Goal.Measure, _ by: Double) -> some View {
        let low = min(m.start, m.log.map(\.n).min() ?? 0), day = { (ms: Double) in Date(timeIntervalSince1970: ms / 1000) }
        return Chart {
            RuleMark(y: .value("Goal", m.target)).foregroundStyle(Color.faint.opacity(0.6)).lineStyle(.init(lineWidth: 1, dash: [3, 4])).annotation(position: .top, alignment: .leading, spacing: 3) { Text("Goal \(Words.num(m.target))").font(.caption).foregroundStyle(Color.faint) }
            ForEach(m.log, id: \.at) { p in
                AreaMark(x: .value("Day", day(p.at)), yStart: .value("Start", low), yEnd: .value(m.what, p.n)).foregroundStyle(LinearGradient(colors: [Color.g1.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Day", day(p.at)), y: .value(m.what, p.n)).foregroundStyle(Color.g1).lineStyle(.init(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let p = m.log.last { PointMark(x: .value("Day", day(p.at)), y: .value(m.what, p.n)).foregroundStyle(Color.g1).symbolSize(70) }
        }.chartYScale(domain: min(low, m.target)...max(m.target, m.now)).chartYAxis(.hidden).chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated).day()).foregroundStyle(Color.faint) } }.frame(height: 96)
    }
    private func bar(_ g: Goal) -> some View {
        HStack(spacing: 10) {
            switch g.state {
            case "review": let said = words.trimmingCharacters(in: .whitespacesAndNewlines), kept = g.draft.indices.filter { !off.contains($0) && g.draft[$0].task == nil }, begun = g.draft.contains { $0.task != nil }
                if said.isEmpty { Button(!begun ? "Add all \(Words.count(kept.count, "step")) to my list" : kept.isEmpty ? "That's all of it" : "Add the other \(kept.count) to my list") { run("accept", kept.isEmpty ? "none" : kept.map(String.init).joined(separator: ",")) { off = [] } }.buttonStyle(Main(strong: way == "list")).disabled(kept.isEmpty && !begun) } else { Button("Change the plan") { run("tell", said) { words = ""; typing = false; off = [] } }.buttonStyle(Main()) }
            case "stuck": Button("Try again") { run("again") {} }.buttonStyle(Main())
            case "on": if g.progress >= 1 { Button("I got there") { run("done") { mac.finished += 1 } }.buttonStyle(Main()) } // before that it waits in the menu, so it never covers a step
            case "done": Button("Not yet") { run("undo") {} }.buttonStyle(Main(strong: false))
            default: EmptyView()
            }
        }.disabled(busy).padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func run(_ a: String, _ v: String = "", _ then: @escaping () -> Void) { guard !busy else { return }; busy = true; Task { if await mac.act(key, a, v) { then() }; busy = false } }
}
struct StepRow: View {
    var mark: String; var text: String; var claude = false; var more = ""; var time = ""; var quiet = false
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Ring(group: mark).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) { Text(text).foregroundStyle(quiet ? Color.mute : .ink); if claude { Label("Claude can do this", systemImage: "sparkles").labelStyle(Tight()).font(.footnote).foregroundStyle(Color.blue) }; if !more.isEmpty { Text(more).font(.footnote).foregroundStyle(Color.mute) } }.multilineTextAlignment(.leading)
            Spacer(minLength: 0); if !time.isEmpty { Text(time).font(.footnote).foregroundStyle(mark == "due" ? Color.dawn : .faint) }
        }.font(.callout).padding(.vertical, 10).contentShape(.rect).overlay(alignment: .bottom) { Color.line.frame(height: 0.5).padding(.leading, 32) }.accessibilityElement(children: .combine)
    }
}
