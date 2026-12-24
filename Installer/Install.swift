// Per-user install and rollback. Keep the previous app on the same volume so
// an interrupted upgrade cannot leave a gap at the installed path.
import AppKit
import CryptoKit
import Darwin
import Security

enum AppInstall {
    private static let identifier = "local.holdtotask.controller"
    private static let version = "0.3.0"
    private static let name = "HoldToTask.app"
    private static let fm = FileManager.default

    private struct Stop: LocalizedError {
        let message: String
        var errorDescription: String? { message }
        init(_ message: String) { self.message = message }
    }

    private struct Layout {
        let source: URL
        let home: URL
        let systemApps: URL
        let running: () -> Bool
        var userApps: URL { home.appendingPathComponent("Applications") }
        var target: URL { userApps.appendingPathComponent(name) }
        var archive: URL { home.appendingPathComponent("Library/Application Support/HoldToTask/Installer-0.3.0") }
        var slot: URL { archive.appendingPathComponent("private/HoldToTask.app") }
        var receipt: URL { archive.appendingPathComponent("versions.json") }
    }

    private static var live: Layout {
        Layout(source: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/" + name),
               home: fm.homeDirectoryForCurrentUser, systemApps: URL(fileURLWithPath: "/Applications"),
               running: { NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                   .contains { !$0.isTerminated } })
    }

    private struct Copy: Codable, Equatable {
        let version: String
        let digest: Data
        var older: Bool { version.range(of: #"^0\.2\.[0-9]+$"#, options: .regularExpression) != nil }
    }

    private struct Receipt: Codable {
        let before: Copy
        let after: Copy
        func matches(_ current: Copy, _ saved: Copy, restore: Bool) -> Bool {
            before.older && after.version == version &&
                (restore ? (current == after && saved == before) : (current == before && saved == after))
        }
    }

    private static func info(_ url: URL) throws -> stat? {
        var s = stat()
        if lstat(url.path, &s) == 0 { return s }
        if errno == ENOENT { return nil }
        throw Stop("Could not inspect " + url.lastPathComponent + ". Check folder permissions.")
    }

    private static func directory(_ u: URL, create: Bool = false, privateOnly: Bool = false) throws {
        if try info(u) == nil && create {
            try fm.createDirectory(at: u, withIntermediateDirectories: false,
                                   attributes: [.posixPermissions: 0o700])
        }
        guard let s = try info(u), s.st_mode & S_IFMT == S_IFDIR, s.st_uid == getuid(),
              s.st_mode & (privateOnly ? 0o077 : 0o022) == 0,
              u.resolvingSymlinksInPath().path == u.standardizedFileURL.path else {
            throw Stop("Expected a user-owned, unshared folder with no links at " + u.lastPathComponent + ".")
        }
    }

    private static func plist(_ u: URL) throws -> [String:Any] {
        let data = try Data(contentsOf: u.appendingPathComponent("Contents/Info.plist"))
        return try PropertyListSerialization.propertyList(from: data, format: nil) as? [String:Any] ?? [:]
    }

    // Include files outside the code signature too. Match bytes across copies
    // without depending on the mount's ownership, dates or quarantine flags.
    private static func verified(_ root: URL, mine: Bool = true) throws -> Copy {
        guard let s = try info(root), s.st_mode & S_IFMT == S_IFDIR, !mine || s.st_uid == getuid(),
              root.resolvingSymlinksInPath().path == root.standardizedFileURL.path else {
            throw Stop("Expected a real HoldToTask application folder, without symlinks.")
        }
        var hash = SHA256()
        func add(_ u: URL, _ relative: String) throws {
            guard let node = try info(u) else { throw Stop("The app changed while being checked.") }
            let type = node.st_mode & S_IFMT
            guard type == S_IFDIR || (type == S_IFREG && node.st_nlink == 1) else {
                throw Stop("The app contains links or unexpected files. No replacement was made.")
            }
            hash.update(data: Data((relative + (type == S_IFDIR ? "/\0" : "\0")).utf8))
            if type == S_IFDIR {
                for item in try fm.contentsOfDirectory(atPath: u.path).sorted() {
                    try add(u.appendingPathComponent(item), relative + "/" + item)
                }
            } else {
                hash.update(data: Data(SHA256.hash(data: try Data(contentsOf: u, options: .mappedIfSafe))))
            }
        }
        try add(root, "")
        let p = try plist(root)
        let binary = root.appendingPathComponent("Contents/MacOS/HoldToTask")
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let rule = "identifier \"\(identifier)\""
        let none = SecCSFlags(rawValue: 0)
        let strict = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures)
        guard p["CFBundleIdentifier"] as? String == identifier, p["CFBundleExecutable"] as? String == "HoldToTask",
              p["CFBundlePackageType"] as? String == "APPL", let v = p["CFBundleShortVersionString"] as? String,
              fm.isExecutableFile(atPath: binary.path), let executable = try info(binary),
              executable.st_mode & S_IFMT == S_IFREG,
              SecRequirementCreateWithString(rule as CFString, none, &requirement) == errSecSuccess,
              let requirement, SecStaticCodeCreateWithPath(root as CFURL, none, &code) == errSecSuccess,
              let code, SecStaticCodeCheckValidity(code, strict, requirement) == errSecSuccess else {
            throw Stop("HoldToTask did not pass the bundle and signature checks.")
        }
        return Copy(version: v, digest: Data(hash.finalize()))
    }

    private static func sourceCopy(_ paths: Layout) throws -> Copy {
        let payload = try verified(paths.source, mine: false)
        guard payload.version == version else { throw Stop("This installer needs the 0.3.0 controller.") }
        return payload
    }

