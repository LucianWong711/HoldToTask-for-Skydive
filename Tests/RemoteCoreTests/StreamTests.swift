import Testing
import Foundation
@testable import RemoteCore

private let start = "12:00:00.100 ATVV STREAM START session=1"
private let stop = "12:00:01.100 ATVV STREAM STOP session=1"
@Test func matchWithRealReceiptOnly() {
    var w = StreamWitness()
    w.line(start, at: 0)
    w.down(at: 1)
    #expect(!w.active)
    w.line("HID BUTTON down=microphone", at: 1.1)
    #expect(!w.active)
    w.line(start, at: 1.2)
    #expect(w.active)
    w.up()
    w.down(at: 1.3)
    #expect(!w.active)
    w.line(stop, at: 1.4)
    #expect(!w.active)
}
@Test func shortRaceAndDisconnect() {
    var w = StreamWitness()
    w.line(start, at: 1)
    w.down(at: 1.12)
    #expect(w.active)
    w.line(stop, at: 2)
    #expect(!w.active)
    w.line(start, at: 2.1)
    #expect(!w.active)
    w.up()
    w.down(at: 3)
    w.line(start, at: 3.1)
    #expect(w.active)
    w.invalidated()
    #expect(!w.active)
}

@Test func bothReleaseOrdersSupportRepeatedHolds() {
    for stopFirst in [true, false] {
        var w = StreamWitness()
        for i in 1...10 {
            let t = Double(i)
            w.down(at: t)
            w.line(start, at: t + 0.1)
            #expect(w.active)
            if stopFirst { w.line(stop, at: t + 0.5) }
            w.up()
            if !stopFirst { w.line(stop, at: t + 0.6) }
            #expect(!w.active)
        }
    }
}
@Test func skipHistoryAndHandlePartialLines() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data((start + "\n").utf8).write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let tail = StreamTail(file: url)
    defer { tail.close() }
    #expect(tail.begin())
    tail.down(at: 1)
    #expect(tail.poll(at: 1))
    #expect(!tail.witness.active)
    let writer = try FileHandle(forWritingTo: url)
    defer { try? writer.close() }
    try writer.seekToEnd()
    try writer.write(contentsOf: Data(start.utf8))
    #expect(tail.poll(at: 1.1))
    #expect(!tail.witness.active)
    try writer.write(contentsOf: Data([10]))
    #expect(tail.poll(at: 1.2))
    #expect(tail.witness.active)
    try writer.truncate(atOffset: 0)
    #expect(!tail.poll(at: 2))
    #expect(!tail.witness.active)
}
