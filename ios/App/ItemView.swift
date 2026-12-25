import SwiftUI

struct ItemView: View {
    @Bindable var mac: Mac; var key: String; var open: (String) -> Void = { _ in }; @State private var number = ""; @State private var text = ""; @State private var busy = false; @State private var sure = false; @State private var lands: String?; @Environment(\.dismiss) private var dismiss; @Environment(\.openURL) private var openURL; @FocusState private var editing: Bool
    var body: some View {
        Group { if let i = mac.state?.items.first(where: { $0.key == key }) { if let j = i.job { JobPage(mac: mac, item: i, job: j) } else { page(i) } } else { Text("This one is finished.").font(.ui(17)).foregroundStyle(Color.mute).frame(maxWidth: .infinity, maxHeight: .infinity) } }
            .toolbarTitleDisplayMode(.inline)
    }
    private func page(_ i: Item) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if i.kind == "task", i.group != "done" { TextField("Task", text: $text, axis: .vertical).font(.ui(24, "Medium", .title2)).foregroundStyle(Color.ink).focused($editing).onAppear { text = i.title }.onChange(of: editing) { _, on in if !on { Task { await save(i) } } } }
                else { Text(i.title).font(.ui(24, "Medium", .title2)).tracking(-0.3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader) }
                if let m = i.mail { if !m.want.isEmpty { Text(m.want).foregroundStyle(Color.ink) }; link(Link(label: m.subject, note: "From \(m.from)", url: m.url)); if i.isOpen { ReplyBlock(mac: mac, item: i) } }
                if let c = i.cal { Label("\(c.title), \(Words.day(c.from)) at \(Words.clock(c.from))", systemImage: "calendar").labelStyle(Tight()).font(.subheadline).foregroundStyle(Color.mute) }
                if ReadyBlock.fits(i) { ReadyBlock(mac: mac, item: i) }
                if i.dueNow { due(i) }
                if let g = i.goal { Button { open("goal:" + g.id) } label: { HStack(spacing: 12) { Image(systemName: "target").foregroundStyle(Color.g2); VStack(alignment: .leading, spacing: 2) { Text(g.title).foregroundStyle(Color.ink); if let c = i.check, !c.isEmpty { Text("Finished when: \(c)").font(.footnote).foregroundStyle(Color.mute) } }; Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.faint) }.multilineTextAlignment(.leading).contentShape(.rect) }.buttonStyle(.plain).padding(.vertical, 4) }
                if i.isOpen { plans(i) }
                if i.canFinish, let g = give(i) {
                    if g.github, !g.branch.isEmpty { line("When you approve") { Menu(to(g) == "pr" ? "Pull request into \(g.main)" : "Your \(g.branch) branch") { Button("Your \(g.branch) branch, on your Mac") { lands = "local" }; Button("A new pull request into \(g.main)") { lands = "pr" } } } }
                    Text("An agent works in its own copy. Nothing in \(i.project) changes until you approve." + (to(g) == "local" && g.unsaved > 0 ? " Your \(g.unsaved == 1 ? "1 unsaved change" : "\(g.unsaved) unsaved changes") won't be in its copy." : "")).font(.footnote).foregroundStyle(Color.mute)
                } else if i.canGive, i.isDesk { Text("Claude can research and write this in its own folder. It can't send, post or buy anything, and you read it before you keep it.").font(.footnote).foregroundStyle(Color.mute) }
                let sub = [i.dueNow ? "" : i.why, i.group == "done" ? i.proof ?? "" : "", i.at > 0 && i.kind != "backup" && !i.isOpen ? Words.ago(i.at) : "", i.kind == "task" ? "" : i.project].filter { !$0.isEmpty }.joined(separator: ", "); if !sub.isEmpty { Text(sub).foregroundStyle(Color.mute) }
                if let a = i.ask, !a.isEmpty { Text(a).font(.ui(17.5, "Medium")).foregroundStyle(Color.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.dot.opacity(0.14), in: .rect(cornerRadius: 14)) }
                if let u = i.issue { LinearLink(mac: mac, item: i, issue: u) { if i.isIssue { dismiss() } } }
                if let n = i.note, !n.isEmpty { head(i.isIssue ? "Description" : "What you asked"); if i.isIssue { Prose(text: n) } else { Text(n).foregroundStyle(Color.mute) } }
                if let q = i.quote, !q.isEmpty { head(i.group == "work" ? "Latest from the agent" : "What it said"); Prose(text: q) }
                if let l = i.links, !l.isEmpty { VStack(spacing: 0) { ForEach(l, id: \.self) { link($0) } } }
                if i.mail != nil, i.isOpen { Text("Once you reply in Gmail, Docket checks this off.").font(.footnote).foregroundStyle(Color.mute) }
                if (i.canGive && can(i)) || (i.mail != nil && i.isOpen) { Button("Start it in Claude on your Mac instead") { start(i) }.foregroundStyle(Color.blue).padding(.top, 10) }
                if i.kind == "task", i.group != "done" { Button("Delete task") { sure = true }.foregroundStyle(Color.mute).padding(.top, 10).confirmationDialog("Delete this task? You can put it back for 30 days.", isPresented: $sure, titleVisibility: .visible) { Button("Delete", role: .destructive) { Task { if await mac.delete(i.key) { dismiss() } } } } }
            }.font(.ui(16)).padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
        }.scrollDismissesKeyboard(.interactively).safeAreaBar(edge: .bottom) { bar(i) }
    }
    /// It's time. Say it's done below, or pick when it comes back.
    private func due(_ i: Item) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(i.why, systemImage: "bell.fill").labelStyle(Tight()).font(.subheadline.weight(.semibold)).foregroundStyle(Color.dawn)
            if let n = i.number { HStack(spacing: 10) { TextField("\(n.prefix(1).uppercased() + n.dropFirst()) now", text: $number).keyboardType(.decimalPad).padding(.horizontal, 16).frame(height: 46).background(Color.panel, in: .capsule); Button("Save") { let v = number; run { if await mac.finish(i.key, value: v, seen: i.due) { mac.finished += 1; dismiss() } } }.buttonStyle(Chip(on: true)).disabled(number.isEmpty) } }
            ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(Soon.allCases, id: \.self) { s in Button(s.rawValue) { run { await mac.remind(i.key, at: s.date()) } }.buttonStyle(Chip()) } } }.scrollIndicators(.hidden).scrollClipDisabled()
        }.padding(.vertical, 6)
    }
    private func line(_ n: String, @ViewBuilder _ f: () -> some View) -> some View { HStack { Text(n).foregroundStyle(Color.mute); Spacer(minLength: 12); f().tint(Color.ink) }.frame(minHeight: 46).overlay(alignment: .bottom) { Color.line.frame(height: 0.5) } }
    /// When it comes back, where it belongs and who does it.
    private func plans(_ i: Item) -> some View {
        VStack(spacing: 0) {
            line("Remind me") { if let d = i.due { DatePicker("Remind me", selection: Binding { Date(timeIntervalSince1970: d / 1000) } set: { v in Task { await mac.remind(key, at: v) } }).labelsHidden(); Button("No reminder", systemImage: "xmark.circle.fill") { Task { await mac.remind(key, at: nil) } }.labelStyle(.iconOnly).foregroundStyle(Color.faint) } else { Menu("Never") { ForEach(Soon.allCases, id: \.self) { s in Button(s.rawValue) { Task { await mac.remind(key, at: s.date()) } } } } } }
            if let d = i.due { line("Repeat") { Picker("Repeat", selection: Binding { i.every ?? "once" } set: { v in Task { await mac.remind(key, at: Date(timeIntervalSince1970: d / 1000), every: v) } }) { Text("Never").tag("once"); ForEach(["day", "weekday", "week", "month"], id: \.self) { Text("E" + Words.every[$0]!.dropFirst()).tag($0) } } } }
            line("Area") { Picker("Area", selection: Binding { i.area ?? "" } set: { v in Task { await mac.act(key, "area", v) } }) { Text("None").tag(""); ForEach(mac.state?.areas ?? [], id: \.self) { Text($0).tag($0) } } }
            line("Project") { Picker("Project", selection: Binding { i.project } set: { set($0) }) { Text("None").tag(""); ForEach(mac.state?.projects ?? [], id: \.name) { Text($0.name).tag($0.name) } } }
            if i.number == nil, i.mail == nil { line("Who does it") { Picker("Who does it", selection: Binding { i.who ?? "you" } set: { v in Task { await mac.act(key, "who", v) } }) { Text("You").tag("you"); Text("Claude").tag("claude") }.pickerStyle(.segmented).frame(width: 170) } }
        }
    }
    private func head(_ s: String) -> some View { Text(s).font(.ui(15.5, "Bold", .headline)).foregroundStyle(Color.ink).padding(.top, 8).accessibilityAddTraits(.isHeader) }
    private func link(_ l: Link) -> some View {
        Button { if let u = URL(string: l.url), u.scheme == "https" { openURL(u) } } label: { VStack(alignment: .leading, spacing: 3) { Text(l.label).font(.ui(16.5, "Medium")).foregroundStyle(Color.ink); Text(l.note).font(.ui(15)).foregroundStyle(l.bad == true ? Color.dawn : l.note.contains("passed") ? Color.good : Color.mute) }.multilineTextAlignment(.leading).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Color.line.frame(height: 1) }.contentShape(.rect) }.buttonStyle(.plain).disabled(l.url.isEmpty)
    }
    private func bar(_ i: Item) -> some View {
        HStack(spacing: 10) {
            if i.group == "done" { Button("Bring back") { run { await mac.act(i.key, "undo") } }.buttonStyle(Main()) } else if ReadyBlock.fits(i), i.prep?.ready == true, i.prep?.finishes == false, let p = mac.state?.pick(i.key), p.state == "open", p.slot != "claude" { Button("I did my part") { run { await mac.part(i); dismiss() } }.buttonStyle(Main()); Button("All of it") { run { await mac.done(i); dismiss() } }.buttonStyle(Main(strong: false)) } else {
                if i.group != "work", i.number == nil { Button(i.isIssue ? "Hide here" : "Mark done") { run { await mac.done(i); dismiss() } }.buttonStyle(Main(strong: (i.kind == "session" && i.session == "") || i.mail == nil && ((i.dueNow && i.who != "claude") || (i.isOpen && !i.canGive)))) }
                if i.kind == "session" { if i.session != "" { Button("Open on Mac") { run { if await mac.act(i.key, "open") { mac.say("It's open on your Mac.") } } }.buttonStyle(Main()) } } else if i.canGive, can(i) { Button("Give to an agent") { run { await save(i); if await mac.act(i.key, "give", give(i).map(to) ?? "") { mac.given += 1; mac.say("An agent has it."); if i.isIssue { dismiss() } } } }.buttonStyle(Main(strong: !i.dueNow || i.who == "claude")) } else if let m = i.mail, i.isOpen { Button("Reply in Gmail") { if let u = URL(string: m.url), u.scheme == "https" { openURL(u) } }.buttonStyle(Main(strong: true)) } else if i.canGive || !i.isOpen { Button("Start on Mac") { start(i) }.buttonStyle(Main()) }
            }
        }.disabled(busy).padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func run(_ f: @escaping () async -> Void) { busy = true; Task { await f(); busy = false } }
    private func give(_ i: Item) -> Give? { mac.state?.projects.first { $0.name == i.project }?.give }
    private func can(_ i: Item) -> Bool { i.isDesk || give(i) != nil }
    private func to(_ g: Give) -> String { lands ?? g.lands }
    private func start(_ i: Item) { run { await save(i); if await mac.act(i.key, "start") { mac.say("It's typed into Claude on your Mac. Press send there."); if i.isIssue { dismiss() } } } }
    private func save(_ i: Item) async { guard i.kind == "task" else { return }; let t = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { text = i.title; return }; if t != i.title { await mac.act(i.key, "edit", t) } }
    private func set(_ p: String) { Task { await mac.act(key, "project", p) } }
}
/// The Linear issue behind a task. Marking it done there is the one thing that changes Linear, so it asks first.
struct LinearLink: View {
    @Bindable var mac: Mac; var item: Item; var issue: Issue; var after: () -> Void; @State private var sure = false; @Environment(\.openURL) private var openURL
    var body: some View {
        HStack(spacing: 10) {
            Button { if let u = URL(string: issue.url), u.scheme == "https" { openURL(u) } } label: { Label(issue.name, systemImage: "arrow.up.right.square") }.foregroundStyle(Color.blue)
            Spacer(minLength: 0); if item.group == "next" || item.job?.state == "kept" { Button("Mark done in Linear") { sure = true }.foregroundStyle(Color.ink).padding(.horizontal, 14).frame(height: 36).background(Color.up, in: .capsule) }
        }.font(.subheadline.weight(.medium)).frame(minHeight: 44).confirmationDialog("Mark \(issue.name) done in Linear?", isPresented: $sure, titleVisibility: .visible) { Button("Mark done") { Task { if await mac.linear(item) { after() } } } } message: { Text("People in your workspace will see the change.") }
    }
}
