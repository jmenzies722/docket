import SwiftUI

/// The bottom bar: one slim glass pill for the four places, one round button to ask Docket and one to add something. Tap a place, or slide a finger along and the page follows. Only the place you're in says its name.
struct Bottom: View {
    @Binding var page: Page; var need: Int; var talk: (() -> Void)?; var add: () -> Void; @Namespace private var pill; @State private var spots: [Page: CGRect] = [:]; @State private var from: Int?; @GestureState private var sliding = false; @Environment(\.accessibilityReduceMotion) private var still
    private let places: [(Page, String, String, String)] = [(.today, "Today", "tray", "tray.fill"), (.soon, "Upcoming", "calendar", "calendar"), (.goals, "Goals", "target", "target"), (.done, "Done", "checkmark.circle", "checkmark.circle.fill")]
    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    ForEach(places, id: \.0) { p, name, icon, full in
                        let on = p == page
                        Button { withAnimation(still ? nil : .spring(duration: 0.35, bounce: 0.2)) { page = p } } label: {
                            HStack(spacing: 6) { Image(systemName: on ? full : icon).font(.system(size: 16, weight: .medium)).overlay(alignment: .topTrailing) { if p == .today, need > 0, !on { Circle().fill(Color.dot).frame(width: 7, height: 7).offset(x: 4, y: -2) } }; if on { Text(name).font(.system(size: 13, weight: .semibold)).fixedSize() } }
                                .foregroundStyle(on ? Color.ink : .mute).padding(.horizontal, on ? 13 : 0).frame(minWidth: 46, minHeight: 38).background { if on { Capsule().fill(Color.ink.opacity(0.09)).matchedGeometryEffect(id: "on", in: pill) } }.padding(.vertical, 4).contentShape(.rect)
                        }.buttonStyle(.plain).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { spots[p] = $0 }.accessibilityLabel(p == .today && need > 0 ? "Today, \(need) need you" : name).accessibilityAddTraits(on ? .isSelected : []).accessibilityRemoveTraits(on ? [] : .isSelected)
                    }
                }.padding(.horizontal, 4).contentShape(.capsule).simultaneousGesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).updating($sliding) { _, on, _ in on = true }.onChanged { slide($0.startLocation.x, $0.location.x) }).glassEffect(.regular.interactive(), in: .capsule).scaleEffect(sliding && !still ? 1.05 : 1).animation(.spring(duration: 0.3, bounce: 0.35), value: sliding).onChange(of: sliding) { _, on in if !on { from = nil } }
                if let talk { Button(action: talk) { Image(systemName: "sparkles").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.blue).frame(width: 46, height: 46).contentShape(.circle) }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Ask Docket") }
                Button(action: add) { Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 46, height: 46).contentShape(.circle) }.buttonStyle(.plain).glassEffect(.regular.tint(.action).interactive(), in: .circle).accessibilityLabel(page == .goals ? "New goal" : "Add something")
            }
        }.padding(.bottom, 2).frame(maxWidth: .infinity).background(alignment: .bottom) { LinearGradient(stops: [.init(color: Color.bg.opacity(0), location: 0), .init(color: Color.bg.opacity(0.9), location: 0.6), .init(color: Color.bg, location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 118).offset(y: 34).allowsHitTesting(false) }.accessibilityElement(children: .contain).accessibilityLabel("Places")
    }
    /// Counts places from where the finger went down, a quarter of the bar each. The place you're in is wider, so the bar shifts under the finger, and reading its position would skip one.
    private func slide(_ start: CGFloat, _ x: CGFloat) {
        guard spots.count == places.count, let i = from ?? places.indices.min(by: { gap(spots[places[$0].0]!, start) < gap(spots[places[$1].0]!, start) }) else { return }
        from = i; let step = spots.values.map(\.width).reduce(0, +) / CGFloat(places.count), to = places[min(max(0, i + Int(((x - start) / step).rounded())), places.count - 1)].0; guard to != page else { return }
        withAnimation(still ? nil : .spring(duration: 0.3, bounce: 0.18)) { page = to }
    }
    private func gap(_ r: CGRect, _ x: CGFloat) -> CGFloat { x < r.minX ? r.minX - x : x > r.maxX ? x - r.maxX : 0 }
}
/// Light, dark, or whatever the iPhone is set to.
enum Look: String, CaseIterable {
    case auto = "Auto", light = "Light", dark = "Dark"
    @MainActor func use() { for s in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) { for w in s.windows { UIView.transition(with: w, duration: 0.25, options: .transitionCrossDissolve) { w.overrideUserInterfaceStyle = self == .auto ? .unspecified : self == .light ? .light : .dark } } } }
}
/// Everything one step smaller than the text size set on the iPhone, so more fits. The large accessibility sizes are left alone.
struct Snug: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    func body(content: Content) -> some View { let all = DynamicTypeSize.allCases, n = all.firstIndex(of: size) ?? 0; content.dynamicTypeSize(size.isAccessibilitySize || n == 0 ? size : all[n - 1]) }
}
