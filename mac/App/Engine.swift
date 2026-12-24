import AppKit

/// Runs Docket itself (the small Node server inside this app) and keeps it running. If one is already up, it uses that one.
@MainActor final class Engine {
    static let port = Int(ProcessInfo.processInfo.environment["DOCKET_PORT"] ?? "") ?? 4400
    static let home = URL(string: "http://localhost:\(port)/")!
    enum Problem: Equatable { case none, noNode, taken, keepsStopping }
    private(set) var problem = Problem.none; var changed: () -> Void = {}
    private var running: Process?, input: Pipe?, falls = 0, path: String?
    var mine: Bool { running != nil }

    /// Something answering on the port isn't enough: it has to say it's Docket.
    static func answers() async -> Bool? {
        var r = URLRequest(url: home.appending(path: "api/setup")); r.timeoutInterval = 6
        do { let (d, _) = try await URLSession.shared.data(for: r); return (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["app"] as? String == "docket" }
        catch let e as URLError where e.code == .cannotConnectToHost || e.code == .networkConnectionLost { return nil } catch { return false }
    }
    func ensure() async {
        if let docket = await Self.answers() { set(docket ? .none : .taken); return }; guard running == nil else { return }
        if path == nil { path = await Self.shellPath() }
        guard let folder = Bundle.main.url(forResource: "docket", withExtension: nil), let node = Self.find("node", in: path!) else { set(.noNode); return }
        let p = Process(), i = Pipe(); p.executableURL = node; p.arguments = ["server.ts"]; p.currentDirectoryURL = folder; p.standardInput = i; p.standardOutput = FileHandle.nullDevice; p.standardError = Self.log()
        // It listens on this pipe and stops when the pipe closes, so it can never be left behind if this app crashes.
        p.environment = ProcessInfo.processInfo.environment.merging(["PATH": path!, "DOCKET_APP": "1", "DOCKET_PORT": "\(Self.port)"]) { $1 }
        let began = Date(); p.terminationHandler = { [weak self] q in Task { @MainActor in guard let self, self.running === q else { return }; self.running = nil; self.input = nil; self.falls = Date().timeIntervalSince(began) > 60 ? 0 : self.falls + 1; self.set(self.falls > 4 ? .keepsStopping : .none) } }
        do { try p.run() } catch { set(.noNode); return }; running = p; input = i
        for _ in 0..<60 { if await Self.answers() == true { set(.none); return }; if running == nil { return }; try? await Task.sleep(for: .milliseconds(150)) }
    }
    /// Wait a little longer after each quick stop, so a broken start doesn't spin.
    var pause: Duration { .seconds(min(30, pow(2, Double(falls)))) }
    func retry() { falls = 0; path = nil; set(.none) }
    func stop() { guard let p = running else { return }; running = nil; p.terminate(); p.waitUntilExit() }
    private func set(_ p: Problem) { if p != problem { problem = p; changed() } }

    nonisolated static func find(_ tool: String, in path: String) -> URL? { path.split(separator: ":").map { URL(filePath: String($0)).appending(path: tool) }.first { FileManager.default.isExecutableFile(atPath: $0.path) } }
    nonisolated static let usual = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    /// Apps opened from the Dock don't get your terminal's PATH, and agents need the same tools you have, so ask your shell for it.
    nonisolated static func shellPath() async -> String {
        await withCheckedContinuation { done in DispatchQueue.global().async {
            let p = Process(), o = Pipe(); p.executableURL = URL(filePath: ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"); p.arguments = ["-lic", "printf '\\n<<PATH:%s>>\\n' \"$PATH\""]; p.standardOutput = o; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
            DispatchQueue.global().asyncAfter(deadline: .now() + 6) { if p.isRunning { p.terminate() } }
            let said = (try? p.run()).flatMap { _ in try? o.fileHandleForReading.readToEnd() }.map { String(decoding: $0, as: UTF8.self) } ?? ""
            done.resume(returning: merge(said))
        } }
    }
    nonisolated static func merge(_ said: String) -> String {
        let got = said.firstMatch(of: /<<PATH:(.*)>>/).map { String($0.1).split(separator: ":").map(String.init) } ?? []; var seen = Set<String>(); return (got + usual).filter { $0.hasPrefix("/") && seen.insert($0).inserted }.joined(separator: ":")
    }
    private static func log() -> FileHandle {
        let d = URL.libraryDirectory.appending(path: "Logs/Docket"), f = d.appending(path: "docket.log"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); FileManager.default.createFile(atPath: f.path, contents: nil, attributes: [.posixPermissions: 0o600])
        return (try? FileHandle(forWritingTo: f)) ?? .nullDevice
    }
}
