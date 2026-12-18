import CoreGraphics

/// Skydive's pointer and its drawing surface are both presented as AXSystemDialog.
/// A second full-display window has the same AX bounds as the caption surface.
/// Reconcile the whole set before deciding which window, if any, may supply captions.
enum LauncherSurfaces {
    struct Layer {
        let id: CGWindowID
        let level: Int
        let bounds: CGRect
    }
    enum Shape { case empty, image, other }
    struct Panel {
        let bounds: CGRect
        let shape: Shape
    }
    enum Match: Equatable { case accepted(CGWindowID?), blocked }

    static func match(_ panels: [Panel], layers: [Layer], display: CGRect) -> Match {
        guard !display.isEmpty, panels.count <= 3 else { return .blocked }
        func pointer(_ rect: CGRect) -> Bool {
            // The AX read and compositor snapshot may straddle a cursor move.
            rect.size == CGSize(width: 28, height: 40) && display.contains(rect)
        }
        var full = 0, cursors = 0
        for panel in panels {
            switch panel.shape {
            case .empty where panel.bounds == display: full += 1
            case .image where pointer(panel.bounds): cursors += 1
            default: return .blocked
            }
        }
        var byLevel: [Int: CGWindowID] = [:]
        var ids = Set<CGWindowID>()
        for layer in layers {
            switch layer.level {
            case 102, 106:
                guard layer.bounds == display else { return .blocked }
                full -= 1
            case 105:
                guard pointer(layer.bounds) else { return .blocked }
                cursors -= 1
            default: continue
            }
            guard layer.id != 0, ids.insert(layer.id).inserted,
                  byLevel[layer.level] == nil else { return .blocked }
            byLevel[layer.level] = layer.id
        }
        guard full == 0, cursors == 0 else { return .blocked }
        return .accepted(byLevel[102])
    }
}
