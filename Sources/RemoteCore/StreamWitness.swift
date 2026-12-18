import Foundation

/// Only tracks new start/stop receipts. It never interprets a keyboard press,
/// a flat virtual input, or a previous session as fresh microphone audio.
public struct StreamWitness {
    public private(set) var active = false
    private var inHold = false
    private var since: TimeInterval?
    private var pendingStart: TimeInterval?
    private var waitForStop = false
    private var endedDuringHold = false

    public init() {}
    public mutating func down(at time: TimeInterval) {
        guard !inHold else { return }
        inHold = true
        since = time
        if let start = pendingStart, time >= start && time - start <= 0.20 && !waitForStop {
            active = true
        }
        pendingStart = nil
    }
    public mutating func up() {
        // A delayed start from a previous press must be followed by a stop
        // before it can count for a new hold.
        if active { waitForStop = true }
        endedDuringHold = false
        active = false
        pendingStart = nil
        inHold = false
        since = nil
    }
    public mutating func invalidated() { self = StreamWitness() }
    public mutating func line(_ text: String, at time: TimeInterval) {
        if text.contains("ATVV STREAM STOP session=") || text.contains("ATVV VOICE_GATE disabled") ||
            text.contains("APP STOP") || text.contains("AUDIO ERROR") {
            active = false
            pendingStart = nil
            waitForStop = false
            endedDuringHold = inHold
        } else if text.contains("ATVV STREAM START session="), !waitForStop, !endedDuringHold {
            if !inHold { pendingStart = time }
            else if let since, time >= since && time - since < 3 { active = true }
        }
    }
}

/// Reads only newly appended bytes in the upstream app's existing log, in memory.
/// No backlog, no symlinks, no log forwarding. Fail closed on replacement or lag.
public final class StreamTail {
    private let url: URL
    private var handle: FileHandle?
    private var fragment = Data()
    public private(set) var witness = StreamWitness()
    public init() {
        url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/XiaomiRemoteBridgeMac/runtime.log")
    }
    init(file: URL) { url = file }
    public func close() {
        try? handle?.close()
        handle = nil
        fragment.removeAll()
        witness.invalidated()
    }
    public func begin() -> Bool {
        close()
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return false }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == geteuid(), (try? file.seekToEnd()) != nil else {
            try? file.close()
            return false
        }
        handle = file
        return true
    }
    public func down(at time: TimeInterval) { witness.down(at: time) }
    public func up() { witness.up() }
    public func poll(at time: TimeInterval) -> Bool {
        var current = stat(), opened = stat()
        guard let handle, lstat(url.path, &current) == 0, fstat(handle.fileDescriptor, &opened) == 0,
              current.st_dev == opened.st_dev, current.st_ino == opened.st_ino,
              let position = try? handle.offset(), current.st_size >= 0, position <= current.st_size,
              UInt64(current.st_size) - position <= 32_768 else { close(); return false }
        if UInt64(current.st_size) == position { return true }
        guard let bytes = try? handle.read(upToCount: Int(UInt64(current.st_size) - position)) else {
            close(); return false
        }
        fragment.append(bytes)
        while let end = fragment.firstIndex(of: 10) {
            let line = String(decoding: fragment[..<end], as: UTF8.self)
            witness.line(line, at: time)
            fragment.removeSubrange(...end)
        }
        guard fragment.count <= 2048 else { close(); return false }
        return true
    }
}
