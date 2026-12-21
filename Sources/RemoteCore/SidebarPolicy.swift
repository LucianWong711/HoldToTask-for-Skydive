/// The caller verifies the host, window, button role and ancestry before acting.
public enum SidebarPolicy {
    public enum Label: Equatable { case launch, show, hide }
    public enum Action: Equatable { case launch, show, wait }

    /// Keep one instance for the entire wake attempt, including retries.
    public struct Reveal<Window: Equatable> {
        public private(set) var window: Window?
        public var attempted: Bool { window != nil }
        private var succeeded = false

        public init() {}

        public mutating func attempt(_ window: Window, press: () -> Bool) {
            guard !attempted else { return }
            // A failed AX reply can still mean the button was pressed.
            self.window = window
            succeeded = press()
        }

        public func accepts(_ window: Window, singleWindow: Bool) -> Bool {
            guard let original = self.window else { return true }
            return singleWindow && original == window
        }

        public func mayRestore(_ window: Window, singleWindow: Bool, shows: Int,
                               hides: Int, hasSidebar: Bool) -> Bool {
            succeeded && accepts(window, singleWindow: singleWindow)
                && shows == 0 && hides == 1 && hasSidebar
        }
    }

    public static func classify(title: String, description: String, help: String,
                                enabled: Bool, inBanner: Bool, inSidebar: Bool,
                                expanded: Bool?) -> Label? {
        guard enabled else { return nil }
        var match: Label?
        for name in [title, description, help] where !name.isEmpty {
            let label: Label
            switch name {
            case "打开 Skydive", "Open Skydive", "開啟 Skydive":
                label = .launch
            case "显示侧边栏", "展开侧边栏", "顯示側邊欄", "展開側邊欄",
                 "Show Sidebar", "Show sidebar", "Expand Sidebar", "Expand sidebar":
                label = .show
            case "隐藏侧边栏", "收起侧边栏", "隱藏側邊欄", "收起側邊欄",
                 "Hide Sidebar", "Hide sidebar", "Collapse Sidebar", "Collapse sidebar":
                label = .hide
            case "Toggle Sidebar", "Toggle sidebar", "切换侧边栏", "切換側邊欄":
                return nil
            default:
                // The existing launch button can carry unrelated descriptive help.
                guard inSidebar else { return nil }
                continue
            }
            guard match == nil || match == label else { return nil }
            match = label
        }
        switch match {
        case .launch: return inSidebar ? .launch : nil
        case .show: return inBanner && !inSidebar && expanded != true ? .show : nil
        // Some hide buttons report the default AXExpanded=false even when open.
        case .hide: return inBanner && !inSidebar ? .hide : nil
        case nil: return nil
        }
    }

    public static func decide(launches: Int, shows: Int, hides: Int, hasSidebar: Bool,
                              singleWindow: Bool, attempted: Bool) -> Action {
        if launches == 1 { return .launch }
        guard launches == 0, shows == 1, hides == 0, !hasSidebar,
              singleWindow, !attempted else { return .wait }
        return .show
    }
}
