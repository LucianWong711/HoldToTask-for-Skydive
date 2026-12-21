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
    static func findForWake(cancelled: @escaping () -> Bool,
                            onRetry: @escaping () -> Void) -> AXUIElement? {
        guard !Thread.isMainThread, !cancelled(), AXIsProcessTrusted(), Target.running.isEmpty else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + SidebarRetry.wakeBudget
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        if let client = running.first {
            guard running.count == 1 else { return nil }
            return find(in: client, until: deadline, waking: true, cancelled: cancelled, onRetry: onRetry)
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
                return find(in: client, until: deadline, waking: true, cancelled: cancelled, onRetry: onRetry)
            }
            Thread.sleep(forTimeInterval: min(0.2, max(0, deadline - ProcessInfo.processInfo.systemUptime)))
        }
        return nil
    }

    static func find() -> AXUIElement? {
        let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        guard clients.count == 1, let client = clients.first else { return nil }
        // --sidebar-check must not change the host's accessibility settings.
        return find(in: client, until: ProcessInfo.processInfo.systemUptime + 1.5,
                    waking: false, cancelled: { false }, onRetry: {})
    }

    private static func find(in client: NSRunningApplication, until deadline: TimeInterval,
                             waking: Bool, cancelled: () -> Bool, onRetry: () -> Void) -> AXUIElement? {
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
        func search() -> AXUIElement? {
            var budget = 700
            func walk(_ x: AXUIElement, _ depth: Int, _ inSidebar: Bool) -> AXUIElement? {
                guard depth < 32, budget > 0, !cancelled(),
                      ProcessInfo.processInfo.systemUptime < deadline else { return nil }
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
        return SidebarRetry.find(until: deadline, waking: waking, valid: stillValid, search: search) {
            guard !cancelled() else { return }
            _ = AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            if !cancelled() { onRetry() }
        }
    }

    static func open(_ item: AXUIElement, stillHeld: () -> Bool) -> Bool {
        AXUIElementSetMessagingTimeout(item, 0.15)
        var pid: pid_t = 0
        let clients = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        guard AXIsProcessTrusted(), clients.count == 1, AXUIElementGetPid(item, &pid) == .success,
              clients.first?.processIdentifier == pid, verified(pid), button(item),
              Target.running.isEmpty, stillHeld() else { return false }
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }
}
