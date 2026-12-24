import AppKit
import ServiceManagement
import WebKit

/// The list in a real Mac window: the same page as in the browser, filling the whole window.
@MainActor final class ListWindow: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply {
    private var window: NSWindow?, web: WKWebView?; private let feed: Feed; private let notify: Notify; private let diary: Diary; var shortcut: (Int) -> Void = { _ in }
    init(_ f: Feed, _ n: Notify, _ d: Diary) { feed = f; notify = n; diary = d }
    var showing: Bool { window?.isVisible == true && window?.isMiniaturized == false && NSApp.isActive }

    func show(_ key: String? = nil, then js: String? = nil) {
        let at = key.flatMap { k in URL(string: Engine.home.absoluteString + "#" + (k.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")) } ?? Engine.home
        if let web, window?.isVisible == true { if key != nil { web.load(URLRequest(url: at)) } } else { build(); web?.load(URLRequest(url: at)) }
        NSApp.setActivationPolicy(.regular); window?.makeKeyAndOrderFront(nil); NSApp.activate(); if let js { later(js) }
    }
    /// Run something on the page once it has loaded.
    private func later(_ js: String) { Task { for _ in 0..<40 { if web?.isLoading == false, (try? await web?.evaluateJavaScript("!!document.querySelector('#nav button')")) as? Bool == true { _ = try? await web?.evaluateJavaScript(js + ";0"); return }; try? await Task.sleep(for: .milliseconds(100)) } } }
    private func build() {
        let c = WKWebViewConfiguration(); c.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "docket"); let v = WKWebView(frame: .zero, configuration: c); v.navigationDelegate = self; v.uiDelegate = self; v.setValue(false, forKey: "drawsBackground"); v.allowsMagnification = true; web = v
        #if DEBUG
        v.setValue(false, forKey: "windowOcclusionDetectionEnabled") // so a test build can be pictured from behind other windows
        #endif
        let w = window ?? { let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 1160, height: 740), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true); w.title = "Docket"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; let t = NSToolbar(); t.displayMode = .iconOnly; w.toolbar = t; w.toolbarStyle = .unified; w.isReleasedWhenClosed = false; w.minSize = .init(width: 760, height: 460); w.delegate = self; w.center(); w.setFrameAutosaveName("list"); w.backgroundColor = NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(red: 0.067, green: 0.071, blue: 0.098, alpha: 1) : .white }; window = w; return w }()
        let page = NSView(); v.frame = page.bounds; v.autoresizingMask = [.width, .height]; page.addSubview(v)
        // The page fills the whole window, so give the mouse somewhere to hold it: the top of the sidebar, and a thin strip above the page. The sizes are the page's (.side and .det in app.css).
        let side = Handle(), top = Handle(); for h in [side, top] { h.translatesAutoresizingMaskIntoConstraints = false; page.addSubview(h); h.topAnchor.constraint(equalTo: page.topAnchor).isActive = true }
        NSLayoutConstraint.activate([side.leadingAnchor.constraint(equalTo: page.leadingAnchor), side.widthAnchor.constraint(equalToConstant: 232), side.heightAnchor.constraint(equalToConstant: 46), top.leadingAnchor.constraint(equalTo: side.trailingAnchor), top.trailingAnchor.constraint(equalTo: page.trailingAnchor), top.heightAnchor.constraint(equalToConstant: 26)]); w.contentView = page
    }
    /// Closing puts Docket back in the menu bar and lets the page go, so it stops checking for changes every few seconds.
    func windowWillClose(_ n: Notification) { web?.configuration.userContentController.removeAllScriptMessageHandlers(); web?.stopLoading(); web = nil; window?.contentView = NSView(); NSApp.setActivationPolicy(.accessory) }

    func webView(_ v: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy { guard let u = a.request.url else { return .cancel }; if a.targetFrame == nil { return .allow }; return u.host() == "localhost" && u.port == Engine.port ? .allow : .cancel }
    func webView(_ v: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? { if let u = a.request.url, u.scheme == "https" { NSWorkspace.shared.open(u) }; return nil }
    func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { Task { try? await Task.sleep(for: .seconds(1)); if web === v { v.load(URLRequest(url: Engine.home)) } } }
    func webViewWebContentProcessDidTerminate(_ v: WKWebView) { v.reload() }

    /// The few things the page can't do by itself. Only Docket's own page, in its main frame, is listened to.
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) async -> (Any?, String?) {
        let o = m.frameInfo.securityOrigin; guard m.frameInfo.isMainFrame, o.host == "localhost", o.port == Engine.port, let b = m.body as? [String: Any] else { return (nil, "Not allowed") }
        if let t = b["copy"] as? String { NSPasteboard.general.clearContents(); return (NSPasteboard.general.setString(t, forType: .string), nil) }
        if b["tap"] != nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now); return (nil, nil) }
        if let n = b["shortcut"] as? Int { UserDefaults.standard.set(n, forKey: "shortcut"); shortcut(n) }
        if let on = b["every"] as? Bool { Notify.every = on }; if let on = b["notify"] as? Bool { Notify.on = on; if on { await notify.ask(); if notify.blocked { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!) } } }
        if let on = b["login"] as? Bool { do { if on { try SMAppService.mainApp.register() } else { try await SMAppService.mainApp.unregister() } } catch { NSLog("Docket: login item: \(error)") } }
        if let on = b["calendar"] as? Bool { await diary.turn(on) }; if let id = b["book"] as? String { diary.pick(id, b["on"] as? Bool ?? false) }; if let id = b["into"] as? String { diary.use(id) }
        await notify.check(); let s = SMAppService.mainApp.status
        return (["shortcuts": Hotkey.choices.map(\.name), "shortcut": UserDefaults.standard.integer(forKey: "shortcut"), "taken": Hotkey.taken, "notify": Notify.on, "every": Notify.every, "blocked": notify.blocked, "login": s == .enabled || s == .requiresApproval, "calendar": diary.info], nil)
    }
}
final class Handle: NSView { override var mouseDownCanMoveWindow: Bool { true }; override func mouseDown(with e: NSEvent) { if e.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: e) } } }
