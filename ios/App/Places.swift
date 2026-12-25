import SwiftUI

/// Everything in one of four places, so you always know what you're looking at: it needs you, it's yours to do, Claude has it, or it's done. The rest is for later. The Mac sorts the same way.
struct Places: Equatable {
    var ask: [Item] = [], todo: [Item] = [], claude: [Item] = [], done: [Item] = [], chats: [Item] = [], later: [Item] = [], dated: [Item] = []
    static let names: [(String, String, String)] = [("ask", "Needs you", "need"), ("todo", "To do", "next"), ("claude", "Claude", "work"), ("done", "Done", "done")]
    init(_ s: ListState, _ only: String? = nil, order: [String] = [], now: Date = .now) {
        let dawn = Words.start(now).timeIntervalSince1970 * 1000, night = dawn + 86_400_000, owed = Set((s.ahead?.owed ?? []).map(\.key))
        for g in ["need", "work", "next", "done"] { for i in s.shown(g, only) {
            if g == "done" { if i.at >= dawn { done.append(i) } }
            else if g == "work" || ["working", "waiting"].contains(i.job?.state ?? "") { claude.append(i) }
            else if i.kind == "session" { if ["Waiting for your OK", "Has a question"].contains(i.why) { ask.append(i) } else { chats.append(i) } }
            else if owed.contains(i.key) || (g == "need" && (!i.isOpen || i.number != nil || i.mail != nil)) { ask.append(i) }
            else if g == "need" || (i.due ?? .infinity) < night { todo.append(i) }
            else if i.due != nil { dated.append(i) } else { later.append(i) }
        } }
        func rank(_ i: Item) -> Int { i.job?.state == "question" ? 0 : i.kind == "day" ? 1 : i.mail != nil ? 2 : i.job != nil ? 3 : i.kind == "goal" ? 4 : i.kind == "session" ? 6 : 5 }
        func at(_ i: Item) -> Int { order.firstIndex(of: i.key) ?? 99 }
        ask.sort { rank($0) != rank($1) ? rank($0) < rank($1) : $0.at > $1.at }
        todo.sort { at($0) != at($1) ? at($0) < at($1) : $0.group != $1.group ? $0.group == "need" : ($0.due ?? 0) < ($1.due ?? 0) }
        claude.sort { let a = $0.job?.state == "waiting", b = $1.job?.state == "waiting"; return a != b ? b : ($0.job?.place ?? 0) < ($1.job?.place ?? 0) }
        done.sort { $0.at > $1.at }; dated.sort { ($0.due ?? 0) < ($1.due ?? 0) }
    }
}
/// A filter: a mark and how many, with its name below. A row of these shares the width, so it always fits.
struct Tile<Mark: View>: View {
    var name: String; var n: Int; var on: Bool; var off = false; @ViewBuilder var mark: Mark; var act: () -> Void
    var body: some View {
        Button { withAnimation(.spring(duration: 0.45, bounce: 0.2), act) } label: {
            VStack(spacing: 4) {
                HStack(spacing: 6) { mark; Text("\(n)").font(.callout.weight(.semibold)).monospacedDigit().contentTransition(.numericText()) }
                Text(name).font(.caption).foregroundStyle(on ? .white.opacity(0.9) : Color.mute).minimumScaleFactor(0.75)
            }.lineLimit(1).foregroundStyle(on ? .white : Color.ink).padding(.horizontal, 4).padding(.vertical, 5).frame(maxWidth: .infinity, minHeight: 54).background(on ? Color.action : .up, in: .rect(cornerRadius: 16)).contentShape(.rect)
        }.buttonStyle(Press()).disabled(off).opacity(off ? 0.5 : 1).accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(n)").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
/// The four places side by side. Tap one to see only that.
struct PlaceChips: View {
    var counts: [String: Int]; @Binding var one: String
    var body: some View {
        HStack(spacing: 7) { ForEach(Places.names, id: \.0) { k, name, mark in let n = counts[k] ?? 0; Tile(name: name, n: n, on: one == k, off: n == 0) { Ring(group: mark, size: 15, on: one == k) } act: { one = one == k ? "" : k } } }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
/// The name of a place, big enough to find with your thumb moving.
struct Place: View {
    var name: String; var n = 0; var link = ""; var go: () -> Void = { }
    var body: some View { HStack(alignment: .firstTextBaseline, spacing: 7) { Text(name).font(.headline).foregroundStyle(Color.ink); if n > 0 { Text("\(n)").font(.subheadline).monospacedDigit().foregroundStyle(Color.faint) }; Spacer(minLength: 0); if !link.isEmpty { Button(link, action: go).buttonStyle(.plain).font(.footnote.weight(.medium)).foregroundStyle(Color.blue).frame(minHeight: 32) } }.frame(minHeight: 32).quietRow(top: 20, bottom: 0).accessibilityElement(children: .contain).accessibilityAddTraits(.isHeader) }
}
