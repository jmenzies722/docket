import SwiftUI

enum Page: Hashable { case today, soon, goals, done }
struct RootView: View {
    @Bindable var mac: Mac; @State private var page = Page.today; @State private var writing = false; @State private var settings = false; @State private var only: String?
    @State private var paths: [Page: [String]] = [:]; @Namespace private var space; @Environment(\.scenePhase) private var phase
    var body: some View {
        TabView(selection: $page) {
            Tab("Today", systemImage: "tray", value: Page.today) { stack(.today) { TodayPage(mac: mac, only: only, open: open) { goal in if goal { page = .goals }; writing = true } } }
            Tab("Upcoming", systemImage: "calendar", value: Page.soon) { stack(.soon) { SoonPage(mac: mac, only: only, open: open) } }
            Tab("Goals", systemImage: "target", value: Page.goals) { stack(.goals) { GoalsPage(mac: mac, only: only, space: space, open: open) } }
            Tab("Done", systemImage: "checkmark.circle", value: Page.done) { stack(.done) { DonePage(mac: mac, only: only, open: open) } }
        }.tint(Color.blue)
            .overlay(alignment: .bottom) { if (paths[page] ?? []).isEmpty { Bottom(page: Binding { page } set: { paths[$0] = []; page = $0 }, need: mac.state?.group("need").count ?? 0) { writing = true }.transition(.move(edge: .bottom).combined(with: .opacity)) } }.ignoresSafeArea(.keyboard).animation(.snappy(duration: 0.28), value: (paths[page] ?? []).isEmpty)
            .overlay(alignment: .top) { toast }.sheet(isPresented: $settings) { SettingsView(mac: mac) }
            .sheet(isPresented: $writing) { Compose(mac: mac, goal: page == .goals) { k in if let k { page = .goals; paths[.goals] = [k] } } }
            .sensoryFeedback(.success, trigger: mac.finished).sensoryFeedback(.impact(weight: .heavy), trigger: mac.given).sensoryFeedback(.selection, trigger: page)
            .onChange(of: mac.opened, initial: true) { _, k in guard let k else { return }; mac.opened = nil; settings = false; writing = false; page = .today; paths[.today] = k == "day:close" ? [] : [k] }
            .task(id: phase) { guard phase == .active else { return }; while !Task.isCancelled { await mac.look(); try? await Task.sleep(for: .seconds(mac.trouble == nil ? 4 : 8)) } }
    }
    private func open(_ k: String) { paths[page, default: []].append(k) }
    private func stack(_ p: Page, @ViewBuilder _ v: () -> some View) -> some View {
        NavigationStack(path: Binding { paths[p] ?? [] } set: { paths[p] = $0 }) {
            Group { if mac.state != nil { v() } else { waiting } }.background { Air() }.toolbarVisibility(.hidden, for: .tabBar)
                .toolbar { ToolbarItem(placement: .topBarLeading) { filter }; ToolbarItem(placement: .topBarTrailing) { Button("Settings", systemImage: "gearshape") { settings = true } } }.toolbarTitleDisplayMode(.inline)
                .navigationDestination(for: String.self) { k in Group { if k == "day:plan" { DayPage(mac: mac, open: open) } else if k.hasPrefix("goal:") { GoalPage(mac: mac, key: k, open: open).glides(p == .goals ? k : nil, space) } else { ItemView(mac: mac, key: k, open: open) } }.background { Air() }.toolbarVisibility(.hidden, for: .tabBar) }
        }
    }
    private var filter: some View {
        Menu {
            Picker("Show", selection: $only) {
                Label("Everything", systemImage: "square.stack").tag(String?.none)
                Section("Areas") { ForEach(mac.state?.areas ?? [], id: \.self) { Label($0, systemImage: $0.areaIcon).tag(String?.some($0)) } }
                Section("Projects") { ForEach((mac.state?.projects ?? []).filter { p in mac.state!.items.contains { $0.project == p.name } }, id: \.name) { Text($0.name).tag(String?.some("#" + $0.name)) } }
            }.pickerStyle(.inline)
        } label: { if let only { Label(only.trimmingCharacters(in: ["#"]), systemImage: only.hasPrefix("#") ? "folder.fill" : only.areaIcon).labelStyle(.titleAndIcon) } else { Label("Show one area", systemImage: "line.3.horizontal.decrease") } }
    }
    @ViewBuilder private var waiting: some View { if let t = mac.trouble { ContentUnavailableView { Text("Can't see your Mac") } description: { Text(t) } actions: { Button("Try again") { Task { await mac.look() } }.buttonStyle(.glassProminent) } } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) } }
    @ViewBuilder private var toast: some View { if let t = mac.toast { HStack(spacing: 14) { Text(t).foregroundStyle(Color.ink); if mac.lastDone != nil || mac.lastGone != nil || mac.lastPart != nil { Button("Undo") { Task { await mac.undo() } }.foregroundStyle(Color.blue).fontWeight(.semibold) } }.font(.callout).padding(.horizontal, 18).padding(.vertical, 13).glass(22).padding(.horizontal, 20).padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity)) } }
}

