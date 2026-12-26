import AppKit
import CryptoKit

/// Looks at this app's GitHub releases once a day. Nothing about this Mac is sent.
@MainActor
final class Updater {
    static let shared = Updater()
    private var busy = false
    private var timer: Timer?

    struct Release: Decodable {
        struct Asset: Decodable { var name: String; var browser_download_url: URL; var digest: String? }
        var tag_name: String
        var assets: [Asset]
        var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }
    }
    enum Problem: Error { case notFound, damaged, notAllowed }

    func start() {
        guard !Demo.on else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { MainActor.assumeIsolated { Updater.shared.check() } }
        let t = Timer(timeInterval: 86_400, repeats: true) { _ in MainActor.assumeIsolated { Updater.shared.check() } }
        t.tolerance = 3600
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Quiet unless the person asked.
    func check(asked: Bool = false) {
        guard asked || Prefs.shared.updates, !busy, !AppInfo.repo.isEmpty, !Demo.on, Bundle.main.bundlePath.hasSuffix(".app") else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let release = try await latest()
                guard Self.isNewer(release.version, than: AppInfo.version) else {
                    if asked { say("Up to date", "\(AppInfo.name) \(AppInfo.version)", "checkmark") }
                    return
                }
                if asked { say("Updating", "Version \(release.version)", "arrow.down") }
                let app = try await download(release)
                // Never while the island is in use.
                while IslandState.shared.mode == .page { try await Task.sleep(for: .seconds(2)) }
                try install(app)
            } catch {
                NSLog("Update: \(error)")
                if asked { say("Couldn't update", "Try again later", "exclamationmark") }
            }
        }
    }

    private func say(_ title: String, _ detail: String, _ symbol: String) { IslandState.shared.show(IslandAlert(title: title, detail: detail, symbol: symbol)) }

    nonisolated static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

    private func latest() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(AppInfo.repo)/releases/latest")!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.notFound }
        return try JSONDecoder().decode(Release.self, from: data)
    }

    private func download(_ release: Release) async throws -> URL {
        guard let asset = release.assets.first(where: { $0.name == "\(AppInfo.name).zip" }), asset.browser_download_url.scheme == "https" else { throw Problem.notFound }
        let (zip, response) = try await URLSession.shared.download(from: asset.browser_download_url)
        defer { try? FileManager.default.removeItem(at: zip) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.notFound }
        let sum = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        guard asset.digest == nil || asset.digest == "sha256:" + sum else { throw Problem.damaged }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = folder.appendingPathComponent("\(AppInfo.name).app")
        guard await Self.run("/usr/bin/ditto", ["-xk", zip.path, folder.path]), await Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]),
              let new = Bundle(url: app), new.bundleIdentifier == Bundle.main.bundleIdentifier, new.infoDictionary?["CFBundleShortVersionString"] as? String == release.version else { throw Problem.damaged }
        return app
    }

    private func install(_ app: URL) throws {
        let here = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: here.deletingLastPathComponent().path) else { throw Problem.notAllowed }
        _ = try FileManager.default.replaceItemAt(here, withItemAt: app)
        // Opens the new copy once this one has quit.
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open \"$2\"", "sh", "\(ProcessInfo.processInfo.processIdentifier)", here.path]
        try p.run()
        NSApp.terminate(nil)
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) async -> Bool {
        await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = arguments
            guard (try? p.run()) != nil else { return false }
            p.waitUntilExit()
            return p.terminationStatus == 0
        }.value
    }
}
