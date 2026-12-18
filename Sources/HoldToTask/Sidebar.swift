import AppKit
import ApplicationServices
import Security

/// ChatGPT owns the launch context. Opening the nested .app directly can
/// produce a pair of immediately terminating processes on some installations.
enum Sidebar {
    private static let bundle = "com.openai.codex"
    private static let host = "/Applications/ChatGPT.app"
    private static let requirement = #"anchor apple generic and identifier "com.openai.codex" and certificate leaf[subject.OU] = "2DC432GLL2""#
    private static let labels = Set(["打开 Skydive", "Open Skydive", "開啟 Skydive"])
    private static func read<T>(_ node: AXUIElement, _ name: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, name as CFString, &v) == .success else { return nil }
        return v as? T
    }
    private static func button(_ node: AXUIElement) -> Bool {
        let role: String? = read(node, "AXRole")
        let enabled: Bool? = read(node, "AXEnabled")
        guard role == "AXButton", enabled == true else { return false }
        return ["AXTitle","AXDescription","AXHelp"].contains {
            let name: String = read(node, $0) ?? ""
            return labels.contains(name)
        }
    }
    private static func verified(_ pid: pid_t) -> Bool {
        guard let client = NSRunningApplication(processIdentifier: pid),
              client.bundleIdentifier == bundle, client.bundleURL?.path == host, !client.isTerminated else { return false }
        var code: SecCode?, rule: SecRequirement?
        let flags = SecCSFlags(rawValue: 0)
        let info = [kSecGuestAttributePid as String: pid] as CFDictionary
        return SecCodeCopyGuestWithAttributes(nil, info, flags, &code) == errSecSuccess
            && SecRequirementCreateWithString(requirement as CFString, flags, &rule) == errSecSuccess
            && code != nil && rule != nil && SecCodeCheckValidity(code!, flags, rule) == errSecSuccess
    }
    /// Only a verified remote hold may request a cold start. The caller must
    /// recheck that same hold before opening the returned sidebar button.
    static func findForWake() -> AXUIElement? {
        guard !Thread.isMainThread, AXIsProcessTrusted(), Target.running.isEmpty else { return nil }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        if let client = running.first {
            guard running.count == 1 else { return nil }
            // A restored Electron window can precede its accessibility tree.
            // Spend a single bounded budget on this exact instance.
            return find(in: client, until: ProcessInfo.processInfo.systemUptime + 2.5,
                        delays: [0, 0.35, 0.6, 0.9], waking: true)
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 7
        let url = URL(fileURLWithPath: host, isDirectory: true)
        let flags = SecCSFlags(rawValue: 0)
        var code: SecStaticCode?, rule: SecRequirement?
        guard url.resolvingSymlinksInPath().path == host, Bundle(url: url)?.bundleIdentifier == bundle,
              SecRequirementCreateWithString(requirement as CFString, flags, &rule) == errSecSuccess, let rule,
              SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, rule) == errSecSuccess,
              ProcessInfo.processInfo.systemUptime < deadline, Target.running.isEmpty else { return nil }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.promptsUserIfNeeded = false
        config.addsToRecentItems = false
        config.allowsRunningApplicationSubstitution = false
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)

        // Leave time in the 12-second hold window for Skydive to connect.
        // find() independently verifies the live app before inspecting its UI.
        while ProcessInfo.processInfo.systemUptime < deadline {
            guard AXIsProcessTrusted(), Target.running.isEmpty else { return nil }
            let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
            guard clients.count <= 1 else { return nil }
            if let client = clients.first, client.isFinishedLaunching {
                guard client.bundleURL?.path == host else { return nil }
                if let item = find(in: client, until: min(deadline, ProcessInfo.processInfo.systemUptime + 1.5),
                                   delays: [0, 0.35], waking: true) { return item }
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return nil
    }

    static func find() -> AXUIElement? {
        let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        guard clients.count == 1, let client = clients.first else { return nil }
        // --sidebar-check must not change the host's accessibility settings.
        return find(in: client, until: ProcessInfo.processInfo.systemUptime + 1.5,
                    delays: [0, 0.35], waking: false)
    }

    private static func find(in client: NSRunningApplication, until deadline: TimeInterval,
                             delays: [TimeInterval], waking: Bool) -> AXUIElement? {
        let pid = client.processIdentifier
        func stillValid() -> Bool {
            let current = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
            return !client.isTerminated && current.count == 1 && current.first == client
                && AXIsProcessTrusted() && (!waking || Target.running.isEmpty)
                && verified(pid) && ProcessInfo.processInfo.systemUptime < deadline
        }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        func search() -> AXUIElement? {
            var budget = 700
            func walk(_ x: AXUIElement, _ depth: Int, _ inSidebar: Bool) -> AXUIElement? {
                guard depth < 32, budget > 0, ProcessInfo.processInfo.systemUptime < deadline else { return nil }
                budget -= 1
                let role: String = read(x, "AXRole") ?? ""
                if inSidebar && role == "AXButton" && button(x) { return x }
                guard ["AXWindow","AXGroup","AXWebArea","AXScrollArea","AXSplitGroup","AXToolbar"].contains(role)
                    else { return nil }
                let subrole: String = read(x, "AXSubrole") ?? ""
                if ["AXLandmarkMain","AXDialog","AXSheet"].contains(subrole) { return nil }
                let inside = inSidebar || subrole == "AXLandmarkComplementary"
                let children: [AXUIElement] = read(x,"AXChildren") ?? []
                for child in children.prefix(80) {
                    if let item = walk(child, depth+1, inside) { return item }
                }
                return nil
            }
            let windows: [AXUIElement] = read(root, "AXWindows") ?? []
            let items = windows.prefix(4).compactMap { walk($0,0,false) }
            return items.count == 1 ? items[0] : nil
        }
        for (attempt, delay) in delays.enumerated() {
            guard ProcessInfo.processInfo.systemUptime + delay < deadline else { return nil }
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            guard stillValid() else { return nil }
            if let match = search() { return stillValid() ? match : nil }
            // Request Electron's existing accessibility mode only once on wake.
            if waking && attempt == 0 && stillValid() {
                _ = AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            }
        }
        return nil
    }

    static func open(_ item: AXUIElement) -> Bool {
        var pid: pid_t = 0
        guard AXUIElementGetPid(item, &pid) == .success, verified(pid), button(item),
              Target.running.isEmpty else { return false }
        AXUIElementSetMessagingTimeout(item, 0.4)
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }
}