/// One page of rows, with its headline.
struct Rows<Head: View, Content: View>: View {
    @Bindable var mac: Mac; @ViewBuilder var head: Head; @ViewBuilder var content: Content
    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 14) { if mac.trouble != nil { Label(mac.waiting > 0 ? "Away from your Mac. \(Words.count(mac.waiting, "change")) to send." : "Away from your Mac. Reminders still work.", systemImage: "wifi.slash").font(.footnote.weight(.medium)).foregroundStyle(Color.mute) }; head }.listRowInsets(.init(top: 0, leading: 20, bottom: 4, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear)
            content
        }.listStyle(.plain).scrollContentBackground(.hidden).contentMargins(.bottom, 64, for: .scrollContent).environment(\.defaultMinListRowHeight, 10).refreshable { await mac.look() }.animation(.spring(duration: 0.45, bounce: 0.2), value: (mac.state?.items.map { $0.key + $0.group } ?? []) + (mac.state?.loop.map { l in l.picks.map { $0.key + $0.state } + ["\(l.open) \(l.closed) \(l.number != nil)"] } ?? []))
    }
}
struct Hero: View { var title: String; var sub: String; var body: some View { VStack(alignment: .leading, spacing: 3) { Text(title).font(.title2.bold()).tracking(-0.4).foregroundStyle(Color.ink).contentTransition(.numericText()).accessibilityAddTraits(.isHeader); if !sub.isEmpty { Text(sub).font(.footnote).foregroundStyle(Color.mute) } } } }
struct Head: View { var name: String; var n = 0; var body: some View { HStack(spacing: 6) { Text(name).fontWeight(.semibold).foregroundStyle(Color.mute); if n > 0 { Text("\(n)").foregroundStyle(Color.faint) } }.font(.footnote).listRowInsets(.init(top: 14, leading: 20, bottom: 0, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear).accessibilityAddTraits(.isHeader) } }
struct Quiet: View { var text: String; var body: some View { Text(text).font(.subheadline).foregroundStyle(Color.faint).listRowInsets(.init(top: 8, leading: 20, bottom: 8, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear) } }
extension ListState {
    func shown(_ g: String, _ only: String?) -> [Item] { group(g).filter { $0.key != "day:close" }.filter { only == nil || (only!.hasPrefix("#") ? $0.project == only!.dropFirst() : $0.area == only) } }
    func goals(_ only: String?) -> [Goal] { (goals ?? []).filter { only == nil || $0.area == only } }
}
/// Today: your three things on one line and the evening at its end, or, for one area, one thing to start with and two after it. Then what Claude can take, and everything else behind one line. The first card stays put when something new arrives, until you act on it or skip it.
struct TodayPage: View {
    @Bindable var mac: Mac; var only: String?; var open: (String) -> Void; var write: (Bool) -> Void; @State private var top = ""; @State private var skipped: Set<String> = []; @State private var full: Set<String> = []
    var body: some View {
        if let s = mac.state {
            let line = only == nil && s.loop?.picks.isEmpty == false ? s.loop : nil, on = Set(line?.picks.map(\.key) ?? [])
            let asks = s.shown("need", only).filter { !on.contains($0.key) }, need = asks.filter { $0.kind != "session" } + asks.filter { $0.kind == "session" } // your own tasks and goals before Claude Code chats
            let next0 = s.shown("next", only).filter { !on.contains($0.key) }, work = s.shown("work", only).filter { !on.contains($0.key) } + next0.filter { $0.job?.state == "waiting" }.sorted { ($0.job?.place ?? 0) < ($1.job?.place ?? 0) }, next = next0.filter { $0.job?.state != "waiting" }, end = (Words.start(.now).timeIntervalSince1970 + 86400) * 1000, soon = next.filter { ($0.due ?? .infinity) < end }, rest = soon + next.filter { $0.due == nil }, did = s.shown("done", only).filter { $0.at >= end - 86_400_000 }.count
            let first = line != nil ? nil : need.first { $0.key == top } ?? need.first { !skipped.contains($0.key) } ?? need.first, then = need.filter { $0.key != first?.key }
            let chats = then.dropFirst(2).filter { $0.kind == "session" }, own = then.dropFirst(2).filter { $0.kind != "session" }, hidden = [own.isEmpty ? "" : "\(own.count) more for you", chats.isEmpty ? "" : Words.count(chats.count, "Claude chat"), rest.isEmpty ? "" : "\(rest.count) for later"].filter { !$0.isEmpty }.joined(separator: ", ")
            Rows(mac: mac) { HStack { Hero(title: line.map(Thread3.title) ?? (first == nil ? "You're clear." : "Just this, for now."), sub: Words.start(.now).formatted(.dateTime.weekday(.wide).month(.wide).day())); Spacer(); if did > 0 { DayRing(done: did, left: need.count + soon.count + (line?.picks.filter { $0.state == "open" }.count ?? 0)) } } } content: {
                if let line { Thread3(mac: mac, loop: line, open: open) }
                if let first { Focus(mac: mac, item: first, open: open, skip: then.isEmpty ? nil : { withAnimation(.spring(duration: 0.4, bounce: 0.15)) { skipped.insert(first.key); if need.allSatisfy({ skipped.contains($0.key) }) { skipped = [] }; top = need.first { !skipped.contains($0.key) && $0.key != first.key }?.key ?? "" } }).id("card " + first.key).transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity)).quietRow(top: 6, bottom: 8) }
                if !then.isEmpty { Head(name: line == nil ? "Up next" : "Also waiting for you"); ForEach(then.prefix(2)) { Line(mac: mac, item: $0, open: open) } }
                AtWork(mac: mac, items: work, open: open)
                Offers(mac: mac, items: offers(s, first?.key).filter { !on.contains($0.key) })
                if fresh(s) {
                    Head(name: "Good places to start")
                    Starter(icon: "target", tint: .g2, title: "Reach a goal", note: "Say what you want. Claude writes the steps and takes the ones it can.") { write(true) }
                    Starter(icon: "calendar", tint: .blue, title: "Remember something", note: "Type it with a time, and it comes back until it's done.") { write(false) }
                    Starter(icon: "sparkles", tint: .blue, title: "Hand something to an agent", note: "It works on its own, and you check what it made.") { write(false) }
                }
                if only == nil, let d = s.day { DayStrip(mac: mac, day: d, open: open) }
                if !hidden.isEmpty {
                    Button { flip("rest") } label: { HStack { VStack(alignment: .leading, spacing: 2) { Text("Everything else").font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text(hidden).font(.footnote).foregroundStyle(Color.mute) }; Spacer(); Turn(on: full.contains("rest")) }.frame(minHeight: 52).contentShape(.rect) }.buttonStyle(.plain).accessibilityValue(full.contains("rest") ? "Open" : "Closed").quietRow(top: 12, bottom: 0)
                    if full.contains("rest") { part(Array(own), "Also for you", 5); part(Array(chats), "Claude chats", 4); part(rest, "Later", 4) }
                }
                if need.isEmpty, hidden.isEmpty, line == nil, !fresh(s) { Quiet(text: "Add something below, like “call the bank tomorrow 9am”.") }
            }.onChange(of: first?.key, initial: true) { top = first?.key ?? "" }
        }
    }
    /// Nothing of your own yet.
    private func fresh(_ s: ListState) -> Bool { only == nil && !(s.goals ?? []).contains { $0.state != "done" } && !s.items.contains { $0.kind == "task" && $0.group != "done" } }
    private func flip(_ n: String) { withAnimation(.snappy) { if full.remove(n) == nil { full.insert(n) } } }
    /// What Claude could take off the list: steps it said it can do, and tasks in a project it can copy. Three agents work at once, so it only offers as many as are free.
    private func offers(_ s: ListState, _ not: String?) -> [Item] {
        let a = (s.shown("need", only) + s.shown("next", only)).filter { i in let copy = s.projects.first { $0.name == i.project }?.give != nil; return i.key != not && i.isOpen && i.number == nil && i.canGive && (i.isDesk || copy) && (i.who == "claude" || copy) }
        return Array((a.filter { $0.who == "claude" } + a.filter { $0.who != "claude" }).prefix(max(0, 3 - s.items.filter { ["working", "waiting"].contains($0.job?.state ?? "") }.count)))
    }
    /// A few rows, and the rest when you ask.
    @ViewBuilder private func part(_ a: [Item], _ n: String, _ cap: Int) -> some View {
        if !a.isEmpty {
            let all = full.contains(n) || a.count <= cap + 1
            Head(name: n, n: a.count); ForEach(all ? a : Array(a.prefix(cap))) { Line(mac: mac, item: $0, open: open) }
            if a.count > cap + 1 { Button(all ? "Show less" : "Show \(a.count - cap) more") { flip(n) }.buttonStyle(.plain).font(.footnote.weight(.medium)).foregroundStyle(Color.mute).frame(minHeight: 36).padding(.leading, 30).contentShape(.rect).quietRow(top: 0, bottom: 0) }
        }
    }
}
struct Starter: View { var icon: String; var tint: Color; var title: String; var note: String; var go: () -> Void; var body: some View { Button(action: go) { HStack(spacing: 12) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(tint).frame(width: 22); VStack(alignment: .leading, spacing: 2) { Text(title).font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text(note).font(.footnote).foregroundStyle(Color.mute) }.multilineTextAlignment(.leading); Spacer(minLength: 0); Turn(on: false) }.frame(minHeight: 56).contentShape(.rect) }.buttonStyle(.plain).quietRow(top: 2, bottom: 2) } }
struct Turn: View { var on: Bool; var body: some View { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.faint).rotationEffect(.degrees(on ? 90 : 0)).accessibilityHidden(true) } }
/// What Claude can take off the list, one tap away.
struct Offers: View {
    @Bindable var mac: Mac; var items: [Item]; @State private var on = false; @State private var out: Set<String> = []; @State private var busy = false
    var body: some View {
        if !items.isEmpty {
            let kept = items.filter { !out.contains($0.key) }
            VStack(alignment: .leading, spacing: 0) {
                Button { withAnimation(.snappy) { on.toggle() } } label: { HStack(spacing: 12) { Image(systemName: "sparkles").font(.system(size: 16, weight: .semibold)).frame(width: 18); Text("Claude can take \(items.count > 1 ? "\(items.count) things" : "one thing") off your list").font(.callout.weight(.semibold)).multilineTextAlignment(.leading); Spacer(minLength: 0); Turn(on: on) }.foregroundStyle(Color.blue).frame(minHeight: 50).contentShape(.rect) }.buttonStyle(.plain).accessibilityValue(on ? "Open" : "Closed")
                if on {
                    ForEach(items) { i in Button { withAnimation(.snappy) { if out.remove(i.key) == nil { out.insert(i.key) } } } label: { HStack(spacing: 12) { Ring(group: out.contains(i.key) ? "next" : "pick"); VStack(alignment: .leading, spacing: 2) { Text(i.title.components(separatedBy: "\n")[0]).font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text(i.goal.map { "For \($0.title)" } ?? (i.project.isEmpty ? i.area ?? "" : i.project)).font(.footnote).foregroundStyle(Color.mute) }.lineLimit(1); Spacer(minLength: 0) }.frame(minHeight: 48).contentShape(.rect) }.buttonStyle(.plain).accessibilityAddTraits(out.contains(i.key) ? [] : .isSelected) }
                    Button { busy = true; Task { if await mac.hand(kept) { withAnimation(.snappy) { on = false } }; busy = false } } label: { if busy { ProgressView().tint(.white) } else { Text(kept.count > 1 ? "Start \(kept.count) agents" : "Start an agent") } }.buttonStyle(Main()).disabled(kept.isEmpty || busy).padding(.top, 10)
                    Text("You check the work before it counts.").font(.footnote).foregroundStyle(Color.mute).frame(maxWidth: .infinity).padding(.vertical, 10)
                }
            }.padding(.horizontal, on ? 14 : 0).background { if on { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.action.opacity(0.1)) } }.quietRow(top: 8, bottom: 0)
        }
    }
}
/// The one thing to start with, and what you can do about it right here. Swipe it left for the next one, or right when it's done.
struct Focus: View {
    @Bindable var mac: Mac; var item: Item; var open: (String) -> Void; var skip: (() -> Void)?; /** One of today's three, or the next step on a goal's own page, and whether it's evening. */ var pick: Loop.Pick?; var ask = false; var leads = true; @State private var busy = false; @State private var x = 0.0; @State private var moved = false; @GestureState private var pulling = false; @Environment(\.openURL) private var visit; @Environment(\.accessibilityReduceMotion) private var still
    private var mine: Bool { item.isOpen && item.number == nil }
    private var yours: Bool { pick != nil && mine && item.mail == nil && pick?.slot != "claude" }
    private var name: String { let t = item.title.components(separatedBy: "\n")[0]; return yours && !ask && item.prep?.ready == true ? item.prep!.small : t }
    private var about: String {
        let i = item, t = i.title.components(separatedBy: "\n")[0]; if i.job?.state == "question" { return i.ask ?? "" }; guard yours else { return [i.why, i.goal.map { "For \($0.title)" } ?? ""].filter { !$0.isEmpty }.joined(separator: ". ") }
        if ask { return "Did you do it? Not today is fine: it comes back tomorrow, smaller." }
        switch i.prep?.state { case "ready": return "About \(Words.num(i.prep!.minutes)) min. \(i.prep!.finishes ? "That finishes" : "The first part of") “\(t)”."; case "thinking": return "Claude is getting this ready for you…"; case "stuck": return "Claude couldn't get this ready. \(i.prep!.why)"; default: return [i.why, i.check ?? ""].filter { !$0.isEmpty }.joined(separator: ". ") }
    }
    /// Your own two get their own buttons: start the small part, say you did it, or let it come back smaller.
    @ViewBuilder private var answers: some View {
        let i = item, r = i.prep, yes = { press { await mac.done(i) } }, some = { press { await mac.part(i) } }, later = { press { await mac.remind(i.key, at: Soon.tomorrow.date()) } }
        if ask { HStack(spacing: 8) { Button("Yes", action: yes).buttonStyle(OnCard()); Button("Part of it", action: some).buttonStyle(OnCard(strong: false)); Button("Not today", action: later).buttonStyle(OnCard(strong: false)) } }
        else if r?.ready == true { VStack(spacing: 8) { Button("Start") { tap(i.key) }.buttonStyle(OnCard()); HStack(spacing: 8) { if r!.finishes || pick?.slot.isEmpty != false { Button("I did it", action: yes).buttonStyle(OnCard(strong: false)) } else { Button("I did my part", action: some).buttonStyle(OnCard(strong: false)) }; Button("Tomorrow", action: later).buttonStyle(OnCard(strong: false)) } } }
        else { VStack(spacing: 8) { HStack(spacing: 8) { Button("I did it", action: yes).buttonStyle(OnCard()); Button("Tomorrow", action: later).buttonStyle(OnCard(strong: false)) }; if r?.state != "thinking", r?.state != "none" { Button { press { await mac.loop("prep", i.key) } } label: { Label("Make it easy to start", systemImage: "sparkles") }.buttonStyle(OnCard(strong: false)) } } }
    }
    var body: some View {
        let i = item, j = i.job, asks = j?.state == "question", claude = i.who == "claude" && i.canGive, from = !i.project.isEmpty ? i.project : i.area.flatMap { $0.isEmpty ? nil : $0 } ?? (i.kind == "session" ? "Claude chat" : "Now")
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) { if i.project.isEmpty, let a = i.area, !a.isEmpty { Image(systemName: a.areaIcon).accessibilityHidden(true) }; Text(from); Spacer(); if let skip { Button(pick == nil ? "Skip" : "Swap") { if !moved { skip() } }.buttonStyle(.plain).frame(minWidth: 44, minHeight: 36, alignment: .trailing).contentShape(.rect) } }.frame(minHeight: 36).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
            Button { tap(i.key) } label: { VStack(alignment: .leading, spacing: 6) { Text(name).font(.title2.bold()).tracking(-0.4).foregroundStyle(.white).lineLimit(3); if !about.isEmpty { Text(about).font(.subheadline).foregroundStyle(.white.opacity(0.86)).lineLimit(asks || yours ? 4 : 2) }; if let v = j?.verdict { Label(v.text, systemImage: v.tone == "good" ? "checkmark.seal.fill" : "exclamationmark.circle.fill").labelStyle(Tight()).font(.subheadline.weight(.medium)).foregroundStyle(.white).padding(.top, 4) } }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain)
            if yours { answers.disabled(busy).padding(.top, 16) } else { HStack(spacing: 8) {
                if mine {
                    if let m = i.mail, let u = URL(string: m.url) { Button("Reply") { if !moved { visit(u) } }.buttonStyle(OnCard()) } else if claude { Button { press { _ = await mac.hand(i) } } label: { Label("Start with an agent", systemImage: "sparkles") }.buttonStyle(OnCard()) } else { Button("I did it") { press { await mac.done(i) } }.buttonStyle(OnCard()) }
                    Button("Tomorrow") { press { await mac.remind(i.key, at: Soon.tomorrow.date()) } }.buttonStyle(OnCard(strong: false)).frame(maxWidth: 124)
                } else if asks, let o = j?.options, (1...2).contains(o.count), o.allSatisfy({ $0.count < 22 }) {
                    ForEach(Array(o.enumerated()), id: \.offset) { n, w in Button(w) { press { if await mac.act(i.key, "tell", w) { mac.say("Sent. The same agent is picking it up.") } } }.buttonStyle(OnCard(strong: n == 0)) }
                } else { Button(i.number != nil ? "Update the number" : i.kind == "goal" ? i.why.contains("ready") ? "See the plan" : "Open the goal" : i.kind == "day" ? "See the plan" : j?.state == "question" || i.ask?.isEmpty == false ? "Answer" : j?.state == "review" ? j?.desk == true ? "Read it" : "Review" : "Open") { tap(i.key) }.buttonStyle(OnCard()); if i.kind == "session" { Button("Done") { press { await mac.done(i) } }.buttonStyle(OnCard(strong: false)).frame(maxWidth: 124) } }
            }.disabled(busy).padding(.top, 16) }
            if yours, leads, let g = i.goal, let m = mac.state?.result(g.id) { Toward(result: m, quiet: true) { tap("goal:" + g.id) }.padding(.top, 14) }
        }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 20)
            .background { Indigo() }
            .offset(x: x).rotationEffect(.degrees(still ? 0 : x / 45), anchor: .bottom)
            .background { HStack { if mine { Label("Done", systemImage: "checkmark").foregroundStyle(Color.good).opacity(x > 24 ? min(1, x / 90) : 0) }; Spacer(); if skip != nil { Label(pick == nil ? "Next" : "Swap", systemImage: pick == nil ? "arrow.right" : "arrow.triangle.2.circlepath").foregroundStyle(Color.mute).opacity(x < -24 ? min(1, -x / 90) : 0) } }.font(.subheadline.weight(.semibold)).padding(.horizontal, 6).accessibilityHidden(true) }
            .simultaneousGesture(DragGesture(minimumDistance: 24).updating($pulling) { _, on, _ in on = true }.onChanged { g in guard !busy, abs(g.translation.width) > abs(g.translation.height) * 1.4 else { return }; moved = true; let d = g.translation.width; x = d > 0 && !mine || d < 0 && skip == nil ? d * 0.15 : d }.onEnded { g in
                let d = x; if d > 110, mine { withAnimation(.easeOut(duration: 0.2)) { x = 500 }; run { await mac.done(item); try? await Task.sleep(for: .milliseconds(700)); x = 0 } } else if d < -90, let skip { skip(); if pick != nil { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { x = 0 } } } else { withAnimation(.spring(duration: 0.4, bounce: 0.35)) { x = 0 } }
            })
            // The card travels with the finger, so lifting it would also press whatever is under it. Taps wait until the pull is over, and the card goes home if scrolling takes the finger away.
            .onChange(of: pulling) { _, on in if !on { Task { try? await Task.sleep(for: .milliseconds(80)); moved = false; if !busy, x != 0 { withAnimation(.spring(duration: 0.4, bounce: 0.35)) { x = 0 } } } } }
            .sensoryFeedback(.impact(weight: .medium), trigger: abs(x) > 100) { _, on in on }
            .accessibilityElement(children: .contain)
    }
    private func tap(_ k: String) { if !moved { open(k) } }
    private func press(_ f: @escaping () async -> Void) { if !moved { run(f) } }
    private func run(_ f: @escaping () async -> Void) { guard !busy else { return }; busy = true; Task { await f(); busy = false } }
}
struct SoonPage: View {
    @Bindable var mac: Mac; var only: String?; var open: (String) -> Void
    var body: some View {
        if let s = mac.state {
            let all = s.shown("next", only).filter { $0.due != nil }.sorted { $0.due! < $1.due! }, from = Words.start(.now).addingTimeInterval(86400 - 5 * 3600).timeIntervalSince1970 * 1000, plans = only == nil ? (s.day?.events ?? []).filter { $0.mine == nil && $0.from >= from } : [], day = { (ms: Double) in Words.start(Date(timeIntervalSince1970: ms / 1000)) }, noon = { (e: CalEvent) in e.allDay ? e.from + 43_200_000 : e.from }, days = Set(all.map { day($0.due!) } + plans.map { day(noon($0)) }).sorted()
            Rows(mac: mac) { Hero(title: "Upcoming", sub: all.isEmpty ? "" : "\(Words.count(all.count, "reminder")) set") } content: {
                if days.isEmpty { Quiet(text: "Nothing coming up. Type a time with a task and it lands here.") }
                ForEach(days, id: \.self) { d in let a = all.filter { day($0.due!) == d }; Head(name: Words.day(d.timeIntervalSince1970 * 1000), n: a.count); ForEach(plans.filter { day(noon($0)) == d }) { e in SlotRow(slot: .init(id: e.id, title: e.title, from: e.from, to: e.to, allDay: e.allDay, color: e.color)).quietRow(top: 0, bottom: 0) }; ForEach(a) { Line(mac: mac, item: $0, open: open, clock: true) } }
            }
        }
    }
}
/// A row, with what you can do by swiping it.
struct Line: View {
    @Bindable var mac: Mac; var item: Item; var open: (String) -> Void; var up: Bool?; var down: Bool?; /** Under a heading that already says the day. */ var clock = false
    var body: some View {
        let i = item
        Button { open(i.key) } label: { Row(item: i, clock: clock, color: mac.state?.projects.first { $0.name == i.project }?.color, finish: i.canFinish ? { Task { await mac.done(i) } } : nil) }.buttonStyle(.plain).strand(up, down)
            .listRowInsets(.init(top: 0, leading: 20, bottom: 0, trailing: 20)).listRowBackground(Color.clear).listRowSeparator(.hidden)
            .accessibilityActions { if i.canFinish { Button("Mark done") { Task { await mac.done(i) } } }; if can { Button("Give to an agent") { give() } }; if i.isOpen { Button("Tomorrow") { tomorrow() } } }
            .swipeActions(edge: .trailing) {
                if i.group == "done" { Button("Bring back", systemImage: "arrow.uturn.backward") { Task { await mac.act(i.key, "undo") } }.tint(Color.action) }
                else if i.group != "work", i.kind != "goal", i.kind != "day", i.number == nil { Button(i.kind == "issue" ? "Hide" : (i.job?.files.isEmpty ?? true) ? "Done" : "Drop", systemImage: "checkmark") { Task { await mac.done(i) } }.tint(Color.good) }
                if i.isOpen { Button("Tomorrow", systemImage: "sun.horizon") { tomorrow() }.tint(Color.dot) }
            }
            .swipeActions(edge: .leading) { if can { Button("Give to an agent", systemImage: "sparkles") { give() }.tint(Color.action) } }
    }
    private var can: Bool { item.canGive && (item.isDesk || mac.state?.projects.first { $0.name == item.project }?.give != nil) }
    private func tomorrow() { Task { await mac.remind(item.key, at: Soon.tomorrow.date()) } }
    private func give() { Task { if await mac.act(item.key, "give", mac.state?.projects.first { $0.name == item.project }?.give?.lands ?? "") { mac.given += 1; mac.say("An agent has it.") } } }
}
struct Row: View {
    var item: Item; var clock = false; var color: String?; var finish: (() -> Void)?; @State private var hit = false
    var body: some View {
        HStack(spacing: 12) {
            if let finish { Button { hit = true; finish() } label: { Ring(group: hit ? "done" : item.dueNow ? "due" : item.group).scaleEffect(hit ? 1.25 : 1).animation(.spring(duration: 0.35, bounce: 0.6), value: hit).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).padding(.horizontal, -13).padding(.vertical, -8).accessibilityLabel("Mark done").onChange(of: item.due) { hit = false }.onChange(of: item.group) { hit = false } } else { Ring(group: item.group) }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title.components(separatedBy: "\n")[0]).font(.callout.weight(.medium)).foregroundStyle(item.group == "done" ? Color.mute : .ink).lineLimit(1)
                if !sub.isEmpty || !warm.isEmpty { HStack(spacing: 7) { if !warm.isEmpty { Text(warm).foregroundStyle(Color.mute).layoutPriority(1) }; Text(sub).foregroundStyle(Color.faint) }.font(.footnote).lineLimit(1) }
            }; Spacer(minLength: 0)
            HStack(spacing: 7) { if !time.isEmpty { Text(time).font(.footnote).monospacedDigit().foregroundStyle(Color.faint) }; if !item.project.isEmpty { Circle().fill(color.map(Color.init(hex:)) ?? .faint).frame(width: 8, height: 8).accessibilityLabel(item.project) } else if let a = item.area { Image(systemName: a.areaIcon).font(.footnote).foregroundStyle(Color.area(a)).accessibilityLabel(a) } }.frame(minWidth: 20, alignment: .trailing)
        }.frame(minHeight: 48).contentShape(.rect).accessibilityElement(children: finish == nil ? .combine : .contain)
    }
    private var warm: String { item.group == "need" || item.kind == "backup" ? item.why : "" }
    private var sub: String { if item.group == "done", let p = item.proof, !p.isEmpty { return p }; if warm.isEmpty, !item.why.isEmpty { return item.why }; if let g = item.goal, item.job == nil { return "For \(g.title)" }; return "" }
    private var time: String { if item.isOpen, let d = item.due { return item.group == "need" ? "" : !clock && Words.day(d) != "Today" ? Words.day(d) : Words.clock(d) }; return item.group == "done" || item.job != nil || item.kind == "session" ? Words.ago(item.at) : "" }
}
