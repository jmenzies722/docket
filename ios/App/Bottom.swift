import SwiftUI

/// The bottom bar: four places of the same size, always named, then one button to ask Docket and one to add something. Tap a place, or slide a finger along and the page follows it.
struct Bottom: View {
    @Binding var page: Page; var need: Int; var again: () -> Void; var talk: (() -> Void)?; var add: () -> Void; @Namespace private var pill; @State private var wide = 0.0; @GestureState private var sliding = false; @Environment(\.accessibilityReduceMotion) private var still
    static let places: [(page: Page, name: String, icon: String)] = [(.today, "Today", "now"), (.soon, "Upcoming", "soon"), (.goals, "Goals", "goals"), (.done, "Done", "done")]
    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 0) { ForEach(Self.places, id: \.page) { tab($0.page, $0.name, $0.icon) } }.padding(3.5).onGeometryChange(for: Double.self) { $0.size.width } action: { wide = $0 }.contentShape(.capsule)
                    .simultaneousGesture(DragGesture(minimumDistance: 8).updating($sliding) { _, on, _ in on = true }.onChanged { if let p = Self.place(at: $0.location.x, wide), p != page { go(p) } })
                    .glassEffect(.regular.interactive(), in: .capsule).scaleEffect(sliding && !still ? 1.03 : 1).animation(.spring(duration: 0.3, bounce: 0.35), value: sliding)
                if let talk { Button(action: talk) { Glyph("ask", 19).foregroundStyle(Color.blue).frame(width: 44, height: 44).contentShape(.circle) }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Ask Docket") }
                Button(action: add) { Glyph("plus", 19).foregroundStyle(.white).frame(width: 44, height: 44).contentShape(.circle) }.buttonStyle(.plain).glassEffect(.regular.tint(.action).interactive(), in: .circle).accessibilityLabel(page == .goals ? "New goal" : "Add something")
            }
        }.dynamicTypeSize(.large).padding(.horizontal, 24).padding(.bottom, 2).frame(maxWidth: 460).frame(maxWidth: .infinity).background(alignment: .bottom) { LinearGradient(stops: [.init(color: Color.bg.opacity(0), location: 0), .init(color: Color.bg.opacity(0.9), location: 0.6), .init(color: Color.bg, location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 124).offset(y: 34).allowsHitTesting(false) }.accessibilityElement(children: .contain).accessibilityLabel("Places")
    }
    private func tab(_ p: Page, _ name: String, _ icon: String) -> some View {
        let on = p == page
        return Button { on ? again() : go(p) } label: {
            VStack(spacing: 1) {
                Glyph(icon, 19, on: on).overlay(alignment: .topTrailing) { if p == .today, need > 0 { Text(need > 9 ? "9+" : "\(need)").font(.system(size: 9, weight: .bold)).monospacedDigit().foregroundStyle(Color.bg).padding(.horizontal, 4).frame(minWidth: 14, minHeight: 14).background(Color.dawn, in: .capsule).offset(x: 9, y: -4) } }
                Text(name).font(.system(size: 10, weight: on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }.foregroundStyle(on ? Color.blue : .mute).frame(maxWidth: .infinity, minHeight: 37).background { if on { Capsule().fill(Color.action.opacity(0.14)).matchedGeometryEffect(id: "on", in: pill) } }.contentShape(.rect)
        }.buttonStyle(.plain).accessibilityShowsLargeContentViewer { Label(name, image: "i." + icon) }.accessibilityLabel(p == .today && need > 0 ? "Today, \(need) need you" : name).accessibilityAddTraits(on ? .isSelected : []).accessibilityRemoveTraits(on ? [] : .isSelected)
    }
    private func go(_ p: Page) { withAnimation(still ? nil : .spring(duration: 0.34, bounce: 0.18)) { page = p } }
    /// Which place is under the finger. They're all the same size, so nothing moves while you slide.
    static func place(at x: Double, _ wide: Double) -> Page? { guard wide > 8 else { return nil }; return places[min(max(0, Int((x - 4) / ((wide - 8) / Double(places.count)))), places.count - 1)].page }
    static func order(_ p: Page) -> Int { places.firstIndex { $0.page == p } ?? 0 }
}
/// Light, dark, or whatever the iPhone is set to.
enum Look: String, CaseIterable {
    case auto = "Auto", light = "Light", dark = "Dark"
    @MainActor func use() { for s in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) { for w in s.windows { UIView.transition(with: w, duration: 0.25, options: .transitionCrossDissolve) { w.overrideUserInterfaceStyle = self == .auto ? .unspecified : self == .light ? .light : .dark } } } }
}
/// Everything two steps smaller than the text size set on the iPhone, so more fits. The large accessibility sizes are left alone.
struct Snug: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    func body(content: Content) -> some View { let all = DynamicTypeSize.allCases, n = all.firstIndex(of: size) ?? 0; content.dynamicTypeSize(size.isAccessibilitySize ? size : all[max(0, n - 2)]) }
}
