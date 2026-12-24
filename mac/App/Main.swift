import AppKit

@main @MainActor final class Main: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let me = Main(); static func main() { NSApplication.shared.delegate = me; NSApplication.shared.run() }
    private let engine = Engine(); private lazy var feed = Feed(engine); private lazy var notify = Notify(feed); private lazy var diary = Diary(feed); private lazy var list = ListWindow(feed, notify, diary); private lazy var box = Box(feed); private var bar: NSStatusItem!

    func applicationDidFinishLaunching(_ n: Notification) {
        // Two copies would fight over one list, so the newer one hands over to the one that's already open.
        if let other = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").first(where: { $0 != .current }), ProcessInfo.processInfo.environment["DOCKET_PORT"] == nil { other.activate(); return NSApp.terminate(nil) }
        menus(); bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength); bar.button?.image = Self.mark; bar.button?.imagePosition = .imageLeading; bar.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium); let m = NSMenu(); m.delegate = self; bar.menu = m
        let open: (String) -> Void = { [weak self] in self?.list.show($0) }; notify.open = open; box.open = open; notify.onScreen = { [weak self] in self?.list.showing ?? false }; list.shortcut = { [weak self] in self?.listen($0) }; listen(UserDefaults.standard.integer(forKey: "shortcut"))
        engine.changed = { [weak self] in self?.count() }; feed.arrived = { [weak self] s in self?.count(); self?.notify.look(s); self?.diary.heard(s) }; diary.start(); feed.start(); let login = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        Task { if !login, !box.showing { list.show() }; if Notify.on { await notify.ask() } }
    }
    private func listen(_ n: Int) { Hotkey.use(n) { [weak self] in self?.box.toggle() } }
    private func count() { let n = feed.need.count; bar.button?.title = engine.problem != .none ? " !" : n > 0 ? " \(n)" : ""; bar.button?.setAccessibilityLabel(engine.problem != .none ? "Docket has a problem" : "Docket, \(Words.need(n))") }
    /// docket://add opens the box and docket://list the list, for Raycast, Shortcuts and the like. A link can open them, never fill them in.
    func application(_ a: NSApplication, open urls: [URL]) { for u in urls { u.host() == "add" ? box.show() : list.show() } }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool { list.show(); return false }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        let n = feed.state?.items.filter { $0.job?.state == "working" }.count ?? 0; guard engine.mine, n > 0 else { return .terminateNow }
        let q = NSAlert(); q.messageText = n == 1 ? "An agent is still working" : "\(n) agents are still working"; q.informativeText = "Quitting stops \(n == 1 ? "it" : "them"). You can tell \(n == 1 ? "it" : "each one") to carry on next time."; q.addButton(withTitle: "Keep Working"); q.addButton(withTitle: "Quit"); NSApp.activate(); return q.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
    func applicationWillTerminate(_ n: Notification) { engine.stop() }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems(); let need = feed.need
        switch engine.problem {
        case .none: m.addItem(.sectionHeader(title: feed.state == nil ? "Starting…" : Words.need(need.count)))
        case .noNode: m.addItem(.sectionHeader(title: "Docket needs Node 24 or newer")); add(m, "Try Again", #selector(again))
        case .taken: m.addItem(.sectionHeader(title: "Something else is using port \(Engine.port)")); add(m, "Try Again", #selector(again))
        case .keepsStopping: m.addItem(.sectionHeader(title: "Docket keeps stopping")); add(m, "Try Again", #selector(again)); add(m, "Show the Log", #selector(log))
        }
        for i in need.prefix(8) { let x = add(m, i.title.count > 52 ? i.title.prefix(51) + "…" : i.title, #selector(pick)); x.representedObject = i.key; x.subtitle = [i.why, i.project].filter { !$0.isEmpty }.joined(separator: ", ") }
        if need.count > 8 { add(m, "\(need.count - 8) More…", #selector(show)) }; let w = feed.state?.group("work").count ?? 0; if w > 0 { m.addItem(.sectionHeader(title: Words.working(w))) }
        m.addItem(.separator()); let n = UserDefaults.standard.integer(forKey: "shortcut"), a = add(m, "Add Something…", #selector(quick)); if Hotkey.choices.indices.contains(n), Hotkey.choices[n].key >= 0 { a.badge = NSMenuItemBadge(string: Hotkey.choices[n].name) }
        add(m, "Open Docket", #selector(show)); add(m, "Settings…", #selector(settings)); m.addItem(.separator()); add(m, "Quit Docket", #selector(NSApplication.terminate), on: NSApp)
    }
    @discardableResult private func add(_ m: NSMenu, _ t: String, _ s: Selector, _ k: String = "", on: AnyObject? = nil) -> NSMenuItem { let i = NSMenuItem(title: t, action: s, keyEquivalent: k); i.target = on ?? self; m.addItem(i); return i }
    @objc private func pick(_ i: NSMenuItem) { list.show(i.representedObject as? String) }
    @objc private func show() { list.show() }
    @objc private func quick() { box.show() }
    @objc private func settings() { list.show(then: "document.querySelector('#set').open || document.querySelector('#setb').click()") }
    @objc private func again() { engine.retry() }
    @objc private func log() { NSWorkspace.shared.open(URL.libraryDirectory.appending(path: "Logs/Docket/docket.log")) }
    private func menus() {
        let all = NSMenu(); func sub(_ t: String, _ f: (NSMenu) -> Void) { let i = NSMenuItem(), m = NSMenu(title: t); f(m); i.submenu = m; all.addItem(i) }; func std(_ m: NSMenu, _ t: String, _ s: Selector, _ k: String, _ f: NSEvent.ModifierFlags = .command) { let i = NSMenuItem(title: t, action: s, keyEquivalent: k); i.keyEquivalentModifierMask = f; m.addItem(i) }
        sub("Docket") { m in std(m, "About Docket", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""); m.addItem(.separator()); add(m, "Settings…", #selector(settings), ","); m.addItem(.separator()); std(m, "Hide Docket", #selector(NSApplication.hide), "h"); std(m, "Quit Docket", #selector(NSApplication.terminate), "q") }
        sub("Edit") { m in std(m, "Undo", Selector(("undo:")), "z"); std(m, "Redo", Selector(("redo:")), "z", [.command, .shift]); m.addItem(.separator()); std(m, "Cut", #selector(NSText.cut), "x"); std(m, "Copy", #selector(NSText.copy(_:)), "c"); std(m, "Paste", #selector(NSText.paste), "v"); std(m, "Select All", #selector(NSText.selectAll), "a") }
        sub("Window") { m in std(m, "Close", #selector(NSWindow.performClose), "w"); std(m, "Minimize", #selector(NSWindow.performMiniaturize), "m"); std(m, "Enter Full Screen", #selector(NSWindow.toggleFullScreen), "f", [.command, .control]); add(m, "Docket", #selector(show), "0"); NSApp.windowsMenu = m }; NSApp.mainMenu = all
    }
    /// The horizon and the sun, small enough for the menu bar.
    static let mark: NSImage = { let i = NSImage(size: .init(width: 17, height: 14), flipped: false) { _ in NSColor.black.setStroke(); let l = NSBezierPath(); l.lineWidth = 1.6; l.lineCapStyle = .round; l.move(to: .init(x: 1.5, y: 3.5)); l.line(to: .init(x: 15.5, y: 3.5)); l.stroke(); let a = NSBezierPath(); a.lineWidth = 1.6; a.lineCapStyle = .round; a.appendArc(withCenter: .init(x: 8.5, y: 6.6), radius: 4.2, startAngle: 0, endAngle: 180); a.stroke(); return true }; i.isTemplate = true; return i }()
}
