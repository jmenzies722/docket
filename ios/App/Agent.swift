import SwiftUI

/// The four parts of an agent's work, in the same words as on the Mac.
extension Job {
    static let parts = [("look", "Reading"), ("make", "Making"), ("check", "Checking"), ("yours", "Your turn")]
    var going: Bool { state == "working" || state == "waiting" }
    /// Where it is, from 0 to 3. An agent that stopped to ask, or got stuck, stays at the part it reached.
    var part: Int { let k = state == "stuck" || state == "question" ? log?.last { $0.kind != "you" }?.kind ?? "look" : stage ?? "look"; return Self.parts.firstIndex { $0.0 == k } ?? -1 }
    /// Whether it really did a part. Work from before Docket kept this is taken as whole.
    func did(_ n: Int) -> Bool { n < part && (log?.isEmpty ?? true || log!.contains { $0.kind == Self.parts[n].0 }) }
    var tone: String { state == "stuck" ? "bad" : state == "question" ? "look" : verdict?.tone ?? "" }
    var headline: String {
        switch state {
        case "working": stage == "make" ? desk == true ? "Writing it" : "Making the change" : stage == "check" ? "Checking its work" : "Reading first"
        case "waiting": (place ?? 1) > 1 ? "Number \(place!) in line" : "Next in line"
        case "question": "It needs an answer"
        case "stuck": "It stopped"
        case "kept": lands == "pr" ? "Pull request opened" : desk == true ? "In your files" : "Added to \(branch)"
        default: desk == true ? "Ready to read" : "Ready to review"
        }
    }
    /// How long it has worked, in words. Waiting in line doesn't count.
    func spent(_ now: Double) -> String {
        let ms = (worked ?? 0) + (state == "working" ? max(0, now - since) : 0); if ms <= 0 { return "" }
        let t = ms < 60_000 ? "under a minute" : Day.length(ms); return state == "working" ? ms < 60_000 ? "Just started" : "\(t) so far" : going ? "" : (state == "question" || state == "stuck" ? "Worked " : "Took ") + t
    }
}
extension Color { static func tone(_ t: String) -> Color { t == "good" ? .good : t == "look" ? .dot : t == "bad" ? .bad : .action } }

/// How far along it is. Filled is behind it, moving is now.
struct Track: View {
    var job: Job; var big = false; @State private var on = false; @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: big ? 5 : 3) {
            ForEach(Array(Job.parts.enumerated()), id: \.offset) { n, p in
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(n == job.part || job.did(n) ? fill(n) : .track).frame(height: big ? 5 : 4).opacity(n == job.part && job.state == "working" && on && !still ? 0.5 : 1)
                    if big { Text(p.1).font(.caption.weight(n == job.part ? .semibold : .regular)).foregroundStyle(n == job.part ? Color.ink : job.did(n) ? .mute : .faint).lineLimit(1).minimumScaleFactor(0.7) }
                }.frame(maxWidth: big ? .infinity : 15)
            }
        }.animation(still ? nil : .easeInOut(duration: 0.9).repeatForever(), value: on).onAppear { on = true }.accessibilityElement(children: .ignore).accessibilityLabel(job.state == "waiting" ? "In line" : job.part < 0 ? "" : Job.parts[job.part].1)
    }
    private func fill(_ n: Int) -> Color { job.going ? .action : job.tone == "good" || n == job.part ? .tone(job.tone) : .action }
}
/// The first thing on an agent's page: where it is, how long it took, and what Docket can vouch for.
struct StateCard<Extra: View>: View {
    var item: Item; var job: Job; var now: Double; @ViewBuilder var extra: Extra
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) { Text(job.headline).font(.headline).foregroundStyle(Color.ink).contentTransition(.numericText()); Spacer(); Text(job.spent(now)).font(.footnote).monospacedDigit().foregroundStyle(Color.mute) }
            if !line.isEmpty { Text(line).font(.subheadline).foregroundStyle(job.state == "question" ? Color.ink : .mute).fixedSize(horizontal: false, vertical: true) }
            extra
            if job.part >= 0, job.stage != nil { Track(job: job, big: true).padding(.top, 10) }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.tone(job.tone).opacity(0.12), in: .rect(cornerRadius: 20, style: .continuous)).animation(.snappy, value: job.stage)
    }
    private var line: String { switch job.state { case "question": item.ask ?? ""; case "waiting": "It starts by itself when another agent finishes."; case "working", "stuck": item.why; default: job.verdict?.text ?? "" } }
}
/// Everything it did, in order, with what you told it along the way.
struct Story: View {
    var log: [Did]; var going: Bool; var working: Bool; @State private var all = false
    var body: some View {
        let show = all ? log : going ? Array(log.suffix(5)) : []
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text(going ? "What it’s doing" : "What it did").font(.ui(15.5, "Bold", .headline)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader); Spacer(); if all || log.count > show.count { Button(all ? "Show less" : going ? "Show all \(log.count)" : "Show \(Words.count(log.count, "step"))") { withAnimation(.snappy) { all.toggle() } }.buttonStyle(.plain).font(.subheadline).foregroundStyle(Color.blue).frame(minHeight: 36).contentShape(.rect) } }.padding(.top, 10)
            ForEach(Array(show.enumerated()), id: \.offset) { n, d in
                let live = working && n == show.count - 1 && d.kind != "you"
                HStack(alignment: .top, spacing: 12) {
                    Circle().fill(color(d)).frame(width: 8, height: 8).padding(.top, 6).background(alignment: .top) { if n < show.count - 1 { Color.line.frame(width: 1, height: 200).offset(y: 14) } }
                    (Text(d.kind == "you" ? "You said “\(d.text)”" : d.text).foregroundStyle(live || d.kind == "you" ? Color.ink : .mute) + Text(d.ok == true ? "  Passed" : d.ok == false ? "  Didn’t pass" : "").foregroundStyle(d.ok == true ? Color.good : .bad)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4); Text(Words.clock(d.at)).font(.caption).monospacedDigit().foregroundStyle(Color.faint).padding(.top, 2)
                }.font(.subheadline).padding(.vertical, 5).clipped().accessibilityElement(children: .combine)
            }
        }
    }
    private func color(_ d: Did) -> Color { d.ok == true ? .good : d.ok == false ? .bad : d.kind == "you" ? .dot : d.kind == "look" ? .faint : .action }
}
/// Who's working right now, always in sight on Today.
struct AtWork: View {
    @Bindable var mac: Mac; var items: [Item]; var open: (String) -> Void
    var body: some View {
        if !items.isEmpty {
            Head(name: "Agents", n: items.count)
            ForEach(items.prefix(4)) { i in
                Button { open(i.key) } label: {
                    HStack(spacing: 12) {
                        Ring(group: i.job?.state == "waiting" ? "next" : "work")
                        VStack(alignment: .leading, spacing: 2) { Text(i.title.components(separatedBy: "\n")[0]).font(.callout.weight(.medium)).foregroundStyle(Color.ink); Text(i.job?.state == "waiting" ? i.job!.headline : i.why).font(.footnote).foregroundStyle(Color.mute).contentTransition(.opacity) }.lineLimit(1)
                        Spacer(minLength: 0); if let j = i.job, j.stage != nil { Track(job: j).frame(width: 69) }
                    }.frame(minHeight: 50).contentShape(.rect)
                }.buttonStyle(.plain).quietRow(top: 0, bottom: 0)
            }
        }
    }
}
