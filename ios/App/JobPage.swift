import SwiftUI

/// A task an agent is on: what it's doing, what it asks, or what it made and the proof behind it.
struct JobPage: View {
    @Bindable var mac: Mac; var item: Item; var job: Job
    @State private var words = ""; @State private var telling = false; @State private var busy = false; @State private var sure = false; @State private var open: Change?; @FocusState private var typing: Bool; @Environment(\.dismiss) private var dismiss; @Environment(\.openURL) private var openURL
    private var asking: Bool { job.state == "question" }
    private var bad: Bool { job.state == "stuck" || job.checks.contains { $0.proof == "failed" } }
    private var desk: Bool { job.desk == true }
    private var place: String { job.lands == "pr" ? "a pull request into \(job.branch)" : "your \(job.branch) branch" }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(item.title).font(.ui(25, "Medium", .title)).tracking(-0.3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                Text([job.state == "working" ? "Working now" : item.why, job.state == "working" ? "started \(Words.ago(job.since))" : Words.ago(item.at), item.project].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(Color.mute)
                if job.state == "working" || job.state == "waiting" {
                    if !job.steps.isEmpty { head("What it's doing"); VStack(alignment: .leading, spacing: 9) { ForEach(Array(job.steps.enumerated()), id: \.offset) { n, s in dot(s, n == job.steps.count - 1) } } }
                    list("Done means", job.plan); Text(desk ? "It can read the web and write in its own folder. It can't send, post or buy anything." : "It's in its own copy, and ends up in \(place) only if you approve.").foregroundStyle(Color.mute).padding(.top, 8)
                } else { result }
            }.font(.ui(16)).padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
        }.scrollDismissesKeyboard(.interactively).safeAreaBar(edge: .bottom) { bar }.sheet(item: $open) { DiffView(mac: mac, key: item.key, tree: job.tree, file: $0, desk: desk) }
            .confirmationDialog("Open a pull request into \(job.branch)?", isPresented: $sure, titleVisibility: .visible) { Button("Open pull request") { approve() } } message: { Text("It goes on GitHub, where people who can see the project can read it.") }
            .toolbar { if item.group == "need", !telling { Menu("More", systemImage: "ellipsis") { Button(job.files.isEmpty ? "Mark done" : "Drop it", role: job.files.isEmpty ? nil : .destructive) { run { await mac.done(item); dismiss() } } }.tint(Color.mute) } }
    }
    @ViewBuilder private var result: some View {
        if asking { VStack(alignment: .leading, spacing: 12) { Text(item.ask ?? "").font(.ui(17.5, "Medium")).foregroundStyle(Color.ink); ForEach(job.options, id: \.self) { o in Button(o) { tell(o) }.buttonStyle(Main(strong: false)) } }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.dot.opacity(0.14), in: .rect(cornerRadius: 18)) }
        if asking || telling { TextField(asking ? "Or answer in your own words" : "What should change?", text: $words, axis: .vertical).lineLimit(3...8).focused($typing).padding(14).background(Color.panel, in: .rect(cornerRadius: 13)).overlay { RoundedRectangle(cornerRadius: 13).stroke(typing ? Color.blue : Color.line) } }
        if !job.careful.isEmpty, job.state != "kept" { VStack(alignment: .leading, spacing: 5) { Text("Look at this closely").font(.ui(16.5, "Bold")); ForEach(job.careful, id: \.self) { Text($0) } }.foregroundStyle(Color.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.dot.opacity(0.14), in: .rect(cornerRadius: 18)) }
        if !job.summary.isEmpty { Prose(text: job.summary) }
        if let u = item.issue { LinearLink(mac: mac, item: item, issue: u) {} }
        if let u = job.url, let to = URL(string: u), to.scheme == "https" { Button("Open the pull request on GitHub") { openURL(to) }.foregroundStyle(Color.blue).font(.ui(16.5, "Medium")) }
        if !job.checks.isEmpty { head("Proof"); VStack(spacing: 0) { ForEach(Array(job.checks.enumerated()), id: \.offset) { CheckRow(check: $1) } } } else if job.state == "review", !desk, !job.files.isEmpty { head("Proof"); Text("It didn't run any checks, so read the changes yourself.").foregroundStyle(Color.mute) }
        if !job.files.isEmpty { head(desk ? "What it wrote" : job.files.count == 1 ? "1 file changed" : "\(job.files.count) files changed"); LazyVStack(spacing: 0) { ForEach(job.files) { f in Button { open = f } label: { FileRow(file: f) }.buttonStyle(.plain) } } }
        list("What done meant", job.plan)
        if job.unsaved > 0 { Text("Its copy didn't have the \(job.unsaved == 1 ? "1 unsaved change" : "\(job.unsaved) unsaved changes") in your project.").foregroundStyle(Color.mute).padding(.top, 6) }
    }
    private func head(_ s: String) -> some View { Text(s).font(.ui(15.5, "Bold", .headline)).foregroundStyle(Color.ink).padding(.top, 10).accessibilityAddTraits(.isHeader) }
    @ViewBuilder private func list(_ t: String, _ a: [String]) -> some View { if !a.isEmpty { head(t); VStack(alignment: .leading, spacing: 9) { ForEach(Array(a.enumerated()), id: \.offset) { dot($1, false) } } } }
    private func dot(_ s: String, _ live: Bool) -> some View { HStack(alignment: .firstTextBaseline, spacing: 11) { Circle().fill(live ? Color.blue : Color.faint).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }; Text(s).foregroundStyle(live ? Color.ink : Color.mute) } }
    private var bar: some View {
        HStack(spacing: 10) {
            if job.state == "working" || job.state == "waiting" { Button("Stop") { run { if await mac.act(item.key, "stop") { mac.say("Stopping it.") } } }.buttonStyle(Main(strong: false)) }
            else if job.state == "kept" { if job.lands == "local" { Button("Take it back out") { run { if await mac.act(item.key, "undo") { mac.say(desk ? "It's waiting for you again." : "It's back out of \(job.branch).") } } }.buttonStyle(Main(strong: false)) } }
            else if item.group == "done" { Button("Bring back") { run { await mac.act(item.key, "undo") } }.buttonStyle(Main(strong: false)) }
            else if asking || telling { if telling { Button("Cancel") { telling = false; typing = false }.buttonStyle(Main(strong: false)) }; Button(asking ? "Send answer" : "Send it back") { tell(words) }.buttonStyle(Main()).disabled(words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            else {
                Button(job.state == "stuck" ? "Tell it what to do" : "Send back") { telling = true; typing = true }.buttonStyle(Main(strong: bad || job.files.isEmpty))
                if !job.files.isEmpty { Button(job.lands == "pr" ? "Open pull request" : bad ? "Add it anyway" : desk ? "Keep it" : "Add to \(job.branch)") { if job.lands == "pr" { sure = true } else { approve() } }.buttonStyle(Main(strong: !bad)).lineLimit(1) }
            }
        }.disabled(busy).padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func run(_ f: @escaping () async -> Void) { guard !busy else { return }; busy = true; Task { await f(); busy = false } }
    private func tell(_ s: String) { let t = s.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; run { if await mac.act(item.key, "tell", t) { words = ""; telling = false; typing = false; mac.say("Sent. The same agent is picking it up.") } } }
    private func approve() { run { if await mac.approve(item, job) { mac.finished += 1; dismiss() } } }
}
struct CheckRow: View {
    var check: Check; @State private var open = false
    private var look: (Color, String) { switch check.proof { case "ran": (.good, "Passed. Docket saw it run."); case "stale": (.dawn, "Passed, but files changed after it ran."); case "failed": (.bad, "Didn't pass."); default: (.faint, "The agent says so. Docket didn't see it.") } }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(alignment: .firstTextBaseline, spacing: 11) {
                    Circle().fill(check.proof == "said" ? .clear : look.0).stroke(look.0, lineWidth: 1.6).frame(width: 9, height: 9).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                    VStack(alignment: .leading, spacing: 3) { Text(check.what).font(.ui(16.5, "Medium")).foregroundStyle(Color.ink); Text(look.1).font(.ui(15)).foregroundStyle(Color.mute) }; Spacer(minLength: 0)
                }.multilineTextAlignment(.leading).contentShape(.rect)
            }.buttonStyle(.plain)
            if open { Text(check.command.isEmpty ? "It didn't run a command for this." : check.command + "\n\n" + (check.output ?? "No output.")).font(.code(12.5)).foregroundStyle(Color.ink).textSelection(.enabled).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color.panel, in: .rect(cornerRadius: 10)) }
        }.padding(.vertical, 11).overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }
}
struct FileRow: View {
    var file: Change
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) { Text(file.path).font(.code(13.5)).foregroundStyle(Color.ink).multilineTextAlignment(.leading); Spacer(minLength: 8); if file.how != "changed" { Text(file.how == "new" ? "New" : "Deleted").foregroundStyle(Color.mute) }; Text("+\(file.add)").foregroundStyle(Color.good); Text("−\(file.del)").foregroundStyle(Color.bad); Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.faint) }
            .font(.ui(14.5)).monospacedDigit().padding(.vertical, 13).contentShape(.rect).overlay(alignment: .bottom) { Color.line.frame(height: 1) }.accessibilityElement(children: .combine)
    }
}
struct DiffView: View {
    @Bindable var mac: Mac; var key: String; var tree: String; var file: Change; var desk = false; @State private var lines: [String]?; @Environment(\.dismiss) private var dismiss
    /// Something Claude wrote for you reads as a page. Code reads as a change.
    private var doc: Bool { desk && file.how == "new" && ["md", "txt"].contains((file.path as NSString).pathExtension.lowercased()) }
    var body: some View {
        NavigationStack {
            Group {
                if let lines { if doc { ScrollView { Prose(text: lines.filter { !$0.hasPrefix("@@") }.map { $0.hasPrefix("+") ? String($0.dropFirst()) : $0 }.joined(separator: "\n")).padding(20) } } else { ScrollView([.vertical, .horizontal]) { LazyVStack(alignment: .leading, spacing: 0) { ForEach(Array(lines.enumerated()), id: \.offset) { _, l in Text(l.isEmpty ? " " : l).fixedSize().foregroundStyle(l.hasPrefix("@@") ? Color.faint : Color.ink).padding(.horizontal, 14).padding(.vertical, 2.5).frame(minWidth: 700, alignment: .leading).background(l.hasPrefix("+") ? Color.good.opacity(0.16) : l.hasPrefix("-") ? Color.bad.opacity(0.16) : .clear) } }.font(.code(13)).padding(.vertical, 10).textSelection(.enabled) } } }
                else { ProgressView().tint(Color.mute).frame(maxWidth: .infinity, maxHeight: .infinity) }
            }.background(Color.bg.ignoresSafeArea()).navigationTitle(file.path.components(separatedBy: "/").last ?? file.path).navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } }
        }.tint(Color.blue).task { if let d = await mac.diff(key) { lines = (d.first { $0.path == file.path }?.text ?? "There's nothing to show for this file.").components(separatedBy: "\n") } else { dismiss() } }
    }
}
