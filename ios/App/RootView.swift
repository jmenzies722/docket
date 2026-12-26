import SwiftUI

enum Page: Hashable { case today, soon, goals, done }
struct RootView: View {
    @Bindable var mac: Mac; @State private var page = Page.today; @State private var writing = false; @State private var talking = false; @State private var settings = false; @State private var only: String?; /** A filter to turn on when the conversation takes you to a page, and whether it's Settings you want. */ @State private var jump: String?; @State private var setup = false
    @State private var paths: [Page: [String]] = [:]; @State private var tops: [Page: Int] = [:]; @State private var side = 1.0; @Namespace private var space; @Environment(\.scenePhase) private var phase
    var body: some View {
        TabView(selection: $page) {
            Tab("Today", image: "i.now", value: Page.today) { stack(.today) { TodayPage(mac: mac, only: only, jump: $jump, open: open) { goal in if goal { page = .goals }; writing = true } } }
            Tab("Upcoming", image: "i.soon", value: Page.soon) { stack(.soon) { SoonPage(mac: mac, only: only, jump: $jump, open: open) } }
            Tab("Goals", image: "i.goals", value: Page.goals) { stack(.goals) { GoalsPage(mac: mac, only: only, space: space, open: open) } }
            Tab("Done", image: "i.done", value: Page.done) { stack(.done) { DonePage(mac: mac, only: only, open: open) } }
        }.tint(Color.blue)
            .overlay(alignment: .bottom) { if (paths[page] ?? []).isEmpty { Bottom(page: Binding { page } set: { move($0) }, need: mac.state.map { Places($0).ask.count } ?? 0, again: { tops[page, default: 0] += 1 }, talk: mac.state?.talk == nil ? nil : { talking = true }) { writing = true }.transition(.move(edge: .bottom).combined(with: .opacity)) } }.ignoresSafeArea(.keyboard).animation(.snappy(duration: 0.28), value: (paths[page] ?? []).isEmpty)
            .overlay(alignment: .top) { toast }.alert("Delete “\(mac.sure?.title ?? "")”?", isPresented: Binding { mac.sure != nil } set: { if !$0 { mac.sure = nil } }, presenting: mac.sure) { q in Button("Cancel", role: .cancel) { }; Button("Delete", role: .destructive) { Task { _ = await mac.delete(q.key, q.title) } } } message: { Text($0.ask) }.onAppear { mac.close = { k in let here = paths[page]?.contains(k) == true; for p in paths.keys { paths[p]?.removeAll { $0 == k } }; return here } }.sheet(isPresented: $settings) { SettingsView(mac: mac) }
            .sheet(isPresented: $talking, onDismiss: { if setup { setup = false; settings = true } }) { TalkSheet(mac: mac, go: show) }
            .sheet(isPresented: $writing) { Compose(mac: mac, goal: page == .goals) { k in if let k { page = .goals; paths[.goals] = [k] } } }
            .sensoryFeedback(.success, trigger: mac.finished).sensoryFeedback(.impact(weight: .heavy), trigger: mac.given).sensoryFeedback(.selection, trigger: page)
            .onChange(of: mac.opened, initial: true) { _, k in guard let k else { return }; mac.opened = nil; settings = false; writing = false; talking = false; page = .today; paths[.today] = k == "day:close" ? [] : [k] }
            .task(id: phase) { guard phase == .active else { return }; while !Task.isCancelled { await mac.look(); try? await Task.sleep(for: .seconds(mac.trouble == nil ? 4 : 8)) } }
    }
    /// Where the conversation takes you: a page, or one thing on the list.
    private func show(_ k: String) {
        if k == "settings" { setup = true; return }
        if let t = Spot(k) { only = t.only; paths[t.page] = []; page = t.page; if let f = t.filter { Task { jump = f } } } else if k.hasPrefix("goal:") { page = .goals; paths[.goals] = [k] } else { paths[page] = [k] }
    }
    private func open(_ k: String) { paths[page, default: []].append(k) }
    private func move(_ p: Page) { side = Bottom.order(p) < Bottom.order(page) ? -1 : 1; paths[p] = []; page = p }
    private func stack(_ p: Page, @ViewBuilder _ v: () -> some View) -> some View {
        NavigationStack(path: Binding { paths[p] ?? [] } set: { paths[p] = $0 }) {
            Group { if mac.state != nil { v() } else { waiting } }.environment(\.toTop, tops[p] ?? 0).modifier(Glide(on: page == p, from: side)).background { Air() }.toolbarVisibility(.hidden, for: .tabBar)
                .toolbar { ToolbarItem(placement: .topBarLeading) { filter }; ToolbarItem(placement: .topBarTrailing) { Button("Settings", icon: "set") { settings = true } } }.toolbarTitleDisplayMode(.inline)
                .navigationDestination(for: String.self) { k in Group { if k == "day:plan" { DayPage(mac: mac, open: open) } else if k.hasPrefix("goal:") { GoalPage(mac: mac, key: k, open: open).glides(p == .goals ? k : nil, space) } else { ItemView(mac: mac, key: k, open: open) } }.background { Air() }.toolbarVisibility(.hidden, for: .tabBar) }
        }
    }
    private var filter: some View {
        Menu {
            Picker("Show", selection: $only) {
                Label("Everything", image: "i.all").tag(String?.none)
                Section("Areas") { ForEach(mac.state?.areas ?? [], id: \.self) { Label($0, image: "i." + $0.areaIcon).tag(String?.some($0)) } }
                Section("Projects") { ForEach((mac.state?.projects ?? []).filter { p in mac.state!.items.contains { $0.project == p.name } }, id: \.name) { Text($0.name).tag(String?.some("#" + $0.name)) } }
            }.pickerStyle(.inline)
        } label: { if let only { Label(only.trimmingCharacters(in: ["#"]), image: "i." + (only.hasPrefix("#") ? "folder" : only.areaIcon)).labelStyle(.titleAndIcon) } else { Label("Show one area", image: "i.filter") } }
    }
    @ViewBuilder private var waiting: some View { if let t = mac.trouble { ContentUnavailableView { Text("Can't see your Mac") } description: { Text(t) } actions: { Button("Try again") { Task { await mac.look() } }.buttonStyle(.glassProminent) } } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) } }
    @ViewBuilder private var toast: some View { if let t = mac.toast { HStack(spacing: 14) { Text(t).foregroundStyle(Color.ink); if mac.lastDone != nil || mac.lastGone != nil || mac.lastPart != nil { Button("Undo") { Task { await mac.undo() } }.foregroundStyle(Color.blue).fontWeight(.medium) } }.font(.callout).padding(.horizontal, 18).padding(.vertical, 13).glass(22).padding(.horizontal, 20).padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity)) } }
}

