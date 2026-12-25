import SwiftUI

extension UIColor { convenience init(_ v: Int, _ a: Double = 1) { self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: a) } }
extension Color {
    static func duo(_ d: Int, _ l: Int, _ da: Double = 1, _ la: Double = 1) -> Color { Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(d, da) : UIColor(l, la) }) }
    static let bg = duo(0x111118, 0xffffff), panel = duo(0x22222d, 0xf4f5f9), up = duo(0x2a2a37, 0xeceef5), line = duo(0xededfa, 0x1e1e3c, 0.1, 0.1), track = duo(0xededfa, 0x1e1e3c, 0.11, 0.09)
    static let ink = duo(0xf0f0f6, 0x1c1c28), mute = duo(0xb3b5c6, 0x50515f), faint = duo(0x9496a8, 0x666778), blue = duo(0x9aa7ff, 0x4354d6), action = duo(0x5266eb, 0x5266eb), g1 = duo(0x7486ff, 0x5266eb), g2 = duo(0xb9a4ff, 0x9d86f0)
    static let dawn = duo(0xf5b45c, 0x9a5200), dot = duo(0xf0a23c, 0xec920f), good = duo(0x4fc98a, 0x17824d), bad = duo(0xff7d75, 0xc6302a), mint1 = Color(hex: "#86f0b6")
    static func area(_ a: String) -> Color { ["Code": duo(0x7c8dff, 0x5266eb), "Business": duo(0xe79a3c, 0xc87a14), "Money": duo(0x43b581, 0x23905f), "Health": duo(0xf0637c, 0xdc4360), "Home": duo(0x4fa9d8, 0x2a87b8), "People": duo(0xd077d8, 0xb155ba), "Learning": duo(0xa884f5, 0x8560d8)][a] ?? faint }
    init(hex: String) { self.init(UIColor(Int(hex.dropFirst(), radix: 16) ?? 0x83849a)) }
}
/// Apple's own type, in its own text styles, so it follows the size you've set on your iPhone.
extension Font {
    static func ui(_ s: CGFloat, _ w: String = "Text", _ to: TextStyle = .body) -> Font {
        let t: TextStyle = s >= 30 ? .title : s >= 24 ? .title2 : s >= 15.6 ? .callout : s >= 15.2 ? .subheadline : s >= 14 ? .footnote : .caption
        return .system(t, weight: w == "Bold" ? .semibold : w == "Medium" ? (s >= 24 ? .bold : .medium) : .regular)
    }
    static func code(_ s: CGFloat) -> Font { .system(s >= 13.5 ? .footnote : .caption, design: .monospaced) }
}
/// Things you can press give a little, and spring back.
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.96 : 1).animation(.spring(duration: 0.3, bounce: 0.45), value: c.isPressed) } }
extension View { func glass(_ r: CGFloat) -> some View { glassEffect(.regular.interactive(), in: .rect(cornerRadius: r)) } }
/// A wide glass button. The one you most likely want is tinted.
struct Main: ButtonStyle {
    var strong = true; @Environment(\.isEnabled) private var on
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(strong ? .white : Color.ink).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44).contentShape(.capsule).glassEffect(strong ? .regular.tint(.action).interactive() : .regular.interactive(), in: .capsule).opacity(on ? 1 : 0.5) }
}
/// The same two buttons, on the indigo card.
struct OnCard: ButtonStyle { var strong = true; func makeBody(configuration c: Configuration) -> some View { c.label.font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(strong ? Color(hex: "#3040b0") : .white).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 46).background(.white.opacity(strong ? 1 : 0.17), in: .capsule).contentShape(.capsule).scaleEffect(c.isPressed ? 0.96 : 1).animation(.spring(duration: 0.3, bounce: 0.4), value: c.isPressed) } }
/// A small choice, quiet until you press it.
struct Chip: ButtonStyle { var on = false; func makeBody(configuration c: Configuration) -> some View { c.label.font(.subheadline.weight(.medium)).lineLimit(1).fixedSize().foregroundStyle(on ? .white : Color.ink).padding(.horizontal, 12).frame(height: 32).background(on ? Color.action : .up, in: .capsule).scaleEffect(c.isPressed ? 0.94 : 1).animation(.spring(duration: 0.3, bounce: 0.45), value: c.isPressed) } }
extension String {
    /// The symbol for one of the areas.
    var areaIcon: String { ["Code": "chevron.left.forwardslash.chevron.right", "Business": "briefcase.fill", "Money": "creditcard.fill", "Health": "heart.fill", "Home": "house.fill", "People": "person.2.fill", "Learning": "book.fill"][self] ?? "circle" }
}
/// How far a goal is. What today added is green, the same everywhere a goal shows up.
struct Meter: View {
    var value: Double; var done = false; var from: Double? = nil; var card = false
    var body: some View { GeometryReader { g in let w = { (v: Double) in v > 0 ? max(6, g.size.width * min(1, v)) : 0 }, was = min(from ?? value, value), fill = card ? AnyShapeStyle(.white) : done ? AnyShapeStyle(Color.good) : AnyShapeStyle(LinearGradient(colors: [.g1, .g2], startPoint: .leading, endPoint: .trailing))
        Capsule().fill(card ? AnyShapeStyle(.white.opacity(0.24)) : AnyShapeStyle(Color.track)).overlay(alignment: .leading) { if was < value { Capsule().fill(card ? Color.mint1 : .good).frame(width: w(value)) } }.overlay(alignment: .leading) { Capsule().fill(fill).frame(width: w(was)) } }.frame(height: 4).animation(.spring(duration: 0.8, bounce: 0.15), value: value).accessibilityHidden(true) }
}
/// Finished today, out of what today holds.
struct DayRing: View {
    var done: Int; var left: Int
    var body: some View {
        ZStack { Circle().stroke(Color.track, lineWidth: 4.5); Circle().trim(from: 0, to: done + left == 0 ? 0 : Double(done) / Double(done + left)).stroke(AngularGradient(colors: [.g1, .g2], center: .center), style: .init(lineWidth: 4.5, lineCap: .round)).rotationEffect(.degrees(-90)); Text("\(done)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText()) }
            .frame(width: 40, height: 40).animation(.spring(duration: 0.8, bounce: 0.2), value: done).accessibilityElement().accessibilityLabel("\(done) done today, \(left) to go")
    }
}
/// A little colour in the air at the top of each page.
struct Air: View { var body: some View { ZStack(alignment: .top) { Color.bg; RadialGradient(colors: [Color.action.opacity(0.2), .clear], center: .topLeading, startRadius: 0, endRadius: 380).frame(height: 380); RadialGradient(colors: [Color.duo(0x7496ff, 0x78beff).opacity(0.14), .clear], center: .topTrailing, startRadius: 0, endRadius: 280).frame(height: 300) }.ignoresSafeArea() } }
struct Ring: View {
    var group: String; @State private var turn = false; @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            switch group {
            case "need": Circle().stroke(Color.blue, lineWidth: 2); Circle().fill(Color.blue).padding(5)
            case "work": Circle().stroke(Color.line, lineWidth: 2); Circle().trim(from: 0, to: 0.27).stroke(Color.blue, style: .init(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(turn ? 360 : 0)).animation(still ? nil : .linear(duration: 2.2).repeatForever(autoreverses: false), value: turn).onAppear { turn = true }
            case "done": Circle().fill(Color.good); Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.bg)
            case "pick": Circle().fill(Color.action); Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
            case "due": Circle().stroke(Color.mute, lineWidth: 2)
            case "some": Circle().stroke(Color.good, lineWidth: 2); Circle().trim(from: 0.25, to: 0.75).fill(Color.good).padding(4)
            case "moved": Circle().stroke(Color.faint, lineWidth: 1.6); Image(systemName: "arrow.right").font(.system(size: 8, weight: .bold)).foregroundStyle(Color.mute)
            case "eve": Circle().stroke(Color.faint, style: .init(lineWidth: 1.6, dash: [2.6, 3.2]))
            default: Circle().stroke(Color.faint, lineWidth: 1.6)
            }
        }.frame(width: 18, height: 18).accessibilityHidden(true)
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
