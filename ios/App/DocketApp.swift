import SwiftUI
@main struct DocketApp: App {
    @State private var mac: Mac; private let bell: Bell
    init() { let m = Mac.shared; _mac = State(initialValue: m); bell = Bell(m) }
    var body: some Scene { WindowGroup { Group { if mac.connected { RootView(mac: mac) } else { ConnectView(mac: mac) } }.animation(.snappy, value: mac.connected).modifier(Snug()).onAppear { (Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .auto).use() } } }
}