    private static func unique(_ paths: Layout) throws {
        guard try info(paths.systemApps.appendingPathComponent(name)) == nil else {
            throw Stop("A system-wide HoldToTask already exists. Keep only the copy you intend to use.")
        }
        for root in [paths.systemApps, paths.userApps] where fm.fileExists(atPath: root.path) {
            for item in try fm.contentsOfDirectory(atPath: root.path)
                where item.lowercased().hasSuffix(".app") && !(root == paths.userApps && item == name) {
                let other = root.appendingPathComponent(item)
                if (try? plist(other)["CFBundleIdentifier"] as? String) == identifier {
                    throw Stop("Another HoldToTask copy was found in Applications. Move it aside first.")
                }
            }
        }
    }

    private static func pair(_ paths: Layout, current: Copy, restoring: Bool) throws -> Copy {
        try directory(paths.archive, privateOnly: true)
        try directory(paths.slot.deletingLastPathComponent(), privateOnly: true)
        guard let s = try info(paths.receipt), s.st_mode & S_IFMT == S_IFREG, s.st_nlink == 1,
              s.st_uid == getuid(), s.st_size < 4096 else { throw Stop("Missing or invalid upgrade receipt.") }
        let record = try JSONDecoder().decode(Receipt.self, from: Data(contentsOf: paths.receipt))
        let saved = try verified(paths.slot)
        guard record.matches(current, saved, restore: restoring) else {
            throw Stop("The installed or saved app has changed since the upgrade. Both copies were preserved.")
        }
        return saved
    }

    private static func exchange(_ paths: Layout, replacing: Bool) throws {
        let result = renameatx_np(AT_FDCWD, paths.slot.path, AT_FDCWD, paths.target.path,
                                  UInt32(replacing ? RENAME_SWAP : RENAME_EXCL))
        if result != 0 { throw Stop("The Mac could not move both apps safely. Check available space and permissions.") }
    }

    private static func update(_ paths: Layout, restore: Bool) throws -> String {
        guard getuid() != 0, geteuid() == getuid() else { throw Stop("Run as your own Mac user.") }
        try directory(paths.home)
        try directory(paths.userApps, create: !restore)
        try unique(paths)
        let source = try sourceCopy(paths)
        var parent = paths.home
        for name in ["Library","Application Support","HoldToTask","Installer-0.3.0","private"] {
            parent.appendPathComponent(name)
            try directory(parent, create: !restore, privateOnly: name == "Installer-0.3.0" || name == "private")
        }
        let fd = open(paths.archive.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw Stop("The backup folder is unavailable.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw Stop("Another installation is in progress.") }
        let existing = try info(paths.target) == nil ? nil : try verified(paths.target)
        if !restore && existing == source { return "HoldToTask 0.3.0 is already installed." }
        guard !paths.running() else { throw Stop("Quit HoldToTask before changing the installed app.") }
        let next: Copy
        if restore {
            guard let existing, existing == source else { throw Stop("The installed app no longer matches this release.") }
            next = try pair(paths, current: existing, restoring: true)
        } else {
            guard existing?.older ?? true else {
                throw Stop("Only a verified 0.2.x installation can be upgraded. The existing copy was left in place.")
            }
            next = source
            if try info(paths.slot) != nil || info(paths.receipt) != nil {
                guard let existing, try pair(paths, current: existing, restoring: false) == source else {
                    throw Stop("A previous backup is present. Check the backup folder before proceeding.")
                }
            } else {
                try fm.copyItem(at: paths.source, to: paths.slot)
                try Provenance.inherit(paths.source,paths.slot)
                if paths.source == live.source {try Provenance.inherit(Bundle.main.bundleURL,paths.slot)}
                if let existing {
                    let receipt = try JSONEncoder().encode(Receipt(before: existing, after: source))
                    try receipt.write(to: paths.receipt, options: .withoutOverwriting)
                }
            }
        }
        try unique(paths)
        let now = try info(paths.target) == nil ? nil : try verified(paths.target)
        guard now == existing, try verified(paths.slot) == next, !paths.running() else {
            throw Stop("HoldToTask changed or started during setup. Quit it and try again.")
        }
        try exchange(paths, replacing: existing != nil)
        do {
            guard try verified(paths.target) == next else { throw Stop("Installed copy did not match the source.") }
            if let existing, try verified(paths.slot) != existing { throw Stop("Backup could not be verified.") }
        } catch {
            if existing != nil && !paths.running() { try exchange(paths, replacing: true) }
            throw error
        }
        if restore { return "Restored HoldToTask " + next.version + ". Please check its permissions." }
        return existing == nil ? "Installed HoldToTask 0.3.0." : "Updated to 0.3.0 and kept the previous app."
    }

    static var isCurrent: Bool {
        do {
            try unique(live)
            return try sourceCopy(live) == verified(live.target)
        } catch { return false }
    }

    static var hasBackup: Bool {
        do {
            try unique(live)
            let current = try verified(live.target)
            guard current == (try sourceCopy(live)) else { return false }
            return try pair(live, current: current, restoring: true).older
        } catch { return false }
    }

    static func install() throws -> String { try update(live, restore: false) }
    static func restore() throws -> String { try update(live, restore: true) }

    static func selfTest() throws {
        let old = Copy(version: "0.2.5", digest: Data([1]))
        let new = Copy(version: "0.3.0", digest: Data([2]))
        let pair = Receipt(before: old, after: new)
        guard pair.matches(new, old, restore: true), pair.matches(old, new, restore: false),
              !pair.matches(old, new, restore: true), !pair.matches(new, new, restore: true),
              !pair.matches(Copy(version: "0.3.0", digest: Data([9])), old, restore: true),
              !Copy(version: "0.3.1", digest: Data()).older else { throw Stop("Install policy check failed.") }
    }
}
