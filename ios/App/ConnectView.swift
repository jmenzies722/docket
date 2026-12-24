import AppIntents
import SwiftUI

struct ConnectView: View {
    @Bindable var mac: Mac; @State private var address = ""; @State private var code = ""; @State private var wrong: String?; @State private var busy = false; @FocusState private var at: Int?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Connect your Mac").font(.ui(33, "Medium", .largeTitle)).tracking(-0.7).foregroundStyle(Color.ink).padding(.top, 60).accessibilityAddTraits(.isHeader)
                Text("In Docket on your Mac, open Settings and press Set up next to iPhone. Then type what it shows here.").foregroundStyle(Color.mute).padding(.bottom, 10)
                field("Address") { TextField("your-mac.local:4401", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).focused($at, equals: 0).submitLabel(.next).onSubmit { at = 1 } }
                field("Code") { TextField("6 digits", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).focused($at, equals: 1).onChange(of: code) { _, v in code = String(v.filter(\.isNumber).prefix(6)) } }
                if let wrong { Text(wrong).foregroundStyle(Color.dawn) }
                Button(busy ? "Connecting…" : "Connect") { busy = true; wrong = nil; Task { do { try await mac.pair(address, code: code, name: UIDevice.current.name) } catch { wrong = error.localizedDescription }; busy = false } }.buttonStyle(Main()).disabled(busy || address.isEmpty || code.count < 6).padding(.top, 8)
                if !Mac.near.isEmpty { Button("Use this Mac") { mac.reset() }.buttonStyle(Main(strong: false)) }
            }.font(.ui(16.5)).padding(.horizontal, 22)
        }.background(Air()).scrollDismissesKeyboard(.interactively)
    }
    private func field(_ n: String, @ViewBuilder _ f: () -> some View) -> some View { VStack(alignment: .leading, spacing: 6) { Text(n).font(.ui(15, "Medium")).foregroundStyle(Color.mute); f().font(.ui(18)).foregroundStyle(Color.ink).padding(.horizontal, 15).frame(minHeight: 52).background(Color.panel, in: .rect(cornerRadius: 13)).overlay { RoundedRectangle(cornerRadius: 13).stroke(Color.line) } }.accessibilityElement(children: .contain) }
}
struct SettingsView: View {
    @Bindable var mac: Mac; @Environment(\.dismiss) private var dismiss; @AppStorage("look") private var look = Look.auto
    var body: some View {
        NavigationStack {
            List {
                Section("Look") { Picker("Look", selection: $look) { ForEach(Look.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).listRowInsets(.init()).listRowBackground(Color.clear).onChange(of: look) { _, l in l.use() } }
                Section("Your Mac") { LabeledContent("Address", value: mac.address); LabeledContent("Status", value: mac.trouble == nil ? "Connected" : "Can't reach it"); if mac.waiting > 0 { LabeledContent("Waiting to send", value: "\(mac.waiting)") } }
                Section { ForEach((mac.state?.sources ?? [:]).sorted { $0.key < $1.key }, id: \.key) { k, v in VStack(alignment: .leading, spacing: 3) { LabeledContent(k, value: v.ok ? "Live" : "Off"); if !v.note.isEmpty { Text(v.note).foregroundStyle(Color.mute).font(.ui(14.5)) } } } } header: { Text("Connected on your Mac") } footer: { Text("Your list lives on your Mac, and goes between the two over an encrypted connection. Away from it, this iPhone keeps the last list, still reminds you, and sends what you did when the two meet again.") }
                Section { ShortcutsLink() } footer: { Text("Say “Add to Docket” to Siri, or put it on the Action button.") }
                Section { Button("Disconnect this iPhone", role: .destructive) { mac.leave(); dismiss() } }
            }.font(.subheadline).environment(\.defaultMinListRowHeight, 40).listSectionSpacing(.compact).navigationTitle("Settings").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } }
        }.tint(Color.blue)
    }
}
