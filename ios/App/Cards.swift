import SwiftUI

/// One step of a plan, as a card you can start from.
struct Card: Identifiable {
    struct Do { var title: String; var busy = ""; var icon = ""; var strong = true; /** Whether it's settled once this is pressed, so the next card can come up. */ var moves = true; var run: () async -> Bool }
    var id: String; var title: String; var when = ""; var claude = false; var more = ""; var off = false; var item: Item?; var started = false; var act: Do?; var other: Do?
}
/// A plan you swipe through. Each card says what the step is and lets you start it on the spot.
struct Deck: View {
    var cards: [Card]; var open: (String) -> Void
    @State private var at: String?; @State private var busy: String?; @Environment(\.accessibilityReduceMotion) private var still
    private var here: Int { cards.firstIndex { $0.id == at } ?? 0 }
    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) { ForEach(Array(cards.enumerated()), id: \.element.id) { n, c in
                    face(c, n).containerRelativeFrame(.horizontal).scrollTransition(.interactive, axis: .horizontal) { [still] v, p in v.scaleEffect(still ? 1 : 1 - abs(p.value) * 0.04).rotationEffect(.degrees(still ? 0 : p.value * 2.5), anchor: .bottom).opacity(1 - abs(p.value) * 0.3) }
                } }.scrollTargetLayout()
            }.scrollTargetBehavior(.viewAligned).scrollPosition(id: $at).scrollIndicators(.hidden).scrollClipDisabled().contentMargins(.horizontal, 34, for: .scrollContent)
            HStack(spacing: 6) { ForEach(cards) { c in Capsule().fill(c.id == cards[here].id ? Color.action : c.started ? Color.good.opacity(0.7) : .track).frame(width: c.id == cards[here].id ? 20 : 7, height: 7) } }.animation(.snappy, value: here).accessibilityHidden(true)
        }.sensoryFeedback(.selection, trigger: at)
    }
    private func face(_ c: Card, _ n: Int) -> some View {
        let tint = Color.action
        return VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Step \(n + 1) of \(cards.count)"); Spacer(); Text(c.when) }.font(.footnote.weight(.medium)).foregroundStyle(Color.mute)
            Text(c.title).font(.title2.bold()).tracking(-0.4).foregroundStyle(c.off ? Color.mute : .ink).fixedSize(horizontal: false, vertical: true).padding(.top, 8).accessibilityAddTraits(.isHeader)
            if c.claude, !c.started { Label("Claude can do this", systemImage: "sparkles").labelStyle(Tight()).font(.subheadline.weight(.medium)).foregroundStyle(Color.blue) }
            if !c.more.isEmpty { Text(c.more).font(.subheadline).foregroundStyle(Color.mute).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 18)
            if c.started { status(c) } else {
                if let a = c.act, !c.off { Button { go(c, a) } label: { if busy == c.id { ProgressView().tint(a.strong ? .white : .ink) } else if a.icon.isEmpty { Text(a.title) } else { Label(a.title, systemImage: a.icon) } }.buttonStyle(Main(strong: a.strong)) }
                if let o = c.other { Button { go(c, o) } label: { Text(o.title).font(.subheadline.weight(.medium)).foregroundStyle(Color.mute).frame(maxWidth: .infinity, minHeight: 36).contentShape(.rect) }.buttonStyle(Press()) }
            }
        }.disabled(busy != nil).multilineTextAlignment(.leading).padding(22).frame(maxWidth: .infinity, minHeight: 290, maxHeight: .infinity, alignment: .topLeading)
            .background { RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color.duo(0x1c1c27, 0xffffff)).overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).fill(LinearGradient(colors: [tint.opacity(c.off ? 0.04 : 0.2), tint.opacity(0.02)], startPoint: .topLeading, endPoint: .center)) }.overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.line, lineWidth: 0.7) }.shadow(color: .black.opacity(0.13), radius: 18, y: 10) }
            .accessibilityElement(children: .contain)
    }
    /// What became of a step that's been started.
    @ViewBuilder private func status(_ c: Card) -> some View {
        let i = c.item, j = i?.job, on = j?.state == "working" || j?.state == "waiting"
        HStack(alignment: .top, spacing: 12) {
            Ring(group: on ? "work" : i?.group ?? "done").padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) { Text(on ? j?.state == "waiting" ? "Next in line for an agent" : "An agent is on it" : i == nil || i?.group == "done" ? "Done" : j != nil ? i!.why : "On your list").font(.callout.weight(.semibold)).foregroundStyle(Color.ink); if on, let s = j?.steps.last { Text(s).font(.footnote).foregroundStyle(Color.mute).lineLimit(2) } }
        }.padding(.bottom, 4)
        if let i { Button(j != nil && !on && i.group == "need" ? "See the work" : "Open") { open(i.key) }.buttonStyle(Main(strong: j != nil && !on && i.group == "need")) }
    }
    private func go(_ c: Card, _ a: Card.Do) {
        guard busy == nil else { return }; busy = c.id
        Task {
            let did = await a.run(); busy = nil; guard did, a.moves else { return }; try? await Task.sleep(for: .milliseconds(850)); guard at == c.id || at == nil, let n = cards.firstIndex(where: { $0.id == c.id }) else { return }
            if let next = cards[(n + 1)...].first(where: { !$0.started && !$0.off }) { withAnimation(.spring(duration: 0.55, bounce: 0.18)) { at = next.id } }
        }
    }
}
/// Cards or a list, whichever you used last.
struct Way: View {
    @AppStorage("plan") private var way = "cards"
    var body: some View { Picker("Show the plan as", selection: $way.animation(.snappy)) { Label("Cards", systemImage: "rectangle.stack").tag("cards"); Label("List", systemImage: "list.bullet").tag("list") }.pickerStyle(.segmented).labelsHidden().fixedSize() }
}
extension Mac {
    /// Start one step before the rest of the plan is approved. The words go along, so a plan that changed can't start the wrong one.
    func begin(_ key: String, _ n: Int, _ words: String, claude: Bool) async -> Bool { guard await act(key, "begin", "\(n) \(words)") else { return false }; if claude { given += 1; say("An agent has it.") } else { finished += 1; say("It's at the top of your list.") }; return true }
    func item(_ task: String?) -> Item? { task.flatMap { t in state?.items.first { $0.key == "task:" + t } } }
    /// Hand something already on the list to an agent.
    func hand(_ a: [Item]) async -> Bool { var n = 0; for i in a { if await act(i.key, "give", state?.projects.first { $0.name == i.project }?.give?.lands ?? "") { n += 1 } }; if n > 0 { given += 1; say(n > 1 ? "\(n) agents are on it." : "An agent is on it.") }; return n > 0 }
    func hand(_ i: Item) async -> Bool { guard await act(i.key, "give", state?.projects.first { $0.name == i.project }?.give?.lands ?? "") else { return false }; given += 1; say("An agent has it."); return true }
}
