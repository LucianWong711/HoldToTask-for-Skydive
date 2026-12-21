import AppKit
import ApplicationServices
import RemoteCore
import Security

/// ChatGPT owns the launch context. Opening the nested .app directly can
/// produce a pair of immediately terminating processes on some installations.
enum Sidebar {
    private static let bundle = "com.openai.codex"
    private static let host = "/Applications/ChatGPT.app"
    private static let requirement = #"anchor apple generic and identifier "com.openai.codex" and certificate leaf[subject.OU] = "2DC432GLL2""#
    struct Button {
        fileprivate let node: AXUIElement
        fileprivate let window: AXUIElement
        fileprivate let kind: SidebarPolicy.Label
        fileprivate let deadline: TimeInterval
    }
    struct Entry {
        let button: Button
        let restore: Button?
    }

    private static func read<T>(_ node: AXUIElement, _ name: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, name as CFString, &v) == .success else { return nil }
        return v as? T
    }
    private static func label(_ node: AXUIElement, banner: Bool, sidebar: Bool) -> SidebarPolicy.Label? {
        guard (read(node, "AXRole") as String?) == "AXButton",
              let enabled: Bool = read(node, "AXEnabled") else { return nil }
        return SidebarPolicy.classify(title: read(node, "AXTitle") ?? "",
                                      description: read(node, "AXDescription") ?? "",
                                      help: read(node, "AXHelp") ?? "",
                                      enabled: enabled, inBanner: banner, inSidebar: sidebar,
                                      expanded: read(node, "AXExpanded"))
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
    static func findForWake(cancelled: @escaping () -> Bool,
                            reveal: @escaping (Button) -> Bool,
                            onRetry: @escaping () -> Void) -> Entry? {
        guard !Thread.isMainThread, !cancelled(), AXIsProcessTrusted(), Target.running.isEmpty else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + SidebarRetry.wakeBudget
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        if let client = running.first {
            guard running.count == 1 else { return nil }
            return find(in: client, until: deadline, reveal: reveal, cancelled: cancelled, onRetry: onRetry)
        }
        let url = URL(fileURLWithPath: host, isDirectory: true)
        let flags = SecCSFlags(rawValue: 0)
        var code: SecStaticCode?, rule: SecRequirement?
        guard url.resolvingSymlinksInPath().path == host, Bundle(url: url)?.bundleIdentifier == bundle,
              SecRequirementCreateWithString(requirement as CFString, flags, &rule) == errSecSuccess, let rule,
              SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, rule) == errSecSuccess else { return nil }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.promptsUserIfNeeded = false
        config.addsToRecentItems = false
        config.allowsRunningApplicationSubstitution = false
        guard AXIsProcessTrusted(), Target.running.isEmpty,
              NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty,
              ProcessInfo.processInfo.systemUptime < deadline, !cancelled() else { return nil }
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)

        // Pin the first launched instance. Host startup and all sidebar
        // searches share a deadline and a single request to enable Electron AX.
        while ProcessInfo.processInfo.systemUptime < deadline {
            guard !cancelled(), AXIsProcessTrusted(), Target.running.isEmpty else { return nil }
            let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
            guard clients.count <= 1 else { return nil }
            if let client = clients.first, client.isFinishedLaunching {
                guard client.bundleURL?.path == host else { return nil }
                return find(in: client, until: deadline, reveal: reveal, cancelled: cancelled, onRetry: onRetry)
            }
            Thread.sleep(forTimeInterval: min(0.2, max(0, deadline - ProcessInfo.processInfo.systemUptime)))
        }
        return nil
    }

    static func status() -> String {
        let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        // The diagnostic cannot press a button, enable AX or launch the host.
        guard clients.count == 1, let client = clients.first,
              let entry = find(in: client, until: ProcessInfo.processInfo.systemUptime + 1.5,
                               reveal: nil, cancelled: { false }, onRetry: {}) else { return "不可用" }
        return entry.button.kind == .launch ? "可用" : "侧栏已收起 · 可自动展开"
    }

    private struct Scan {
        var launches: [Button] = []
        var shows: [Button] = []
        var hides: [Button] = []
        var hasSidebar = false
        var complete = true
        var singleWindow = false
    }

    private static func inspect(_ root: AXUIElement, until deadline: TimeInterval,
                                cancelled: () -> Bool) -> Scan {
        var scan = Scan()
        var budget = 700
        func walk(_ x: AXUIElement, window: AXUIElement, depth: Int, banner: Bool, sidebar: Bool) {
            guard depth < 32, budget > 0, !cancelled(),
                  ProcessInfo.processInfo.systemUptime < deadline else { scan.complete = false; return }
            budget -= 1
            guard let role: String = read(x, "AXRole") else { scan.complete = false; return }
            if role == "AXSheet" || role == "AXDialog" { scan.complete = false; return }
            if role == "AXButton", banner || sidebar,
               let kind = label(x, banner: banner, sidebar: sidebar) {
                let item = Button(node: x, window: window, kind: kind, deadline: deadline)
                switch kind {
                case .launch: scan.launches.append(item)
                case .show: scan.shows.append(item)
                case .hide: scan.hides.append(item)
                }
                return
            }
            guard ["AXWindow","AXGroup","AXWebArea","AXScrollArea","AXSplitGroup","AXToolbar"].contains(role)
                else { return }
            let sub: String = read(x, "AXSubrole") ?? ""
            if ["AXLandmarkMain","AXDocument"].contains(sub) { return }
            if ["AXDialog","AXSheet"].contains(sub) { scan.complete = false; return }
            let inside = sidebar || sub == "AXLandmarkComplementary"
            let header = banner || sub == "AXLandmarkBanner"
            if inside { scan.hasSidebar = true }
            var raw: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(x, "AXChildren" as CFString, &raw)
            if result == .noValue || result == .attributeUnsupported { return }
            guard result == .success, let children = raw as? [AXUIElement] else {
                scan.complete = false
                return
            }
            if children.count > 80 { scan.complete = false }
            for child in children.prefix(80) {
                walk(child, window: window, depth: depth + 1, banner: header, sidebar: inside)
                if budget == 0 || cancelled() { break }
            }
        }
        let windows: [AXUIElement] = read(root, "AXWindows") ?? []
        guard windows.count <= 4 else { return scan }
        for window in windows {
            guard (read(window, "AXSubrole") as String?) == "AXStandardWindow",
                  (read(window, "AXModal") as Bool?) != true else { continue }
            scan.singleWindow = windows.count == 1
            walk(window, window: window, depth: 0, banner: false, sidebar: false)
        }
        if budget == 0 { scan.complete = false }
        return scan
    }

    private static func find(in client: NSRunningApplication, until deadline: TimeInterval,
                             reveal: ((Button) -> Bool)?, cancelled: () -> Bool,
                             onRetry: () -> Void) -> Entry? {
        let waking = reveal != nil
        let pid = client.processIdentifier
        func stillValid() -> Bool {
            guard !cancelled() else { return false }
            let current = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
            return !client.isTerminated && current.count == 1 && current.first == client
                && AXIsProcessTrusted() && (!waking || Target.running.isEmpty)
                && verified(pid) && !cancelled()
        }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        var session = SidebarPolicy.Reveal<AXUIElement>()
        func search(_ nextDelay: TimeInterval?) -> Entry? {
            let scan = inspect(root, until: deadline, cancelled: cancelled)
            let single = scan.singleWindow && scan.complete
            switch SidebarPolicy.decide(launches: scan.launches.count, shows: scan.shows.count,
                                        hides: scan.hides.count, hasSidebar: scan.hasSidebar,
                                        singleWindow: single, attempted: session.attempted) {
            case .launch:
                let item = scan.launches[0]
                guard session.accepts(item.window, singleWindow: scan.singleWindow) else { return nil }
                let restore = session.mayRestore(item.window, singleWindow: single,
                                                 shows: scan.shows.count, hides: scan.hides.count,
                                                 hasSidebar: scan.hasSidebar)
                return Entry(button: item, restore: restore ? scan.hides.first : nil)
            case .show:
                let item = scan.shows[0]
                guard let reveal else { return Entry(button: item, restore: nil) }
                // Keep the same hold, host, window and deadline throughout the animation.
                guard !cancelled(), let nextDelay else { return nil }
                let cutoff = deadline - nextDelay - 0.3
                guard ProcessInfo.processInfo.systemUptime < cutoff else { return nil }
                session.attempt(item.window) {
                    reveal(Button(node: item.node, window: item.window, kind: .show, deadline: cutoff))
                }
                return nil
            case .wait: return nil
            }
        }
        return SidebarRetry.find(until: deadline, waking: waking, valid: stillValid, search: search) {
            guard !cancelled() else { return }
            _ = AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            if !cancelled() { onRetry() }
        }
    }

    /// An AX timeout may still mean the press was delivered. Never retry a press.
    static func press(_ item: Button, as kind: SidebarPolicy.Label, allowed: () -> Bool) -> Bool {
        let node = item.node
        AXUIElementSetMessagingTimeout(node, 0.15)
        var pid: pid_t = 0
        let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        guard item.kind == kind, AXIsProcessTrusted(), clients.count == 1,
              AXUIElementGetPid(node, &pid) == .success, clients.first?.processIdentifier == pid,
              verified(pid), let owner: AXUIElement = read(node, "AXWindow"),
              CFEqual(owner, item.window), (read(owner, "AXModal") as Bool?) != true else { return false }
        if kind != .launch {
            let root = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(root, 0.15)
            guard let windows: [AXUIElement] = read(root, "AXWindows"),
                  windows.count == 1, CFEqual(windows[0], owner) else { return false }
        }
        guard label(node, banner: kind != .launch, sidebar: kind == .launch) == kind,
              kind == .hide || Target.running.isEmpty, allowed(),
              ProcessInfo.processInfo.systemUptime < item.deadline else { return false }
        return AXUIElementPerformAction(node, kAXPressAction as CFString) == .success
    }
}
