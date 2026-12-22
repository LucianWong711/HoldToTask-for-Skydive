import AppKit
import RemoteCore
import ScreenCaptureKit
import Vision

/// The caller separately checks the launcher's AX state, the opt-in and the press.
/// All images and OCR results stay local to this request.
enum OverlayReader {
    // Run once off the main thread. No screen access is needed to load Vision.
    static func warmUp() {
        autoreleasepool {
            guard let canvas = bitmap(width: 512, height: 128) else { return }
            canvas.setFillColor(CGColor(gray: 0, alpha: 1))
            canvas.fill(CGRect(x: 0, y: 0, width: 512, height: 128))
            if let blank = canvas.makeImage() { _ = recognize(blank) }
        }
    }

    static func response(for target: Instance, expectedID: CGWindowID) async -> CaptionFrame? {
        guard #available(macOS 14.2, *) else { return nil }
        let bounds = CGDisplayBounds(CGMainDisplayID())
        guard (320...16384).contains(bounds.width), (200...16384).contains(bounds.height),
              let overlay = await window(for: target, bounds: bounds), overlay.windowID == expectedID else { return nil }
        let id = overlay.windowID
        // No display capture or fallback. Only one independently composited window.
        let filter = SCContentFilter(desktopIndependentWindow: overlay)
        let config = SCStreamConfiguration()
        let scale = min(2.0, 3840 / bounds.width, 2160 / bounds.height)
        config.width = Int(bounds.width * scale)
        config.height = Int(bounds.height * scale)
        config.capturesAudio = false
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.includeChildWindows = false
        config.shouldBeOpaque = false

        guard available(target, bounds),
              let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
              image.width == config.width, image.height == config.height,
              let current = await window(for: target, bounds: bounds), current.windowID == id,
              mostlyTransparent(image), available(target, bounds),
              let text = autoreleasepool(invoking: { recognize(image) }),
              let last = await window(for: target, bounds: bounds), last.windowID == id
        else { return nil }
        return text
    }

    private static func available(_ target: Instance, _ bounds: CGRect) -> Bool {
        !Task.isCancelled && CGPreflightScreenCaptureAccess()
            && CGDisplayBounds(CGMainDisplayID()) == bounds && Target.resolve(target)?.isHidden == false
    }

    private static func window(for target: Instance, bounds: CGRect) async -> SCWindow? {
        guard available(target, bounds),
              let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
              available(target, bounds) else { return nil }
        let matches = content.windows.filter { window in
            window.owningApplication?.processID == target.pid
                && window.owningApplication?.bundleIdentifier == Target.id
                && window.windowLayer == 102 && window.isOnScreen && window.frame == bounds
        }
        return matches.count == 1 ? matches.first : nil
    }

    private static func bitmap(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
    }

    // The observed overlay was 99% transparent. Reject opaque or busy frames before OCR.
    private static func mostlyTransparent(_ image: CGImage) -> Bool {
        guard let canvas = bitmap(width: 96, height: 54), let data = canvas.data else { return false }
        let rect = CGRect(x: 0, y: 0, width: 96, height: 54)
        canvas.clear(rect)
        canvas.draw(image, in: rect)
        return withExtendedLifetime(canvas) {
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            var clear = 0
            for i in stride(from: 3, to: 96 * 54 * 4, by: 4) where pixels[i] < 16 { clear += 1 }
            return clear * 100 >= 90 * 96 * 54
        }
    }

    // A persistent window with no glyphs can span multiple requests. Only an
    // unambiguously transparent surface can retire the previous receipt.
    private static func blank(_ image: CGImage) -> Bool {
        guard let canvas = bitmap(width: 320, height: 180), let data = canvas.data else { return false }
        let rect = CGRect(x: 0, y: 0, width: 320, height: 180)
        canvas.clear(rect)
        canvas.interpolationQuality = .high
        canvas.draw(image, in: rect)
        return withExtendedLifetime(canvas) {
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            for i in stride(from: 3, to: 320 * 180 * 4, by: 4) where pixels[i] >= 16 { return false }
            return true
        }
    }

    static func recognize(_ image: CGImage) -> CaptionFrame? {
        guard let first = lines(in: image) else { return nil }
        if first.isEmpty { return blank(image) ? CaptionFrame(.empty) : .uncertain }
        let direct = OverlayChoice.frame(first)
        guard !Task.isCancelled,
              first.contains(where: { $0.confidence < 0.95 }),
              first.allSatisfy({ $0.confidence >= 0.3 && $0.box.minY >= 0.01 }),
              let second = resizedLines(image, percent: 80) else { return direct }
        let joint = OverlayChoice.confirmedFrame(first, by: second)
        if joint == .uncertain, !Task.isCancelled, OverlayChoice.canRetryWords(first, second),
           let third = resizedLines(image, percent: 95) {
            return OverlayChoice.resolveWords(first, second, by: third)
        }
        guard joint == .uncertain, !Task.isCancelled, first.count == 1, second.count == 1,
              OverlayChoice.canRetryReceipt(first, second),
              let third = resizedLines(image, percent: 75) else { return joint }
        return OverlayChoice.receiptFrame(first, second, by: third)
    }

    private static func resizedLines(_ image: CGImage, percent: Int) -> [SubtitleLine]? {
        guard let canvas = bitmap(width: image.width * percent / 100, height: image.height * percent / 100)
        else { return nil }
        let area = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
        canvas.setFillColor(CGColor(gray: 0, alpha: 1))
        canvas.fill(area)
        canvas.interpolationQuality = .high
        canvas.draw(image, in: area)
        guard !Task.isCancelled, let rendered = canvas.makeImage() else { return nil }
        return lines(in: rendered)
    }

    private static func lines(in image: CGImage) -> [SubtitleLine]? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = false
        request.preferBackgroundProcessing = true
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
        } catch { return nil }
        guard let results = request.results else { return nil }
        guard results.count <= OverlayChoice.maximumLines else { return nil }
        var lines = [SubtitleLine]()
        for result in results {
            guard let best = result.topCandidates(1).first else { return nil }
            lines.append(SubtitleLine(best.string, confidence: best.confidence, box: result.boundingBox))
        }
        return lines
    }
}
