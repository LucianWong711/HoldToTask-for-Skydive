import CoreGraphics
import Testing
@testable import RemoteCore

struct LauncherSurfaceTests {
    private typealias Layer = LauncherSurfaces.Layer
    private typealias Panel = LauncherSurfaces.Panel
    private let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    private let pointer = CGRect(x: 720, y: 160, width: 28, height: 40)

    private func match(_ panels: [Panel], _ layers: [Layer]) -> LauncherSurfaces.Match {
        LauncherSurfaces.match(panels, layers: layers, display: display)
    }

    @Test func onlyLevel102CanSupplyTheCaptionWindow() {
        let pane = Panel(bounds: display, shape: .empty)
        let cursor = Panel(bounds: pointer.offsetBy(dx: 17, dy: 6), shape: .image)
        let caption = Layer(id: 41, level: 102, bounds: display)
        let cover = Layer(id: 42, level: 106, bounds: display)
        let arrow = Layer(id: 43, level: 105, bounds: pointer)
        let other = Layer(id: 44, level: 0, bounds: display)
        for mask in 0..<8 {
            var panels: [Panel] = []
            var layers = [other]
            if mask & 1 != 0 { panels.append(pane); layers.append(caption) }
            if mask & 2 != 0 { panels.append(pane); layers.append(cover) }
            if mask & 4 != 0 { panels.append(cursor); layers.append(arrow) }
            let expected: CGWindowID? = mask & 1 != 0 ? caption.id : nil
            #expect(match(panels, Array(layers.reversed())) == .accepted(expected))
        }
    }

    @Test func panelsAndLayersMustPairExactly() {
        let pane = Panel(bounds: display, shape: .empty)
        let cursor = Panel(bounds: pointer, shape: .image)
        let caption = Layer(id: 41, level: 102, bounds: display)
        let arrow = Layer(id: 43, level: 105, bounds: pointer)
        #expect(match([pane], []) == .blocked)
        #expect(match([], [arrow]) == .blocked)
        #expect(match([pane, cursor], [caption]) == .blocked)
        #expect(match([cursor], [arrow, caption]) == .blocked)
        #expect(match([pane], [Layer(id: 44, level: 104, bounds: display)]) == .blocked)
    }

    @Test func repeatedLevelsAreAmbiguousEvenWithMatchingPanels() {
        for level in [102, 105, 106] {
            let bounds = level == 105 ? pointer : display
            let pane = Panel(bounds: bounds, shape: level == 105 ? .image : .empty)
            let layers = [Layer(id: 41, level: level, bounds: bounds),
                          Layer(id: 42, level: level, bounds: bounds)]
            #expect(match([pane, pane], layers) == .blocked)
        }
    }

    @Test func onlyThePointerMayContainALeafImage() {
        for level in [102, 106] {
            let layer = Layer(id: 41, level: level, bounds: display)
            #expect(match([Panel(bounds: display, shape: .image)], [layer]) == .blocked)
            #expect(match([Panel(bounds: display, shape: .other)], [layer]) == .blocked)
        }
        let arrow = Layer(id: 43, level: 105, bounds: pointer)
        #expect(match([Panel(bounds: pointer, shape: .empty)], [arrow]) == .blocked)
        #expect(match([Panel(bounds: pointer, shape: .other)], [arrow]) == .blocked)
    }

    @Test func bothFullscreenBoundsMustEqualTheMainDisplay() {
        for level in [102, 106] {
            for bad in [display.offsetBy(dx: 1, dy: 0), display.insetBy(dx: 0, dy: 1)] {
                let pane = Panel(bounds: bad, shape: .empty)
                let layer = Layer(id: 41, level: level, bounds: bad)
                #expect(match([pane], [layer]) == .blocked)
                #expect(match([pane], [Layer(id: 41, level: level, bounds: display)]) == .blocked)
                #expect(match([Panel(bounds: display, shape: .empty)], [layer]) == .blocked)
            }
        }
    }

    @Test func movingPointerMustStayOnScreenAtItsOriginalSize() {
        for bad in [pointer.insetBy(dx: 1, dy: 0), pointer.insetBy(dx: 0, dy: 1),
                    pointer.offsetBy(dx: -721, dy: 0), pointer.offsetBy(dx: 0, dy: 881)] {
            let wrongAX = Panel(bounds: bad, shape: .image)
            let wrongLayer = Layer(id: 43, level: 105, bounds: bad)
            #expect(match([wrongAX], [Layer(id: 43, level: 105, bounds: pointer)]) == .blocked)
            #expect(match([Panel(bounds: pointer, shape: .image)], [wrongLayer]) == .blocked)
        }
    }
}
