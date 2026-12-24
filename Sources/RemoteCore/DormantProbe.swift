import AppKit
import ApplicationServices
import CoreAudio

/// Evidence for reopening the host entry while its background helper is running.
/// This does not authorize sending audio, resuming a pause, or terminating a process.
public enum DormantProbe {
    /// The caller verifies the exact signed instance before and after this read.
    /// No permission prompts, AX actions, screenshots, or window text.
    public static func isWindowless(pid: pid_t) -> Bool {
        guard #available(macOS 14.2, *), pid > 0, AXIsProcessTrusted(),
              let app = NSRunningApplication(processIdentifier: pid),
              app.bundleIdentifier == "com.openai.sky.dive", app.isFinishedLaunching,
              !app.isActive, !app.isHidden, !app.isTerminated,
              let launched = app.launchDate else { return false }

        let root = AXUIElementCreateApplication(pid)
        var owner: pid_t = 0
        var raw: CFTypeRef?
        // A missing attribute or timeout is not evidence of zero windows.
        guard AXUIElementGetPid(root, &owner) == .success, owner == pid,
              AXUIElementSetMessagingTimeout(root, 0.05) == .success,
              AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &raw) == .success,
              let windows = raw as? [AXUIElement], windows.isEmpty,
              let rows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
                as? [[String: Any]],
              noVisibleWindow(pid: pid, owners: rows.map { $0[kCGWindowOwnerPID as String] as? pid_t }),
              noOtherCapture(), let current = NSRunningApplication(processIdentifier: pid),
              current == app, current.launchDate == launched,
              !current.isTerminated, !current.isActive, !current.isHidden else { return false }
        return true
    }

    static func noVisibleWindow(pid: pid_t, owners: [pid_t?]) -> Bool {
        guard pid > 0, !owners.isEmpty else { return false }
        return owners.allSatisfy { owner in
            guard let owner, owner > 0 else { return false }
            return owner != pid
        }
    }

    // The existing positive route checks return false on HAL errors as well as
    // on inactivity. Require an explicit capture state for every client instead.
    // Only the caller's own two-channel relay may be reading. This rejects direct
    // capture, replayd on behalf of Skydive and ambiguous concurrent recordings.
    @available(macOS 14.2, *)
    private static func noOtherCapture() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let clients = HAL.ids(system, kAudioHardwarePropertyProcessObjectList,
                                    kAudioObjectPropertyScopeGlobal) else { return false }
        return captureIdle(clients, controller: getpid(), running: { client in
            HAL.word(client, kAudioProcessPropertyIsRunningInput)
        }, pid: { client in
            HAL.word(client, kAudioProcessPropertyPID).map { pid_t(bitPattern: $0) }
        })
    }

    static func captureIdle(_ clients: [AudioObjectID], controller: pid_t,
                            running: (AudioObjectID) -> UInt32?,
                            pid: (AudioObjectID) -> pid_t?) -> Bool {
        guard controller > 0, !clients.isEmpty else { return false }
        for client in clients {
            guard client != kAudioObjectUnknown, let state = running(client) else { return false }
            if state == 0 { continue }
            guard state == 1, pid(client) == controller else { return false }
        }
        return true
    }
}
