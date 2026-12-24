import AppKit
import Security
import RemoteCore

enum Target {
    static let id = "com.openai.sky.dive"
    private static let embedded = URL(fileURLWithPath: "/Applications/ChatGPT.app/Contents/Resources/Skydive.app",
                                       isDirectory: true)
    private static let managed = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".codex/skydive/Skydive.app", isDirectory: true)
    private static let flags = SecCSFlags(rawValue: 0)
    private static let requirement: SecRequirement? = {
        var rule: SecRequirement?
        let req = #"anchor apple generic and identifier "com.openai.sky.dive" and certificate leaf[subject.OU] = "2DC432GLL2""#
        guard SecRequirementCreateWithString(req as CFString, flags, &rule) == errSecSuccess else { return nil }
        return rule
    }()
    static var check: Bool {
        [embedded, managed].contains { url in
            var code: SecStaticCode?
            guard Bundle(url: url)?.bundleIdentifier == id, let requirement,
                  SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess,
                  let code else { return false }
            return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
        }
    }
    static func instance(_ app: NSRunningApplication) -> Instance? {
        guard !app.isTerminated, app.bundleIdentifier == id,
              let path = app.bundleURL?.standardizedFileURL.path,
              [embedded.path, managed.path].contains(path),
              let launch = app.launchDate, app.processIdentifier > 0, let requirement else { return nil }
        var code: SecCode?
        let match = [kSecGuestAttributePid as String: app.processIdentifier] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, match, flags, &code) == errSecSuccess,
              let code, SecCodeCheckValidity(code, flags, requirement) == errSecSuccess else { return nil }
        return Instance(app.processIdentifier, launch)
    }
    static var running: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { !$0.isTerminated }
    }
    static func resolve(_ instance: Instance) -> NSRunningApplication? {
        let apps = running
        guard apps.count == 1, let app = apps.first, self.instance(app) == instance else { return nil }
        return app
    }
    static func matches(_ existing: Instance?) -> Bool {
        if let existing { return resolve(existing) != nil }
        return running.isEmpty
    }

    static func mayOpen(_ existing: Instance?) -> Bool {
        guard let existing else { return running.isEmpty }
        return resolve(existing) != nil && DormantProbe.isWindowless(pid: existing.pid)
            && resolve(existing) != nil
    }
    static var bridge: Bool {
        let list = NSRunningApplication.runningApplications(withBundleIdentifier:"com.kingwell.XiaomiRemoteBridgeMac")
        return list.count == 1 && !list[0].isTerminated
    }
}
