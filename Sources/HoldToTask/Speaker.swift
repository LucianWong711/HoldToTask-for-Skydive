import AVFoundation
import RemoteCore

/// All playback goes to an explicitly validated physical speaker, never to a loopback.
final class Speaker: NSObject, AVAudioPlayerDelegate {
    static func url(_ name: String) -> URL {
        Bundle.main.url(forResource: name, withExtension: "wav")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("assets/\(name).wav")
    }
    private var player: AVAudioPlayer?
    private var synth: AVSpeechSynthesizer?
    private var end: ((Bool) -> Void)?
    private var generation = 0
    private var uid: String?
    var busy: Bool { player != nil || synth != nil }

    func cancel() {
        generation &+= 1
        player?.delegate = nil
        player?.stop()
        player = nil
        uid = nil
        end = nil
        synth?.stopSpeaking(at: .immediate)
        synth = nil
    }
    func verifyRoute() {
        if let uid, uid != AudioCheck.read(pid: nil).speakerUID { finish(false) }
    }
    private func finish(_ success: Bool) {
        let callback = end
        cancel()
        callback?(success)
    }
    func play(_ name: String, end: ((Bool) -> Void)? = nil) {
        cancel()
        self.end = end
        start(try? AVAudioPlayer(contentsOf: Speaker.url(name)))
    }
    private func start(_ audio: AVAudioPlayer?) {
        guard let audio, let device = AudioCheck.read(pid: nil).speakerUID else {
            finish(false); return
        }
        uid = device
        player = audio
        audio.delegate = self
        audio.currentDevice = device
        guard audio.currentDevice == device, audio.prepareToPlay(), audio.play() else {
            finish(false); return
        }
        let id = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + audio.duration + 1) { [weak self] in
            guard let self, self.generation == id else { return }
            self.finish(false)
        }
    }
    func audioPlayerDidFinishPlaying(_ audio: AVAudioPlayer, successfully flag: Bool) {
        guard audio === player else { return }
        finish(flag && uid == AudioCheck.read(pid: nil).speakerUID)
    }
    func audioPlayerDecodeErrorDidOccur(_ audio: AVAudioPlayer, error: Error?) {
        if audio === player { finish(false) }
    }

    // Render on device to memory so speech and cues use the same output guard.
    func ask(_ text: String, end: ((Bool) -> Void)? = nil) {
        cancel()
        self.end = end
        guard !text.isEmpty, text.count <= 480, text != CaptionProbe.reminder,
              let voice = AVSpeechSynthesisVoice(language: "zh-CN"),
              AudioCheck.read(pid: nil).speakerReady else { finish(false); return }
        let engine = AVSpeechSynthesizer()
        synth = engine
        let id = generation
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let render = SpeechBuffer()
        engine.write(utterance) { [weak self] buffer in
            guard let data = render.consume(buffer) else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == id, self.synth != nil else { return }
                self.synth = nil
                self.start(try? AVAudioPlayer(data: data))
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.generation == id, self.synth != nil else { return }
            self.finish(false)
        }
    }
}

private final class SpeechBuffer {
    private var pcm = Data()
    private var rate: UInt32 = 0
    private var done = false
    func consume(_ buffer: AVAudioBuffer) -> Data? {
        guard !done, let b = buffer as? AVAudioPCMBuffer else { return nil }
        if b.frameLength == 0 {
            done = true
            guard !pcm.isEmpty else { return nil }
            var result = Data("RIFF".utf8)
            func append<T: FixedWidthInteger>(_ value: T) {
                withUnsafeBytes(of: value.littleEndian) { result.append(contentsOf: $0) }
            }
            append(UInt32(36 + pcm.count))
            result.append(Data("WAVEfmt ".utf8))
            append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
            append(rate); append(2 * rate); append(UInt16(2)); append(UInt16(16))
            result.append(Data("data".utf8)); append(UInt32(pcm.count)); result.append(pcm)
            return result
        }
        let frequency = UInt32(b.format.sampleRate)
        guard b.format.channelCount == 1, frequency > 0, rate == 0 || rate == frequency,
              pcm.count + Int(b.frameLength) * 2 <= 24_000_000 else { done = true; return nil }
        rate = frequency
        if let p = b.int16ChannelData?[0] {
            pcm.append(Data(bytes: p, count: Int(b.frameLength) * 2))
        } else if let p = b.floatChannelData?[0] {
            for i in 0..<Int(b.frameLength) {
                let s = Int16(min(1, max(-1, p[i])) * 32767)
                withUnsafeBytes(of: s.littleEndian) { pcm.append(contentsOf: $0) }
            }
        } else { done = true }
        return nil
    }
}
