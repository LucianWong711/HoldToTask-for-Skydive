import AppKit
import Testing
@testable import RemoteCore

/// Opt in only on a Mac with an interactive login session. The fixture has no
/// windows, audio, entitlements, remote control code, or connection to Skydive.
struct WorkspaceTests {
    private func buildFixture(in directory: URL, id: String) throws -> URL {
        let bundle = directory.appendingPathComponent("LocalFixture.app", isDirectory: true)
        let contents = bundle.appendingPathComponent("Contents")
        let bin = contents.appendingPathComponent("MacOS")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleName": "LocalFixture",
            "CFBundleExecutable": "LocalFixture", "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1", "LSUIElement": true
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let source = directory.appendingPathComponent("fixture.swift")
        try """
        import AppKit
        let app = NSApplication.shared
        let root = Bundle.main.bundleURL.deletingLastPathComponent()
        let request = root.appendingPathComponent("hide")
        let observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didHideNotification, object: app, queue: .main
        ) { _ in
            DispatchQueue.main.async {
                if app.isHidden { try? Data().write(to: root.appendingPathComponent("hidden")) }
            }
        }
        Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { timer in
            if FileManager.default.fileExists(atPath: request.path) {
                timer.invalidate()
                DispatchQueue.main.async { app.hide(nil) }
            }
        }
        // Bound lifetime even if the test process itself disappears.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { app.terminate(nil) }
        app.run()
        """.write(to: source, atomically: true, encoding: .utf8)
        let compiler = Process()
        compiler.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        compiler.arguments = ["swiftc", "-swift-version", "5", source.path,
                              "-o", bin.appendingPathComponent("LocalFixture").path]
        try compiler.run()
        compiler.waitUntilExit()
        try #require(compiler.terminationStatus == 0)
        return bundle
    }

    @MainActor
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HOLD_LOCAL_FIXTURE"] == "1",
                   "Requires explicit local fixture opt-in"))
    func localWorkspaceLifecycle() async throws {
        let files = FileManager.default
        let uuid = UUID().uuidString.lowercased()
        let id = "local.holdtotask.fixture-" + uuid
        let root = files.temporaryDirectory.appendingPathComponent(uuid, isDirectory: true)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let url = try buildFixture(in: root, id: id)
        let workspace = NSWorkspace.shared
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.addsToRecentItems = false
        config.promptsUserIfNeeded = false
        config.createsNewApplicationInstance = true
        let app = try await workspace.openApplication(at: url, configuration: config)
        try #require(app.bundleIdentifier == id)
        try #require(app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path)
        try #require(app.processIdentifier > 0)
        defer { if !app.isTerminated { _ = app.terminate() } }

        func present() -> Bool { workspace.runningApplications.contains(app) }
        func waitUntil(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(4)
            while !condition() && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(25))
            }
            try #require(condition())
        }
        try await waitUntil { app.isFinishedLaunching && present() }
        try #require(app.activationPolicy == .accessory)
        try #require(!app.isHidden)
        let instance = Instance(app.processIdentifier, try #require(app.launchDate))
        var control = Control()
        var watch = ExitWatch()
        var effects: [Effect] = []
        func sample() {
            let matches = workspace.runningApplications.filter { $0 == app && $0.bundleIdentifier == id }
                .compactMap { item in item.launchDate.map { Instance(item.processIdentifier, $0) } }
            let verified = watch.inspect(matches, terminated: app.isTerminated,
                                         now: ProcessInfo.processInfo.systemUptime)
            effects += control.observe(verified)
        }
        sample()
        try #require(control.app == instance)
        // LSUIElement agents can reject an external hide request. Have this
        // fixture hide itself without ever activating it or touching other apps.
        try Data().write(to: root.appendingPathComponent("hide"))
        // The external isHidden flag may stay false for this type of agent.
        // Require an actual didHide notification AND isHidden inside the app.
        try await waitUntil { files.fileExists(atPath: root.appendingPathComponent("hidden").path) }
        try #require(present())
        sample()
        try await Task.sleep(for: .milliseconds(350))
        sample()
        try #require(present() && !app.isTerminated && control.app == instance)
        #expect(effects.isEmpty)

        try #require(control.quit().last == .requestQuit(instance))
        #expect(control.quit().isEmpty)
        try #require(app.terminate())
        try await waitUntil { app.isTerminated && !present() }
        sample()
        #expect(control.app == instance)
        #expect(!effects.contains(.exitSound))
        try await Task.sleep(for: .milliseconds(350))
        sample()
        sample()
        #expect(control.app == nil)
        #expect(effects.filter { $0 == .exitSound }.count == 1)
    }
}
