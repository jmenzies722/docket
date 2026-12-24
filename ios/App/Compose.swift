import SwiftUI

/// The typing bar. It hears the time and the area as you type, the same way your Mac does.
struct Compose: View {
    @Bindable var mac: Mac; var goal: Bool; var made: (String?) -> Void
    @State private var tall: CGFloat = 190; @State private var draft = ""; @State private var pick: Date?; @State private var picking = false; @State private var busy = false; @FocusState private var typing: Bool; @Environment(\.dismiss) private var dismiss
    private var words: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        let h = goal || words.isEmpty ? nil : Reader.hear(words)
        VStack(alignment: .leading, spacing: 12) {
            TextField(goal ? "Get 10 paying customers by the end of March" : "Call the bank tomorrow 9am", text: $draft, axis: .vertical).lineLimit(1...5).font(.body).foregroundStyle(Color.ink).focused($typing).submitLabel(.done).onChange(of: draft) { _, v in if v.hasSuffix("\n") { draft = String(v.dropLast()); add() } }
            if goal { Text("Say it with a number and a date if you can. Claude breaks it into steps and you approve them.").font(.footnote).foregroundStyle(Color.mute) } else {
                HStack(spacing: 14) {
                    if let ms = pick.map({ $0.timeIntervalSince1970 * 1000 }) ?? h?.due { Label("\(Words.day(ms)) \(Words.clock(ms))" + (pick == nil ? h?.every.flatMap { Words.every[$0] }.map { ", " + $0 } ?? "" : ""), systemImage: "bell.fill").foregroundStyle(Color.blue) } else { Label("No reminder", systemImage: "bell").foregroundStyle(Color.faint) }
                    if let a = h?.area, !a.isEmpty { Label(a, systemImage: a.areaIcon).foregroundStyle(Color.area(a)) }
                }.font(.footnote.weight(.medium)).labelStyle(Tight()).contentTransition(.opacity).animation(.snappy, value: h).accessibilityElement(children: .combine)
                ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(Soon.allCases, id: \.self) { s in Button(s.rawValue) { pick = s.date(); picking = false }.buttonStyle(Chip()) }; Button("Pick a time", systemImage: "calendar") { picking = true; pick = pick ?? Soon.tomorrow.date() }.labelStyle(.iconOnly).buttonStyle(Chip()); if pick != nil { Button("Clear") { pick = nil; picking = false }.buttonStyle(Chip()) } } }.scrollIndicators(.hidden).scrollClipDisabled()
                if picking { DatePicker("Remind me", selection: Binding { pick ?? .now } set: { pick = $0 }, in: Date.now...).font(.subheadline) }
            }
            HStack(spacing: 10) {
                if goal { Button(busy ? "Starting…" : "Plan it") { add() }.buttonStyle(Main()) } else { Button("Give to an agent") { add(true) }.buttonStyle(Main(strong: false)); Button("Add") { add() }.buttonStyle(Main()) }
            }.disabled(busy || words.isEmpty)
        }.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 10).fixedSize(horizontal: false, vertical: true).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }.frame(maxHeight: .infinity, alignment: .top).presentationDetents([.height(tall)]).presentationDragIndicator(.visible).onAppear { typing = true }
    }
    private func add(_ give: Bool = false) {
        let t = words; guard !t.isEmpty, !busy else { return }; busy = true
        Task { if goal { if let k = await mac.goal(t) { dismiss(); made(k) } else { dismiss() } } else if await mac.add(t, give: give, at: pick) { dismiss(); made(nil) }; busy = false }
    }
}
struct Tight: LabelStyle { func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 5) { c.icon; c.title } } }
