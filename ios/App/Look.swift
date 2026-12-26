import SwiftUI

extension UIColor { convenience init(_ v: Int, _ a: Double = 1) { self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: a) } }
extension Color {
    static func duo(_ d: Int, _ l: Int, _ da: Double = 1, _ la: Double = 1) -> Color { Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(d, da) : UIColor(l, la) }) }
    static let tile = duo(0x1f1f2b, 0xffffff), rim = duo(0xd6d6eb, 0x1e1e3c, 0.1, 0.09), bg = duo(0x171721, 0xf7f7fa), panel = duo(0x1e1e2a, 0xf4f5f9), up = duo(0x272735, 0xeff0f5), line = duo(0xededfa, 0x1e1e3c, 0.1, 0.1), track = duo(0xededfa, 0x1e1e3c, 0.11, 0.09)
    static let ink = duo(0xededf3, 0x1e1e2a), mute = duo(0xb7b7c4, 0x535461), faint = duo(0x9393a2, 0x696a78), blue = duo(0xa3b0ff, 0x4354d6), action = duo(0x5266eb, 0x5266eb), g1 = duo(0x6d7ff2, 0x5266eb), g2 = duo(0x8d9bfb, 0x7d8df5)
    static let dawn = duo(0xe6b06a, 0x9a5200), dot = duo(0xe2a252, 0xec920f), good = duo(0x5fc592, 0x17824d), bad = duo(0xf5807a, 0xc6302a), mint1 = Color(hex: "#86f0b6")
    /// Areas are told apart by shape and name. Colour is kept for what needs you, what is done and what you can press.
    static func area(_ a: String) -> Color { mute }
    init(hex: String) { self.init(UIColor(Int(hex.dropFirst(), radix: 16) ?? 0x83849a)) }
}
/// Apple's own type, in its own text styles, so it follows the size you've set on your iPhone.
extension Font {
    static func ui(_ s: CGFloat, _ w: String = "Text", _ to: TextStyle = .body) -> Font {
        let t: TextStyle = s >= 30 ? .title : s >= 24 ? .title2 : s >= 15.6 ? .callout : s >= 15.2 ? .subheadline : s >= 14 ? .footnote : .caption
        return .system(t, weight: w == "Bold" ? .semibold : w == "Medium" ? .medium : .regular)
    }
    static func code(_ s: CGFloat) -> Font { .system(s >= 13.5 ? .footnote : .caption, design: .monospaced) }
}
/// Things you can press give a little, and spring back.
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.96 : 1).animation(.spring(duration: 0.3, bounce: 0.45), value: c.isPressed) } }
extension View { func glass(_ r: CGFloat) -> some View { glassEffect(.regular.interactive(), in: .rect(cornerRadius: r)) } }
/// A wide glass button. The one you most likely want is tinted.
struct Main: ButtonStyle {
    var strong = true; @Environment(\.isEnabled) private var on
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(strong ? .white : Color.ink).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 40).contentShape(.capsule).glassEffect(strong ? .regular.tint(.action).interactive() : .regular.interactive(), in: .capsule).opacity(on ? 1 : 0.5) }
}
/// The same two buttons, on the indigo card.
struct OnCard: ButtonStyle { var strong = true; func makeBody(configuration c: Configuration) -> some View { c.label.font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.white).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 40).background(strong ? Color.action : .white.opacity(0.1), in: .capsule).contentShape(.capsule).scaleEffect(c.isPressed ? 0.96 : 1).animation(.spring(duration: 0.3, bounce: 0.4), value: c.isPressed) } }
/// A small choice, quiet until you press it.
struct Chip: ButtonStyle { var on = false; func makeBody(configuration c: Configuration) -> some View { c.label.font(.subheadline.weight(.medium)).lineLimit(1).fixedSize().foregroundStyle(on ? .white : Color.ink).padding(.horizontal, 11).frame(height: 29).background(on ? Color.action : .up, in: .capsule).scaleEffect(c.isPressed ? 0.94 : 1).animation(.spring(duration: 0.3, bounce: 0.45), value: c.isPressed) } }
extension String {
    /// The symbol for one of the areas.
    var areaIcon: String { ["Code", "Business", "Money", "Health", "Home", "People", "Learning"].contains(self) ? self : "folder" }
}
/// How far a goal is. What today added is green, the same everywhere a goal shows up.
struct Meter: View {
    var value: Double; var done = false; var from: Double? = nil; var card = false
    var body: some View { GeometryReader { g in let w = { (v: Double) in v > 0 ? max(6, g.size.width * min(1, v)) : 0 }, was = min(from ?? value, value), fill = card ? AnyShapeStyle(.white) : done ? AnyShapeStyle(Color.good) : AnyShapeStyle(LinearGradient(colors: [.g1, .g2], startPoint: .leading, endPoint: .trailing))
        Capsule().fill(card ? AnyShapeStyle(.white.opacity(0.24)) : AnyShapeStyle(Color.track)).overlay(alignment: .leading) { if was < value { Capsule().fill(card ? Color.mint1 : .good).frame(width: w(value)) } }.overlay(alignment: .leading) { Capsule().fill(fill).frame(width: w(was)) } }.frame(height: 4).animation(.spring(duration: 0.8, bounce: 0.15), value: value).accessibilityHidden(true) }
}
/// A little colour in the air at the top of each page.
struct Air: View { var body: some View { ZStack(alignment: .top) { Color.bg; RadialGradient(colors: [Color.action.opacity(0.07), .clear], center: .topLeading, startRadius: 0, endRadius: 380).frame(height: 380); RadialGradient(colors: [Color.duo(0x7496ff, 0x78beff).opacity(0.03), .clear], center: .topTrailing, startRadius: 0, endRadius: 280).frame(height: 300) }.ignoresSafeArea() } }
struct Ring: View {
    var group: String; var size = 17.0; /** On a chip that is pressed, where everything is white. */ var on = false;
    private func tint(_ c: Color) -> Color { on ? .white : c }
    var body: some View {
        ZStack {
            switch group {
            case "need": Circle().fill(tint(.dot)); Image(systemName: "exclamationmark").font(.system(size: size * 0.52, weight: .heavy)).foregroundStyle(on ? Color.action : .bg)
            case let g where g.hasPrefix("ask."): Glyph(String(g.dropFirst(4)), size).foregroundStyle(tint(.dot))
            case "work": Spin(size: size, tint: tint(.blue))
            case "claude": Glyph("agents", size).foregroundStyle(tint(.blue))
            case "mail": Glyph("mail", size).foregroundStyle(tint(Color.area("Home")))
            case "done", "some": Circle().fill(tint(.good)); Image(systemName: "checkmark").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(on ? Color.action : .bg)
            case "pick": RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.action); Image(systemName: "checkmark").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white)
            case "unpick": RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.faint, lineWidth: 1.6)
            case "due": Circle().stroke(tint(.mute), lineWidth: 2)
            case "moved": Glyph("later", size).foregroundStyle(tint(.faint))
            case "goal": Glyph("goals", size).foregroundStyle(tint(.g2))
            case "eve": Glyph("night", size).foregroundStyle(tint(.faint))
            default: Circle().stroke(tint(.faint), lineWidth: 1.6)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}
