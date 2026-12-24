import AppKit
import UserNotifications

/// What changed since the last look, worked out on its own so it can be tested without a banner in sight.
struct Watcher {
    private var known: [String: String]?
    /// New things that need you. The first look only takes stock: nobody wants a burst of old news at launch.
    mutating func news(_ items: [Item], every: Bool) -> [Item] {
        let need = items.filter { $0.group == "need" && ["task", "session", "goal", "day"].contains($0.kind) }, was = known
        known = Dictionary(need.map { ($0.key, Self.mark($0)) }) { a, _ in a }; guard let was else { return [] }
        return need.filter { (every || $0.job != nil || $0.due != nil || $0.kind == "goal" || $0.kind == "day") && was[$0.key] != Self.mark($0) }
    }
    private static func mark(_ i: Item) -> String { "\(i.job?.state ?? "")|\(i.ask ?? "")|\(Int(i.at))" }
}
@MainActor final class Notify: NSObject, UNUserNotificationCenterDelegate {
    private var watch = Watcher(); private let feed: Feed; var open: (String) -> Void = { _ in }; var onScreen: () -> Bool = { false }; private(set) var blocked = false
    init(_ f: Feed) { feed = f; super.init(); center.delegate = self }
    private var center: UNUserNotificationCenter { .current() }
    static var on: Bool { get { UserDefaults.standard.object(forKey: "notify") as? Bool ?? true } set { UserDefaults.standard.set(newValue, forKey: "notify") } }
    static var every: Bool { get { UserDefaults.standard.bool(forKey: "every") } set { UserDefaults.standard.set(newValue, forKey: "every") } }
    func ask() async { _ = try? await center.requestAuthorization(options: [.alert, .sound]); await check() }
    func check() async { blocked = await center.notificationSettings().authorizationStatus == .denied }

    func look(_ s: ListState) {
        let new = watch.news(s.items, every: Self.every), gone = Set(s.group("need").map(\.key))
        center.getDeliveredNotifications { [center = UNUserNotificationCenter.current()] all in center.removeDeliveredNotifications(withIdentifiers: all.map(\.request.identifier).filter { !gone.contains($0) }) }
        guard Self.on, !new.isEmpty else { return }; Task { for i in new { await post(i) } }
    }
    private func post(_ i: Item) async {
        let c = UNMutableNotificationContent(); c.title = i.title; c.subtitle = i.project; c.body = i.ask.flatMap { $0.isEmpty ? nil : $0 } ?? i.why; c.sound = .default; c.userInfo = ["key": i.key, "options": i.job?.options ?? [], "due": i.due ?? 0]
        // A question can be answered right in the banner. Approving can't: you should see the work first.
        if i.job?.state == "question" {
            let id = "ask:" + i.key, acts: [UNNotificationAction] = (i.job?.options ?? []).prefix(3).enumerated().map { UNNotificationAction(identifier: "pick:\($0)", title: $1) } + [UNTextInputNotificationAction(identifier: "say", title: "Answer…", textInputButtonTitle: "Send", textInputPlaceholder: "Your answer")]
            var all = await center.notificationCategories().filter { $0.identifier != id }; all.insert(UNNotificationCategory(identifier: id, actions: acts, intentIdentifiers: [])); center.setNotificationCategories(all); c.categoryIdentifier = id
        }
        // A reminder can be ticked off or moved without opening anything.
        else if i.dueNow, i.due != nil {
            let id = i.number == nil ? "due" : "number", first = i.number == nil ? UNNotificationAction(identifier: "done", title: "Done") : UNTextInputNotificationAction(identifier: "number", title: "Enter it", textInputButtonTitle: "Save", textInputPlaceholder: "The number now")
            var all = await center.notificationCategories().filter { $0.identifier != id }; all.insert(UNNotificationCategory(identifier: id, actions: [first, UNNotificationAction(identifier: "hour", title: "In an hour"), UNNotificationAction(identifier: "tomorrow", title: "Tomorrow")], intentIdentifiers: [])); center.setNotificationCategories(all); c.categoryIdentifier = id
        }
        try? await center.add(UNNotificationRequest(identifier: i.key, content: c, trigger: nil))
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { await MainActor.run { onScreen() } ? [] : [.banner, .list, .sound] }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let u = r.notification.request.content.userInfo, key = u["key"] as? String ?? "", options = u["options"] as? [String] ?? [], due = u["due"] as? Double ?? 0, act = r.actionIdentifier, typed = (r as? UNTextInputNotificationResponse)?.userText
        await MainActor.run { if let b = Self.reminder(act, key, due, typed) { Task { if await feed.send("api/act", b).wrong != nil { open(key) } } } else if let a = Self.answer(act, options, typed) { Task { if let bad = await feed.send("api/act", ["key": key, "action": "tell", "value": a]).wrong { _ = bad; open(key) } } } else if act == UNNotificationDefaultActionIdentifier { open(key) } }
    }
    /// What a button on a reminder asks of the list. `seen` keeps a late tap from finishing tomorrow's round too.
    nonisolated static func reminder(_ act: String, _ key: String, _ due: Double, _ typed: String?, now: Date = .now) -> [String: Any]? {
        switch act {
        case "done": return ["key": key, "action": "done", "value": "", "seen": due]
        case "number": let t = (typed ?? "").trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : ["key": key, "action": "done", "value": t, "seen": due]
        case "hour": return ["key": key, "action": "when", "value": "@\(Int(now.timeIntervalSince1970 * 1000) + 3_600_000)"]
        case "tomorrow": let c = Calendar.current, d = c.date(bySettingHour: 9, minute: 0, second: 0, of: c.date(byAdding: .day, value: 1, to: now)!)!; return ["key": key, "action": "when", "value": "@\(Int(d.timeIntervalSince1970 * 1000))"]
        default: return nil
        }
    }
    nonisolated static func answer(_ act: String, _ options: [String], _ typed: String?) -> String? {
        if act == "say" { let t = (typed ?? "").trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : t }
        guard act.hasPrefix("pick:"), let n = Int(act.dropFirst(5)), options.indices.contains(n) else { return nil }; return options[n]
    }
}