/// A place the conversation can name: a page, maybe with a filter on, or one area or project.
struct Spot: Equatable {
    var page: Page; var filter: String?; var only: String?
    init?(_ k: String) {
        let a = k.split(separator: ":", maxSplits: 1).map(String.init), f = a.count > 1 ? a[1] : nil
        switch a.first { case "now": page = .today; filter = f; case "agents": page = .today; filter = "claude"; case "soon": page = .soon; filter = f; case "goals": page = .goals; case "done": page = .done; case "area": page = .today; only = f; case "project": page = .today; only = f.map { "#" + $0 }; default: return nil }
    }
}
/// One page of rows, with its headline.
struct Rows<Head: View, Content: View>: View {
    @Environment(\.toTop) private var toTop; @Bindable var mac: Mac; @ViewBuilder var head: Head; @ViewBuilder var content: Content
    var body: some View {
        ScrollViewReader { to in List {
            VStack(alignment: .leading, spacing: 14) { if mac.trouble != nil { Label(mac.waiting > 0 ? "Away from your Mac. \(Words.count(mac.waiting, "change")) to send." : "Away from your Mac. Reminders still work.", systemImage: "wifi.slash").font(.footnote.weight(.medium)).foregroundStyle(Color.mute) }; head }.id("top").listRowInsets(.init(top: 0, leading: 20, bottom: 4, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear)
            content
        }.listStyle(.plain).scrollContentBackground(.hidden).contentMargins(.bottom, 64, for: .scrollContent).environment(\.defaultMinListRowHeight, 10).refreshable { await mac.look() }.animation(.spring(duration: 0.45, bounce: 0.2), value: (mac.state?.items.map { $0.key + $0.group } ?? []) + (mac.state?.loop.map { l in l.picks.map { $0.key + $0.state } + ["\(l.open) \(l.closed) \(l.number != nil)"] } ?? [])).onChange(of: toTop) { withAnimation(.snappy) { to.scrollTo("top", anchor: .top) } } }
    }
}
struct Hero: View { var title: String; var sub: String; var body: some View { VStack(alignment: .leading, spacing: 3) { Text(title).font(.title2.weight(.medium)).tracking(-0.4).foregroundStyle(Color.ink).contentTransition(.numericText()).accessibilityAddTraits(.isHeader); if !sub.isEmpty { Text(sub).font(.footnote).foregroundStyle(Color.mute) } } } }
struct Head: View { var name: String; var n = 0; var body: some View { HStack(spacing: 6) { Text(name).fontWeight(.medium).foregroundStyle(Color.mute); if n > 0 { Text("\(n)").foregroundStyle(Color.faint) } }.font(.footnote).listRowInsets(.init(top: 14, leading: 20, bottom: 5, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear).accessibilityAddTraits(.isHeader) } }
struct Quiet: View { var text: String; var body: some View { Text(text).font(.subheadline).foregroundStyle(Color.faint).listRowInsets(.init(top: 8, leading: 20, bottom: 8, trailing: 20)).listRowSeparator(.hidden).listRowBackground(Color.clear) } }
extension ListState {
    func shown(_ g: String, _ only: String?) -> [Item] { group(g).filter { $0.key != "day:close" }.filter { only == nil || (only!.hasPrefix("#") ? $0.project == only!.dropFirst() : $0.area == only) } }
    func goals(_ only: String?) -> [Goal] { (goals ?? []).filter { only == nil || $0.area == only } }
}
/// Today, or one area, in four places: what needs you, what's yours to do, what Claude has, and what's done. A chip shows one of them on its own. The card stays put when something new arrives, until you act on it or skip it.
struct TodayPage: View {
    @Bindable var mac: Mac; var only: String?; @Binding var jump: String?; var open: (String) -> Void; var write: (Bool) -> Void; @State private var top = ""; @State private var skipped: Set<String> = []; @State private var full: Set<String> = []; @State private var one = ""
    var body: some View {
        if let s = mac.state {
            let line = only == nil && s.loop?.picks.isEmpty == false ? s.loop : nil, find = { (p: Loop.Pick) in s.items.first { $0.key == p.key } }, wrap = line.map { Thread3.wraps($0, find) } ?? false
            let o = Places(s, only, order: line?.picks.map(\.key) ?? []), some = line?.picks.filter { $0.state == "some" } ?? [], moved = line?.picks.filter { $0.state == "moved" } ?? []
            let first = line != nil || only != nil ? nil : o.todo.first { $0.key == top } ?? o.todo.first { !skipped.contains($0.key) } ?? o.todo.first, card = line.flatMap { Thread3.now($0, find)?.key } ?? first?.key, todo = o.todo.filter { $0.key != card }
            let counts = ["ask": o.ask.count, "todo": o.todo.count, "claude": o.claude.count, "done": o.done.count + some.count], pick = (counts[one] ?? 0) > 0 ? one : "", see = { (k: String) in pick.isEmpty || pick == k }, spare = only == nil ? offers(s, card).filter { i in !(line?.picks.contains { $0.key == i.key } ?? false) } : []
            let later = o.later + (only != nil || pick == "todo" ? o.dated : []), hidden = [later.isEmpty ? "" : Words.count(later.count, "thing") + (only == nil && pick.isEmpty ? " with no day yet" : ""), o.chats.isEmpty ? "" : Words.count(o.chats.count, "Claude chat")].filter { !$0.isEmpty }.joined(separator: ", ")
            Rows(mac: mac) { Hero(title: only.map { $0.trimmingCharacters(in: ["#"]) } ?? line.map(Thread3.title) ?? "Today", sub: Words.start(.now).formatted(.dateTime.weekday(.wide).month(.wide).day())); PlaceChips(counts: counts, one: Binding { pick } set: { one = $0 }) } content: {
                if let line, wrap, pick.isEmpty { Thread3(mac: mac, loop: line, open: open) }
                if see("ask"), !o.ask.isEmpty {
                    Place(name: "Needs you", n: o.ask.count)
                    if s.ahead?.held == true, only == nil, o.ask.contains(where: { $0.job != nil }) { Text("Claude has paused. Keep or drop one of these and it carries on.").font(.footnote).foregroundStyle(Color.mute).quietRow(top: 0, bottom: 4) }
                    rows(o.ask, "ask", 3, pick)
                }
                if see("todo"), !o.todo.isEmpty || (!wrap && line != nil) {
                    Place(name: "To do", n: o.todo.count)
                    if let line, !wrap { Thread3(mac: mac, loop: line, open: open) }
                    if let first { Focus(mac: mac, item: first, open: open, skip: todo.isEmpty ? nil : { withAnimation(.spring(duration: 0.4, bounce: 0.15)) { skipped.insert(first.key); if o.todo.allSatisfy({ skipped.contains($0.key) }) { skipped = [] }; top = o.todo.first { !skipped.contains($0.key) && $0.key != first.key }?.key ?? "" } }).id("card " + first.key).transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity)).quietRow(top: 6, bottom: 8) }
                    let eve = !wrap && (line?.at ?? 0) > 0
                    rows(todo, "todo", 4, pick, after: !moved.isEmpty || eve)
                    if let line { ForEach(moved, id: \.slot) { Settled(mac: mac, pick: $0, item: find($0), open: open).seat(todo.isEmpty && $0.slot == moved.first?.slot, !eve && $0.slot == moved.last?.slot) }; if eve { Still(mark: "eve", title: line.open ? "Then, what today did" : "Tonight at \(Words.clock(line.at))", note: line.open ? "Your real numbers, and what comes tomorrow" : "One minute: say how it went, and see what moved").seat(todo.isEmpty && moved.isEmpty) } }
                }
                if see("claude"), !o.claude.isEmpty || !spare.isEmpty { Place(name: "Claude", n: o.claude.count); AtWork(mac: mac, items: o.claude, open: open); Offers(mac: mac, items: spare) }
                if fresh(s) {
                    Head(name: "Good places to start")
                    Starter(icon: "goals", tint: .g2, title: "Reach a goal", note: "Say what you want. Claude writes the steps and takes the ones it can.") { write(true) }
                    Starter(icon: "soon", tint: .blue, title: "Remember something", note: "Type it with a time, and it comes back until it's done.") { write(false) }
                    Starter(icon: "agents", tint: .blue, title: "Hand something to an agent", note: "It works on its own, and you check what it made.") { write(false) }
                }
                if only == nil, pick.isEmpty, let d = s.day { DayStrip(mac: mac, day: d, open: open) }
                if !hidden.isEmpty, see("todo") {
                    let on = full.contains("rest") || only != nil
                    Button { flip("rest") } label: { HStack(alignment: .firstTextBaseline, spacing: 7) { Text("Later").font(.headline).foregroundStyle(Color.ink); Text(hidden).font(.footnote).foregroundStyle(Color.mute); Spacer(); if only == nil { Turn(on: on) } }.frame(minHeight: 40).contentShape(.rect) }.buttonStyle(.plain).disabled(only != nil).accessibilityValue(on ? "Open" : "Closed").quietRow(top: 14, bottom: 0)
                    if on { rows(later, "later", 6, ""); if !o.chats.isEmpty { Head(name: "Claude chats", n: o.chats.count); rows(o.chats, "chats", 4, "") } }
                }
                if see("done"), counts["done"]! > 0 { Place(name: "Done", n: counts["done"]!); ForEach(some, id: \.slot) { Settled(mac: mac, pick: $0, item: find($0), open: open).seat($0.slot == some.first?.slot, o.done.isEmpty && $0.slot == some.last?.slot) }; rows(o.done, "done", 3, pick, before: !some.isEmpty) }
                if counts.values.allSatisfy({ $0 == 0 }), hidden.isEmpty, line == nil, !fresh(s) { Quiet(text: "Add something below, like “call the bank tomorrow 9am”.") }
            }.onChange(of: first?.key, initial: true) { top = first?.key ?? "" }.onChange(of: only) { one = "" }.onChange(of: jump, initial: true) { _, j in guard let j, Places.names.contains(where: { $0.0 == j }) else { return }; one = j; jump = nil }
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
    @ViewBuilder private func rows(_ a: [Item], _ k: String, _ cap: Int, _ pick: String, before: Bool = false, after: Bool = false) -> some View {
        let more = a.count > cap + 1 && pick != k, all = full.contains(k) || !more
        let some = all ? a : Array(a.prefix(cap))
        ForEach(some) { Line(mac: mac, item: $0, open: open, how: k, first: !before && $0.key == some.first?.key, last: !more && !after && $0.key == some.last?.key) }
        if more { Button(all ? "Show less" : "Show \(a.count - cap) more") { flip(k) }.buttonStyle(.plain).font(.footnote.weight(.medium)).foregroundStyle(Color.mute).frame(minHeight: 32).padding(.leading, 29).contentShape(.rect).seat(false, !after) }
    }
}
struct Starter: View { var icon: String; var tint: Color; var title: String; var note: String; var go: () -> Void; var body: some View { Button(action: go) { HStack(spacing: 12) { Glyph(icon, 20).foregroundStyle(tint).frame(width: 22); VStack(alignment: .leading, spacing: 2) { Text(title).font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text(note).font(.footnote).foregroundStyle(Color.mute) }.multilineTextAlignment(.leading); Spacer(minLength: 0); Turn(on: false) }.frame(minHeight: 48).contentShape(.rect) }.buttonStyle(.plain).quietRow(top: 2, bottom: 2) } }
struct Turn: View { var on: Bool; var body: some View { Image(systemName: "chevron.right").font(.footnote.weight(.medium)).foregroundStyle(Color.faint).rotationEffect(.degrees(on ? 90 : 0)).accessibilityHidden(true) } }
/// What Claude can take off the list, one tap away.
struct Offers: View {
    @Bindable var mac: Mac; var items: [Item]; @State private var on = false; @State private var out: Set<String> = []; @State private var busy = false
    var body: some View {
        if !items.isEmpty {
            let kept = items.filter { !out.contains($0.key) }
            VStack(alignment: .leading, spacing: 0) {
                Button { withAnimation(.snappy) { on.toggle() } } label: { HStack(spacing: 12) { Glyph("agents", 18); Text("Claude can take \(items.count > 1 ? "\(items.count) things" : "one thing") off your list").font(.callout.weight(.medium)).multilineTextAlignment(.leading); Spacer(minLength: 0); Turn(on: on) }.foregroundStyle(Color.blue).frame(minHeight: 43).contentShape(.rect) }.buttonStyle(.plain).accessibilityValue(on ? "Open" : "Closed")
                if on {
                    ForEach(items) { i in Button { withAnimation(.snappy) { if out.remove(i.key) == nil { out.insert(i.key) } } } label: { HStack(spacing: 12) { Ring(group: out.contains(i.key) ? "unpick" : "pick"); VStack(alignment: .leading, spacing: 2) { Text(i.title.components(separatedBy: "\n")[0]).font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text(i.goal.map { "For \($0.title)" } ?? (i.project.isEmpty ? i.area ?? "" : i.project)).font(.footnote).foregroundStyle(Color.mute) }.lineLimit(1); Spacer(minLength: 0) }.frame(minHeight: 42).contentShape(.rect) }.buttonStyle(.plain).accessibilityAddTraits(out.contains(i.key) ? [] : .isSelected) }
                    Button { busy = true; Task { if await mac.hand(kept) { withAnimation(.snappy) { on = false } }; busy = false } } label: { if busy { ProgressView().tint(.white) } else { Text(kept.count > 1 ? "Start \(kept.count) agents" : "Start an agent") } }.buttonStyle(Main()).disabled(kept.isEmpty || busy).padding(.top, 10)
                    Text("You check the work before it counts.").font(.footnote).foregroundStyle(Color.mute).frame(maxWidth: .infinity).padding(.vertical, 10)
                }
            }.seat()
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
        else { VStack(spacing: 8) { HStack(spacing: 8) { Button("I did it", action: yes).buttonStyle(OnCard()); Button("Tomorrow", action: later).buttonStyle(OnCard(strong: false)) }; if r?.state != "thinking", r?.state != "none" { Button { press { await mac.loop("prep", i.key) } } label: { Text("Make it easy to start") }.buttonStyle(OnCard(strong: false)) } } }
    }
    var body: some View {
        let i = item, j = i.job, asks = j?.state == "question", claude = i.who == "claude" && i.canGive, from = !i.project.isEmpty ? i.project : i.area.flatMap { $0.isEmpty ? nil : $0 } ?? (i.kind == "session" ? "Claude chat" : "Now")
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) { if i.project.isEmpty, let a = i.area, !a.isEmpty { Glyph(a.areaIcon, 16) }; Text(from); Spacer(); if let skip { Button(pick == nil ? "Skip" : "Swap") { if !moved { skip() } }.buttonStyle(.plain).frame(minWidth: 44, minHeight: 32, alignment: .trailing).contentShape(.rect) } }.frame(minHeight: 32).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
            Button { tap(i.key) } label: { VStack(alignment: .leading, spacing: 6) { Text(name).font(.title3.weight(.medium)).tracking(-0.3).foregroundStyle(.white).lineLimit(3); if !about.isEmpty { Text(about).font(.subheadline).foregroundStyle(.white.opacity(0.86)).lineLimit(asks || yours ? 4 : 2) }; if let v = j?.verdict { Label(v.text, systemImage: v.tone == "good" ? "checkmark.seal.fill" : "exclamationmark.circle.fill").labelStyle(Tight()).font(.subheadline.weight(.medium)).foregroundStyle(.white).padding(.top, 4) } }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain)
            if yours { answers.disabled(busy).padding(.top, 11) } else { HStack(spacing: 8) {
                if mine {
                    if i.mail != nil, i.prep?.ready == true { Button("Read the reply") { tap(i.key) }.buttonStyle(OnCard()) } else if let m = i.mail, let u = URL(string: m.url) { Button("Reply") { if !moved { visit(u) } }.buttonStyle(OnCard()) } else if claude { Button { press { _ = await mac.hand(i) } } label: { Label("Start with an agent", glyph: "agents", 17) }.buttonStyle(OnCard()) } else { Button("I did it") { press { await mac.done(i) } }.buttonStyle(OnCard()) }
                    Button("Tomorrow") { press { await mac.remind(i.key, at: Soon.tomorrow.date()) } }.buttonStyle(OnCard(strong: false)).frame(maxWidth: 124)
                } else if asks, let o = j?.options, (1...2).contains(o.count), o.allSatisfy({ $0.count < 22 }) {
                    ForEach(Array(o.enumerated()), id: \.offset) { n, w in Button(w) { press { if await mac.act(i.key, "tell", w) { mac.say("Sent. The same agent is picking it up.") } } }.buttonStyle(OnCard(strong: n == 0)) }
                } else { Button(i.number != nil ? "Update the number" : i.kind == "goal" ? i.why.contains("ready") ? "See the plan" : "Open the goal" : i.kind == "day" ? "See the plan" : j?.state == "question" || i.ask?.isEmpty == false ? "Answer" : j?.state == "review" ? j?.desk == true ? "Read it" : "Review" : "Open") { tap(i.key) }.buttonStyle(OnCard()); if i.kind == "session" { Button("Done") { press { await mac.done(i) } }.buttonStyle(OnCard(strong: false)).frame(maxWidth: 124) } }
            }.disabled(busy).padding(.top, 11) }
            if yours, leads, let g = i.goal, let m = mac.state?.result(g.id) { Toward(result: m, quiet: true) { tap("goal:" + g.id) }.padding(.top, 14) }
        }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 16)
            .background { Indigo() }
            .offset(x: x).rotationEffect(.degrees(still ? 0 : x / 45), anchor: .bottom)
            .background { HStack { if mine { Label("Done", glyph: "check", 18).foregroundStyle(Color.good).opacity(x > 24 ? min(1, x / 90) : 0) }; Spacer(); if skip != nil { Label(pick == nil ? "Next" : "Swap", glyph: "next", 18).foregroundStyle(Color.mute).opacity(x < -24 ? min(1, -x / 90) : 0) } }.font(.subheadline.weight(.medium)).padding(.horizontal, 6).accessibilityHidden(true) }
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
/// A row, with what you can do by swiping it.
struct Line: View {
    @Bindable var mac: Mac; var item: Item; var open: (String) -> Void; var up: Bool?; var down: Bool?; /** Under a heading that already says the day. */ var clock = false; /** Which place it stands in on Today. */ var how = ""; /** Where it stands on its card. */ var first = true; var last = true
    var body: some View {
        let i = item
        Button { open(i.key) } label: { Row(item: i, how: how, clock: clock, color: mac.state?.projects.first { $0.name == i.project }?.color, finish: i.canFinish ? { Task { await mac.done(i) } } : nil) }.buttonStyle(.plain).strand(up, down)
            .seat(first, last)
            .accessibilityActions { if i.canFinish { Button("Mark done") { Task { await mac.done(i) } } }; if mac.canHand(i) { Button("Give to an agent") { give() } }; if i.isOpen { Button("Tomorrow") { tomorrow() } }; if i.canBin { Button("Delete") { mac.bin(i) } } }
            .modifier(Acts(mac: mac, item: i))
    }
    private func tomorrow() { Task { await mac.remind(item.key, at: Soon.tomorrow.date()) } }
    private func give() { Task { _ = await mac.hand(item) } }
}
struct Row: View {
    var item: Item; var how = ""; var clock = false; var color: String?; var finish: (() -> Void)?; @State private var hit = false
    private var mark: String { item.group == "done" ? "done" : how == "ask" ? asks : item.mail != nil ? "mail" : item.isOpen && item.who == "claude" && item.canGive ? "claude" : item.dueNow ? "due" : item.group }
    var body: some View {
        HStack(spacing: 12) {
            if let finish { Button { hit = true; finish() } label: { Ring(group: hit ? "done" : mark).scaleEffect(hit ? 1.25 : 1).animation(.spring(duration: 0.35, bounce: 0.6), value: hit).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).padding(.horizontal, -13.5).padding(.vertical, -9).accessibilityLabel("Mark done").onChange(of: item.due) { hit = false }.onChange(of: item.group) { hit = false } } else { Ring(group: mark) }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title.components(separatedBy: "\n")[0]).font(.callout.weight(.medium)).strikethrough(how == "done", color: .faint).foregroundStyle(item.group == "done" ? Color.mute : .ink).lineLimit(1)
                if !(sub + warm + item.project + (item.area ?? "")).isEmpty { HStack(spacing: 8) { place; if !warm.isEmpty { Text(warm).foregroundStyle(Color.mute).layoutPriority(1) }; if !sub.isEmpty { Text(sub).foregroundStyle(Color.faint) } }.font(.caption).lineLimit(1) }
            }; Spacer(minLength: 0)
            if !time.isEmpty { Text(time).font(.caption).monospacedDigit().foregroundStyle(Color.faint) }
        }.padding(.vertical, 3).frame(minHeight: 42).contentShape(.rect).accessibilityElement(children: finish == nil ? .combine : .contain)
    }
    /// What it needs from you: the shape says what, the colour says it's your turn.
    private var asks: String { item.mail != nil ? "ask.mail" : item.kind == "goal" ? "ask.goals" : item.kind == "day" ? "ask.soon" : item.job?.state == "question" || item.kind == "session" ? "ask.need" : item.job?.state == "review" || item.number != nil ? "ask.review" : "need" }
    /// Where it belongs, by name: the project or the part of your life.
    @ViewBuilder private var place: some View {
        if !item.project.isEmpty { HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(color.map(Color.init(hex:)) ?? .faint).frame(width: 7, height: 7); Text(item.project).foregroundStyle(Color.mute) }.layoutPriority(2) }
        else if let a = item.area, !a.isEmpty { HStack(spacing: 5) { Glyph(a.areaIcon, 12).foregroundStyle(Color.area(a)); Text(a).foregroundStyle(Color.mute) }.layoutPriority(2) }
    }
    private var warm: String { item.group == "need" || item.kind == "backup" ? item.why : "" }
    private var sub: String { if item.group == "done", let p = item.proof, !p.isEmpty { return p }; if warm.isEmpty, !item.why.isEmpty { return item.why }; if let g = item.goal, item.job == nil { return "For \(g.title)" }; return "" }
    private var time: String { if item.isOpen, let d = item.due { return item.group == "need" ? "" : !clock && Words.day(d) != "Today" ? Words.day(d) : Words.clock(d) }; return item.group == "done" || item.job != nil || item.kind == "session" ? Words.ago(item.at) : "" }
}
