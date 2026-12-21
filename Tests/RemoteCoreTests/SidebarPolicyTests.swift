import Testing
@testable import RemoteCore

struct SidebarPolicyTests {
    private func label(_ title: String, description: String = "", help: String = "",
                       enabled: Bool = true, banner: Bool = true, sidebar: Bool = false,
                       expanded: Bool? = nil) -> SidebarPolicy.Label? {
        SidebarPolicy.classify(title: title, description: description, help: help,
                               enabled: enabled, inBanner: banner, inSidebar: sidebar,
                               expanded: expanded)
    }

    @Test func existingLaunchNamesInAnyAttribute() {
        #expect(label("打开 Skydive", help: "Skydive", banner: false, sidebar: true) == .launch)
        #expect(label("", description: "Open Skydive", banner: false, sidebar: true) == .launch)
        #expect(label("", help: "開啟 Skydive", banner: false, sidebar: true) == .launch)
        #expect(label("Open Skydive") == nil)
        #expect(label("Open Skydive", enabled: false, banner: false, sidebar: true) == nil)
        #expect(label("Open Skydive now", banner: false, sidebar: true) == nil)
    }

    @Test func directionalBannerButtons() {
        #expect(label("显示侧边栏", description: "显示侧边栏", expanded: false) == .show)
        #expect(label("隐藏侧边栏", expanded: false) == .hide)
        #expect(label("显示侧边栏", expanded: true) == nil)
        for name in ["展开侧边栏", "顯示側邊欄", "展開側邊欄", "Show Sidebar", "Expand sidebar"] {
            #expect(label("", description: name) == .show)
        }
        for name in ["收起侧边栏", "隱藏側邊欄", "收起側邊欄", "Hide Sidebar", "Collapse sidebar"] {
            #expect(label("", help: name, expanded: true) == .hide)
        }
    }

    @Test func ambiguousOrMisplacedButtonsCannotAct() {
        for title in ["", "Toggle Sidebar", "切换侧边栏", "Show Sidebar ", "请显示侧边栏"] {
            #expect(label(title, expanded: false) == nil)
        }
        #expect(label("Show Sidebar", description: "隐藏侧边栏") == nil)
        #expect(label("Show Sidebar", help: "Toggle Sidebar") == nil)
        #expect(label("Open Skydive", help: "Show Sidebar", banner: false, sidebar: true) == nil)
        #expect(label("Show Sidebar", enabled: false) == nil)
        #expect(label("Show Sidebar", banner: false) == nil)
        #expect(label("Hide Sidebar", banner: false, sidebar: true) == nil)
    }

    @Test func launchWinsAndShowRequiresEveryGuard() {
        func action(_ launches: Int = 0, shows: Int = 1, hides: Int = 0,
                    sidebar: Bool = false, single: Bool = true,
                    attempted: Bool = false) -> SidebarPolicy.Action {
            SidebarPolicy.decide(launches: launches, shows: shows, hides: hides,
                                 hasSidebar: sidebar, singleWindow: single, attempted: attempted)
        }
        #expect(action(1, hides: 1, sidebar: true, single: false, attempted: true) == .launch)
        #expect(action() == .show)
        #expect(action(2) == .wait)
        #expect(action(shows: 0) == .wait)
        #expect(action(shows: 2) == .wait)
        #expect(action(hides: 1) == .wait)
        #expect(action(sidebar: true) == .wait)
        #expect(action(single: false) == .wait)
        #expect(action(attempted: true) == .wait)
    }

    @Test func directLaunchDoesNotOwnTheSidebar() {
        let reveal = SidebarPolicy.Reveal<Int>()
        #expect(!reveal.attempted)
        #expect(reveal.window == nil)
        #expect(reveal.accepts(1, singleWindow: false))
        #expect(reveal.accepts(2, singleWindow: true))
        #expect(!reveal.mayRestore(2, singleWindow: true, shows: 0, hides: 1, hasSidebar: true))
    }

    @Test func failedRevealStillBindsWindowAndCannotRetryOrRestore() {
        var reveal = SidebarPolicy.Reveal<Int>()
        var presses = 0
        reveal.attempt(1) { presses += 1; return false }
        reveal.attempt(1) { presses += 1; return true }
        reveal.attempt(2) { presses += 1; return true }
        #expect(presses == 1)
        #expect(reveal.attempted)
        #expect(reveal.window == 1)
        #expect(reveal.accepts(1, singleWindow: true))
        #expect(!reveal.accepts(1, singleWindow: false))
        #expect(!reveal.accepts(2, singleWindow: true))
        #expect(!reveal.mayRestore(1, singleWindow: true, shows: 0, hides: 1, hasSidebar: true))
    }

    @Test func restoreRequiresUnambiguousExpandedStateInOriginalWindow() {
        var reveal = SidebarPolicy.Reveal<Int>()
        reveal.attempt(1) { true }
        reveal.attempt(2) { false }
        func restore(_ window: Int = 1, single: Bool = true, shows: Int = 0,
                     hides: Int = 1, sidebar: Bool = true) -> Bool {
            reveal.mayRestore(window, singleWindow: single, shows: shows,
                              hides: hides, hasSidebar: sidebar)
        }
        #expect(restore())
        #expect(!restore(2))
        #expect(!restore(single: false))
        #expect(!restore(shows: 1))
        #expect(!restore(hides: 0))
        #expect(!restore(hides: 2))
        #expect(!restore(sidebar: false))
    }
}
