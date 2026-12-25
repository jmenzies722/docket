import AppIntents
import UserNotifications

/// Reminders ring from the iPhone itself, so they come even when your Mac is asleep or far away.
struct Chime: Equatable { var key: String; var title: String; var body: String; var at: Double; var number: Bool; var id: String { "\(key)|\(Int(at))" } }
@MainActor final class Bell: NSObject, UNUserNotificationCenterDelegate {
    private let mac: Mac; private var set: [Chime]?; private var held = ""; private var center: UNUserNotificationCenter { .current() }
    /// Tests answer reminders without a real notification centre behind them.
    init(_ m: Mac, live: Bool = true) {
        mac = m; super.init(); guard live else { return }; center.delegate = self; m.arrived = { [weak self] s in Task { await self?.plan(s) } }
        let b = { UNNotificationAction(identifier: $0, title: $1, options: .authenticationRequired) }, later = [b("hour", "In an hour"), b("tomorrow", "Tomorrow")]
        center.setNotificationCategories([UNNotificationCategory(identifier: "due", actions: [b("done", "Done")] + later, intentIdentifiers: []), UNNotificationCategory(identifier: "number", actions: [UNTextInputNotificationAction(identifier: "number", title: "Enter it", options: .authenticationRequired, textInputButtonTitle: "Save", textInputPlaceholder: "The number now")] + later, intentIdentifiers: []), UNNotificationCategory(identifier: "day", actions: [], intentIdentifiers: [])])
        if let s = m.state { Task { await plan(s) } }
    }
    /// What should ring, soonest first. iOS keeps 64 at most, so repeating ones get their next few rounds and the rest follow as you use the app.
    static func rings(_ s: ListState, now: Double) -> [Chime] {
        var out: [Chime] = []
        for i in s.items where i.isOpen { guard let due = i.due else { continue }
            let say = i.number != nil ? "Type the number, even if it hasn't moved." : i.goal.map { "For \($0.title)" } ?? "", ring = { Chime(key: i.key, title: i.title, body: $1, at: $0, number: i.number != nil) }
            if due > now { out.append(ring(due, say)); if let e = i.every { var at = due; for _ in 1..<(e == "month" ? 3 : e == "week" ? 4 : 7) { guard let n = Reader.next(at, e, now: at) else { break }; at = n; out.append(ring(at, say)) } } }
            else { let days = ((now - due) / 86_400_000).rounded(.down) + 1; out.append(ring(due + days * 86_400_000, "Did you do it?")) }
        }
        // The evening check-in, tonight and the next few nights, so it still asks when you haven't opened Docket.
        if let l = s.loop, l.at > 0 { for n in 0..<6 { let at = (Calendar.current.date(byAdding: .day, value: n, to: Date(timeIntervalSince1970: l.at / 1000)) ?? .now).timeIntervalSince1970 * 1000; if at > now, n > 0 || (!l.closed && !l.picks.isEmpty) { out.append(Chime(key: "day:close", title: "How did today go?", body: "One minute: say what you did, and see what moved.", at: at, number: false)) } } }
        return Array(out.sorted { $0.at < $1.at }.prefix(60))
    }
    /// Rings nobody needs any more. One whose moment has just come is left alone, so a list update at that very second can't silence it.
    static func stale(_ have: Set<String>, _ want: Set<String>, _ due: Set<String>, _ now: Double) -> [String] {
        have.filter { id in let p = id.split(separator: "|"); return !want.contains(id) && !(p.count == 2 && due.contains(String(p[0])) && abs(now - (Double(p[1]) ?? 0)) < 120_000) }
    }
    func plan(_ s: ListState) async {
        let now = Mac.now, want = Self.rings(s, now: now), due = Set(s.items.filter(\.dueNow).map(\.key) + (s.loop?.open == true ? ["day:close"] : [])), now1 = "\(due.sorted()) \(s.group("need").count)"; guard want != set || now1 != held else { return }; set = want; held = now1
        if !want.isEmpty { _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge]) }
        let have = Set(await center.pendingNotificationRequests().map(\.identifier)), ids = Set(want.map(\.id)); center.removePendingNotificationRequests(withIdentifiers: Self.stale(have, ids, due, now))
        center.removeDeliveredNotifications(withIdentifiers: await center.deliveredNotifications().map(\.request.identifier).filter { !due.contains(String($0.prefix { $0 != "|" })) })
        for r in want where !have.contains(r.id) || r.at < now + 86_400_000 {
            let c = UNMutableNotificationContent(); c.title = r.title; c.body = r.body; c.sound = .default; c.categoryIdentifier = r.key == "day:close" ? "day" : r.number ? "number" : "due"; c.userInfo = ["key": r.key, "at": r.at]; c.interruptionLevel = .active
            try? await center.add(UNNotificationRequest(identifier: r.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: r.at / 1000)), repeats: false)))
        }
        try? await center.setBadgeCount(s.group("need").count)
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    /// iOS wants to hear "finished" on the main thread, and closes the app if it doesn't. The async form of this call says it from wherever it likes.
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let u = r.notification.request.content.userInfo, key = u["key"] as? String ?? "", at = u["at"] as? Double, typed = (r as? UNTextInputNotificationResponse)?.userText ?? "", act = r.actionIdentifier; nonisolated(unsafe) let finished = done
        Task { @MainActor in await answer(act, key, at, typed); finished() }
    }
    func answer(_ act: String, _ key: String, _ at: Double?, _ typed: String = "") async {
        switch act {
        case "done": if await mac.finish(key, seen: at) { mac.finished += 1 }
        case "number": _ = await mac.finish(key, value: typed.trimmingCharacters(in: .whitespacesAndNewlines), seen: at)
        case "hour": await mac.remind(key, at: .now.addingTimeInterval(3600))
        case "tomorrow": await mac.remind(key, at: Soon.tomorrow.date())
        case UNNotificationDefaultActionIdentifier: mac.opened = key
        default: break
        }
    }
}
/// The times you'd pick most.
enum Soon: String, CaseIterable {
    case hour = "In an hour", tonight = "Tonight", tomorrow = "Tomorrow", week = "Next week"
    func date(_ now: Date = .now, _ c: Calendar = .current) -> Date {
        switch self {
        case .hour: return now.addingTimeInterval(3600)
        case .tonight: let t = c.date(bySettingHour: 19, minute: 0, second: 0, of: now)!; return t > now ? t : now.addingTimeInterval(3600)
        case .tomorrow: return c.date(bySettingHour: 9, minute: 0, second: 0, of: c.date(byAdding: .day, value: 1, to: now)!)!
        case .week: return c.nextDate(after: c.startOfDay(for: c.date(byAdding: .day, value: 1, to: now)!).addingTimeInterval(-1), matching: DateComponents(hour: 9, weekday: 2), matchingPolicy: .nextTime)!
        }
    }
}
/// "Add to Docket", for Siri, Shortcuts and the Action button.
struct AddTask: AppIntent {
    static let title: LocalizedStringResource = "Add a task"; static let description = IntentDescription("Puts something on your Docket list. Say when, and it reminds you.")
    @Parameter(title: "Task", requestValueDialog: "What needs doing?") var text: String
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog { let ok = await Mac.shared.add(text); return .result(dialog: ok ? "Added." : "That didn't work. Open Docket and try again.") }
}
struct Phrases: AppShortcutsProvider { static var appShortcuts: [AppShortcut] { AppShortcut(intent: AddTask(), phrases: ["Add to \(.applicationName)", "Add a task to \(.applicationName)", "Remind me with \(.applicationName)"], shortTitle: "Add a task", systemImageName: "plus") } }
