import SwiftUI

/// Docket's own icons, the same drawings the Mac uses. `node ios/icons.mjs` copies them over. They grow with the text.
struct Glyph: View {
    private var name: String, size: Double; @ScaledMetric(relativeTo: .callout) private var k = 1.0
    init(_ name: String, _ size: Double = 18, on: Bool = false) { self.name = "i." + name + (on ? ".on" : ""); self.size = size }
    var body: some View { Image(name).resizable().frame(width: size * k, height: size * k).accessibilityHidden(true) }
}
extension Label where Title == Text, Icon == Glyph { init(_ t: String, glyph: String, _ size: Double = 16) { self.init { Text(t) } icon: { Glyph(glyph, size) } } }
extension Button where Label == SwiftUI.Label<Text, Image> { init(_ t: String, icon: String, role: ButtonRole? = nil, act: @escaping @MainActor () -> Void) { self.init(role: role, action: act) { SwiftUI.Label(t, image: "i." + icon) } } }
/// An agent at work: a ring that turns.
struct Spin: View {
    var size: Double; var tint: Color; @State private var on = false; @Environment(\.accessibilityReduceMotion) private var still
    var body: some View { ZStack { Circle().stroke(Color.track, lineWidth: 2); Circle().trim(from: 0, to: 0.27).stroke(tint, style: .init(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(on ? 360 : 0)).animation(still ? nil : .linear(duration: 1.1).repeatForever(autoreverses: false), value: on) }.padding(1).frame(width: size, height: size).onAppear { on = true } }
}
/// What you can do to one thing, however you reach for it: swipe right to finish it, swipe left to put it off or delete it, or press and hold for all of it.
struct Acts: ViewModifier {
    @Bindable var mac: Mac; var item: Item?
    func body(content: Content) -> some View {
        if let i = item {
            content
                .swipeActions(edge: .leading) {
                    if i.group == "done" { Button("Bring back", icon: "undo") { Task { await mac.act(i.key, "undo") } }.tint(Color.action) } else if mac.canTick(i) { Button(mac.tickName(i), icon: "check") { Task { await mac.done(i) } }.tint(Color.good) }
                    if mac.canHand(i) { Button("Give to an agent", icon: "agents") { give(i) }.tint(Color.action) }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: i.kind == "task" && i.job == nil) {
                    if i.canBin { Button("Delete", icon: "trash") { mac.bin(i) }.tint(Color.bad) }
                    if i.isOpen { Button("Tomorrow", icon: "later") { later(i) }.tint(Color.dot) }
                }
                .contextMenu { Self.menu(mac, i) }
        } else { content }
    }
    @ViewBuilder static func menu(_ mac: Mac, _ i: Item) -> some View {
        if i.group == "done" { Button("Bring back", icon: "undo") { Task { await mac.act(i.key, "undo") } } } else if mac.canTick(i) { Button(mac.tickName(i), icon: "check") { Task { await mac.done(i) } } }
        if i.isOpen { Button("Tomorrow", icon: "later") { Task { await mac.remind(i.key, at: Soon.tomorrow.date()) } } }
        if mac.canHand(i) { Button("Give to an agent", icon: "agents") { Task { _ = await mac.hand(i) } } }
        if i.canBin { Button("Delete", icon: "trash", role: .destructive) { mac.bin(i) } }
    }
    private func give(_ i: Item) { Task { _ = await mac.hand(i) } }
    private func later(_ i: Item) { Task { await mac.remind(i.key, at: Soon.tomorrow.date()) } }
}
private let goalAsks = "Its open steps go too. You can put them back for 30 days."
extension Item {
    /// Your own things can go, unless an agent is on them right now.
    var canBin: Bool { kind == "goal" || (kind == "task" && !["working", "waiting"].contains(job?.state ?? "")) }
    /// What an agent made and you haven't kept is lost for good when its task goes.
    var binAsks: String? { kind == "goal" ? goalAsks : job != nil && job?.state != "kept" ? "An agent made something here, and that can't come back." : nil }
}
extension Mac {
    struct Sure: Equatable { var key: String, title: String, ask: String }
    func bin(_ i: Item) { if let q = i.binAsks { sure = .init(key: i.key, title: i.title, ask: q) } else { Task { _ = await delete(i.key, i.title) } } }
    func bin(_ g: Goal) { sure = .init(key: g.key, title: g.title, ask: goalAsks) }
    func canTick(_ i: Item) -> Bool { !["work", "done"].contains(i.group) && !["goal", "day"].contains(i.kind) && i.number == nil }
    func tickName(_ i: Item) -> String { i.kind == "issue" ? "Hide" : (i.job?.files.isEmpty ?? true) ? "Done" : "Drop" }
    func canHand(_ i: Item) -> Bool { i.canGive && (i.isDesk || state?.projects.first { $0.name == i.project }?.give != nil) }
}
extension ListState {
    /// The step of a goal that's yours to do now.
    func step(_ g: Goal) -> Item? {
        guard g.state == "on" else { return nil }; let set = Set((loop?.picks ?? []).filter { $0.state != "open" }.map(\.key)), night = (Words.start(.now).timeIntervalSince1970 + 86400) * 1000
        return g.keys.lazy.compactMap { k in self.items.first { $0.key == k } }.first { $0.number == nil && $0.isOpen && !set.contains($0.key) && $0.who != "claude" && !($0.every != nil && ($0.due ?? 0) >= night) }
    }
}
extension EnvironmentValues { /** Goes up by one each time you tap the page you're already on, and the page goes back to its top. */ @Entry var toTop = 0 }
/// Pages come in from the side they're on in the bar.
struct Glide: ViewModifier {
    var on: Bool; var from: Double; @State private var x = 0.0; @State private var a = 1.0; @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View { content.offset(x: x).opacity(a).onChange(of: on) { _, now in guard now else { return }; var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { x = still ? 0 : from * 34; a = 0 }; withAnimation(.spring(duration: 0.36, bounce: 0.08)) { x = 0; a = 1 } } }
}
