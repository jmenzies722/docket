import AppKit
import SwiftUI

/// The box that opens over whatever you're doing. Type, press Return, and you're back where you were.
final class BoxPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ s: Any?) { orderOut(nil) }
    override func resignKey() { super.resignKey(); orderOut(nil) }
}
@MainActor final class Box {
    private let feed: Feed; private var panel: BoxPanel?; var open: (String) -> Void = { _ in }
    init(_ f: Feed) { feed = f }
    var showing: Bool { panel?.isVisible == true }
    func toggle() { if let p = panel, p.isVisible { p.orderOut(nil) } else { show() } }
    func show() {
        let p = panel ?? { let p = BoxPanel(contentRect: .init(x: 0, y: 0, width: 640, height: 420), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true); p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.level = .modalPanel; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false; p.animationBehavior = .utilityWindow; panel = p; return p }()
        // A new view each time, so the last thing you typed never comes back by surprise.
        p.contentView = NSHostingView(rootView: BoxView(feed: feed, shut: { [weak p] in p?.orderOut(nil) }, open: { [weak self, weak p] k in p?.orderOut(nil); self?.open(k) }))
        let s = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? .zero; p.setFrameOrigin(.init(x: s.midX - 320, y: s.maxY - s.height * 0.2 - 420)); p.makeKeyAndOrderFront(nil)
    }
}
struct BoxView: View {
    var feed: Feed; var shut: () -> Void; var open: (String) -> Void
    @State private var text = ""; @State private var said: String?; @State private var wrong: String?; @State private var busy = false; @FocusState private var typing: Bool
    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var project: Project? { let all = feed.state?.projects ?? []; return Guess.project(text, all.map(\.name)).flatMap { n in all.first { $0.name == n } } }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if let said { Label(said, systemImage: "checkmark.circle.fill").symbolRenderingMode(.multicolor).font(.system(size: 17)).frame(maxWidth: .infinity, alignment: .leading) } else {
                    TextField("What needs doing?", text: $text, axis: .vertical).textFieldStyle(.plain).font(.system(size: 17)).lineLimit(1...5).focused($typing).disabled(busy)
                        .onKeyPress(keys: [.return], phases: .down) { k in if k.modifiers.contains(.shift) || k.modifiers.contains(.option) { return .ignored }; add(give: k.modifiers.contains(.command)); return .handled }
                        .onChange(of: text) { wrong = nil }
                    if let p = project { HStack(spacing: 5) { Circle().fill(Color(hex6: p.color)).frame(width: 7, height: 7); Text(p.name) }.font(.system(size: 11)).foregroundStyle(.secondary).fixedSize() }
                }
            }.padding(.horizontal, 16).frame(minHeight: 48)
            if let wrong { line; Text(wrong).font(.system(size: 12)).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 9) }
            else if said == nil, !words.isEmpty { line; HStack(spacing: 14) { hint("⏎", "Add"); hint("⌘⏎", "Give to an agent"); Spacer(); if project == nil { Text("Type # and a project name") } }.font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 8) }
            else if said == nil, !feed.need.isEmpty { line; VStack(spacing: 0) { ForEach(feed.need.prefix(6)) { NeedRow(item: $0, open: open) } }.padding(5) }
        }.frame(width: 580).glassEffect(.regular, in: .rect(cornerRadius: 18)).shadow(color: .black.opacity(0.28), radius: 24, y: 12).padding(30).frame(width: 640, height: 420, alignment: .top)
            .onAppear { typing = true }.onExitCommand(perform: shut)
    }
    private var line: some View { Color.primary.opacity(0.1).frame(height: 0.5) }
    private func hint(_ k: String, _ s: String) -> some View { HStack(spacing: 5) { Text(k).foregroundStyle(.tertiary); Text(s) } }
    private func add(give: Bool) {
        guard !words.isEmpty, !busy else { return }; busy = true
        Task {
            let (r, bad) = await feed.send("api/tasks", ["text": words, "give": give]); busy = false; if let bad { wrong = bad; typing = true; return }
            if let n = r?.note, !n.isEmpty { said = "Added. \(n)" } else { said = give ? "An agent has it" : (r?.task?.project).flatMap { $0.isEmpty ? nil : "Added to \($0)" } ?? "Added" }
            try? await Task.sleep(for: .seconds((r?.note ?? "").isEmpty ? 0.8 : 2.6)); shut()
        }
    }
}
private struct NeedRow: View {
    var item: Item; var open: (String) -> Void; @State private var over = false
    var body: some View {
        Button { open(item.key) } label: { HStack(spacing: 9) { Circle().strokeBorder(.orange, lineWidth: 1.5).overlay { Circle().fill(.orange).padding(3.6) }.frame(width: 13, height: 13); Text(item.title).lineLimit(1).layoutPriority(1); Text(item.why).foregroundStyle(.secondary).font(.system(size: 11)).lineLimit(1); Spacer(minLength: 0) }.font(.system(size: 13)).padding(.horizontal, 11).frame(height: 28).background(over ? AnyShapeStyle(.primary.opacity(0.08)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8)).contentShape(.rect) }.buttonStyle(.plain).onHover { over = $0 }
    }
}
extension Color { init(hex6: String) { let v = Int(hex6.dropFirst(), radix: 16) ?? 0x8a8a90; self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) } }
