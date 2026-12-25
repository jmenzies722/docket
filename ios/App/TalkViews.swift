import SwiftUI

/// Say it in your own words and it happens. Docket shows what it did, and one press takes it back.
struct TalkSheet: View {
    @Bindable var mac: Mac; var go: (String) -> Void; @State private var draft = ""; @State private var asked: String?; @State private var hush = false; @FocusState private var typing: Bool; @Environment(\.dismiss) private var dismiss
    private var talk: Talk { mac.state?.talk ?? Talk(busy: false, said: []) }
    private var words: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Docket").font(.headline).foregroundStyle(Color.ink); Spacer(); if !talk.said.isEmpty { Button("Start over") { press("clear") }.font(.subheadline).foregroundStyle(Color.mute).frame(minHeight: 44) } }.frame(minHeight: 44).padding(.horizontal, 20).padding(.top, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if talk.said.isEmpty { VStack(alignment: .leading, spacing: 8) { ForEach(ideas, id: \.self) { t in Button(t) { say(t) }.buttonStyle(Chip()) } } }
                    ForEach(talk.said.suffix(20)) { said($0) }
                    if talk.busy { ProgressView().accessibilityLabel("Thinking") }
                }.padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            }.defaultScrollAnchor(talk.said.isEmpty ? .top : .bottom).scrollDismissesKeyboard(.interactively).animation(.snappy, value: talk)
            HStack(spacing: 8) {
                TextField("Ask, or say what you want done", text: $draft, axis: .vertical).lineLimit(1...4).font(.body).foregroundStyle(Color.ink).focused($typing).submitLabel(.send).onChange(of: draft) { _, v in if v.hasSuffix("\n") { draft = String(v.dropLast()); say(words) } }.padding(.horizontal, 16).padding(.vertical, 11).background(Color.up, in: .rect(cornerRadius: 22))
                if talk.busy { Button { press("stop") } label: { round("stop.fill") }.accessibilityLabel("Stop") } else { Button { say(words) } label: { round("arrow.up") }.disabled(words.isEmpty || hush).opacity(words.isEmpty ? 0.5 : 1).accessibilityLabel("Send") }
            }.buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 10)
        }.background(Color.bg).presentationDetents([.medium, .large]).presentationDragIndicator(.visible).onAppear { if talk.said.isEmpty { typing = true } }.sensoryFeedback(.impact(weight: .light), trigger: talk.said.last?.id)
            .task(id: talk.busy) { while talk.busy, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(600)); await mac.look() } }
            .onChange(of: talk) { _, t in guard let a = asked, !t.busy, let l = t.said.last, l.who == "docket", l.id != a else { return }; asked = nil; if let k = t.goes(after: a) { dismiss(); go(k) } }
    }
    private func round(_ i: String) -> some View { Image(systemName: i).font(.system(size: 16, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.action, in: .circle).contentShape(.circle) }
    private var ideas: [String] {
        let s = mac.state, late = (s?.items ?? []).filter(\.dueNow).count, made = (s?.group("need") ?? []).contains { $0.job != nil }, g = s?.goals?.first { $0.state == "on" }
        return ["What should I do next?", late > 1 ? "Move the \(late) late things to tomorrow" : "Plan my day", made ? "What did the agents finish?" : "What does my week look like?", g.map { "How is “\($0.title)” going?" } ?? "Help me set a goal"]
    }
    @ViewBuilder private func said(_ s: Talk.Said) -> some View {
        if s.who == "you" { Text(s.text).font(.callout).foregroundStyle(.white).padding(.horizontal, 15).padding(.vertical, 9).background(Color.action, in: .rect(cornerRadius: 19)).frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 44) } else {
            VStack(alignment: .leading, spacing: 8) {
                if s.bad == true { Text(s.text).font(.callout).foregroundStyle(Color.dawn) } else { Prose(text: s.text) }
                if let d = s.did { VStack(alignment: .leading, spacing: 6) { ForEach(Array(d.enumerated()), id: \.offset) { _, x in line(x, s.undone == true) } } }
                if let t = s.to { HStack(spacing: 8) { ForEach(t, id: \.key) { x in Button { dismiss(); go(x.key) } label: { HStack(spacing: 6) { Text(x.text).truncationMode(.tail); Image(systemName: "chevron.right").font(.caption.weight(.semibold)) }.foregroundStyle(Color.blue) }.buttonStyle(Hop()) } } }
                if let w = s.wait { VStack(alignment: .leading, spacing: 10) { ForEach(w, id: \.self) { Text($0).font(.callout.weight(.medium)).foregroundStyle(Color.ink) }; HStack(spacing: 8) { Button("Yes, do it") { press("yes", s.id) }.buttonStyle(Chip(on: true)); Button("No") { press("no", s.id) }.buttonStyle(Chip()) } } }
                if s.undone == true { Text("Taken back").font(.footnote).foregroundStyle(Color.faint) } else if s.undo == true { Button("Undo") { press("undo", s.id) }.buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(Color.blue).frame(minHeight: 32) }
            }.padding(.trailing, 24)
        }
    }
    @ViewBuilder private func line(_ x: Talk.Did, _ off: Bool) -> some View {
        let there = !off && x.key != nil && (mac.state?.items.contains { $0.key == x.key } == true || mac.state?.goals?.contains { "goal:" + $0.id == x.key } == true)
        Button { if let k = x.key { dismiss(); go(k) } } label: { HStack(alignment: .firstTextBaseline, spacing: 8) { Image(systemName: x.bad == true ? "exclamationmark.circle.fill" : "checkmark.circle.fill").font(.footnote).foregroundStyle(x.bad == true ? Color.dawn : .good); Text(x.text).font(.subheadline).strikethrough(off).foregroundStyle(there ? Color.ink : .mute).multilineTextAlignment(.leading) }.contentShape(.rect) }.buttonStyle(.plain).disabled(!there).opacity(off ? 0.55 : 1)
    }
    private func say(_ t: String) { guard !t.isEmpty, !talk.busy, !hush else { return }; hush = true; draft = ""; asked = talk.said.last?.id ?? ""; Task { if await !mac.act("talk", "say", t) { draft = t; asked = nil }; hush = false } }
    private func press(_ a: String, _ id: String = "") { Task { await mac.act("talk", a, id) } }
}
/// A way to somewhere in the app, under an answer. A long name is cut, never the row.
struct Hop: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.font(.subheadline.weight(.medium)).lineLimit(1).padding(.horizontal, 13).frame(minHeight: 36).background(Color.up, in: .capsule).contentShape(.capsule).scaleEffect(c.isPressed ? 0.95 : 1) } }