struct Prose: View {
    var text: String
    static func inline(_ s: String) -> AttributedString {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
        for r in a.runs { if r.inlinePresentationIntent?.contains(.code) == true { a[r.range].font = .code(14) } else if r.inlinePresentationIntent?.contains(.stronglyEmphasized) == true { a[r.range].font = .ui(16.5, "Bold") }; if r.link != nil { a[r.range].link = nil } }
        return a
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Passage.read(text).enumerated()), id: \.offset) { _, b in
                switch b {
                case .text(let s): Text(Self.inline(s))
                case .head(let s): Text(Self.inline(s)).font(.ui(17, "Bold")).padding(.top, 6)
                case .item(let m, let s): HStack(alignment: .firstTextBaseline, spacing: 9) { Text(m).foregroundStyle(Color.faint).monospacedDigit(); Text(Self.inline(s)) }
                case .code(let s): Text(s).font(.code(13)).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color.panel, in: .rect(cornerRadius: 10))
                case .table(let rows): VStack(alignment: .leading, spacing: 0) { ForEach(Array(rows.dropFirst(rows.count > 1 ? 1 : 0).enumerated()), id: \.offset) { _, r in VStack(alignment: .leading, spacing: 2) { Text(Self.inline(r.first ?? "")).font(.ui(16.5, "Medium")); if r.count > 1 { Text(Self.inline(zip(r, rows[0]).dropFirst().map { rows.count > 1 && !$1.isEmpty ? "\($1): \($0)" : $0 }.joined(separator: ", "))).foregroundStyle(Color.mute).font(.ui(15)) } }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Color.line.frame(height: 1) } } }
                }
            }
        }.font(.ui(16.5)).foregroundStyle(Color.ink).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
    }
}
struct DayView: View {
    var state: ListState; var open: (String) -> Void; @State private var grown = false; @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let d = DayLine(runs: state.runs, now: state.now), gap = 13.0
        VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    ForEach(d.bars) { b in
                        let w = max(9, b.w * g.size.width)
                        Capsule().fill(b.state == "need" ? AnyShapeStyle(LinearGradient(colors: [Color.blue.opacity(0.5), .dot], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.blue.opacity(b.state == "live" ? 0.85 : 0.42)))
                            .frame(width: grown || still ? w : 9, height: 7).overlay(alignment: .trailing) { if b.state == "need" { Circle().fill(Color.dot).frame(width: 11, height: 11).background { Circle().fill(Color.bg).padding(-3) }.offset(x: 4) } }
                            .contentShape(.rect.inset(by: -8)).onTapGesture { open(b.key) }.offset(x: min(b.x * g.size.width, g.size.width - w), y: g.size.height - 14 - Double(d.lanes - b.lane) * gap + gap / 2)
                    }
                }
            }.frame(height: CGFloat(d.lanes) * 13 + 18).overlay(alignment: .bottom) { Color.dot.opacity(0.5).frame(height: 1) }.overlay(alignment: .trailing) { Color.ink.opacity(0.35).frame(width: 1) }
            GeometryReader { g in ZStack(alignment: .topLeading) { ForEach(Array(d.ticks.enumerated()), id: \.offset) { _, t in Text(t.name).fixedSize().position(x: t.x * g.size.width, y: 8) }; Text("Now").foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .trailing) } }.frame(height: 18).font(.ui(13, "Text", .caption)).foregroundStyle(Color.faint)
        }.dynamicTypeSize(...DynamicTypeSize.xxLarge).accessibilityElement().accessibilityLabel("Today's agent runs: \(Set(d.bars.map(\.key)).count) sessions, \(d.bars.filter { $0.state == "live" }.count) running now")
            .onAppear { withAnimation(.spring(duration: 0.9, bounce: 0.1)) { grown = true } }
    }
}
/// The raised card everything sits on. In a list each row draws its own piece of it: the first has the top corners, the last has the bottom ones.
struct Seat: View {
    var first = true; var last = true
    var body: some View {
        let s = UnevenRoundedRectangle(topLeadingRadius: first ? 16 : 0, bottomLeadingRadius: last ? 16 : 0, bottomTrailingRadius: last ? 16 : 0, topTrailingRadius: first ? 16 : 0, style: .continuous)
        s.fill(Color.tile).overlay { s.strokeBorder(Color.rim, lineWidth: 0.8).padding(.top, first ? 0 : -2).padding(.bottom, last ? 0 : -2).clipped() }
    }
}
extension View {
    /// One row of a raised card in a list.
    func seat(_ first: Bool = true, _ last: Bool = true, line: Bool = true, side: CGFloat = 34) -> some View {
        listRowInsets(.init(top: first ? 5 : 0, leading: side, bottom: last ? 5 : 0, trailing: 34)).listRowSeparator(.hidden, edges: .top).listRowSeparator(line && !last ? .visible : .hidden, edges: .bottom).listRowSeparatorTint(.line).alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }.listRowBackground(Seat(first: first, last: last).padding(.horizontal, 20))
    }
    /// Anything else on the same card.
    func raised(_ h: CGFloat = 14, _ v: CGFloat = 12) -> some View { padding(.horizontal, h).padding(.vertical, v).background { Seat().shadow(color: .black.opacity(0.14), radius: 8, y: 4) } }
}
