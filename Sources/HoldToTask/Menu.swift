import AppKit
import AVFoundation
import RemoteCore

private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

final class Menu: NSObject, NSApplicationDelegate {
    private let speaker = Speaker()
    private var control = Control()
    private var watch = ExitWatch()
    private var tracked: NSRunningApplication?
    private var item: NSStatusItem!
    private let traceStatus = CommandLine.arguments.contains("--field-trace")
    private let accessItem = NSMenuItem()
    private var setupTask: Timer?
    private var standbyTask: Timer?
    private var standbyReturn = StandbyReturn()
    private var needsFreshTurn = false
    private var restoreRead = true
    private var installed = false
    private let status = NSMenuItem()
    private let mode = NSMenuItem()
    private let check = NSMenuItem()
    private let keysItem = NSMenuItem()
    private let homeItem = NSMenuItem()
    private let liveItem = NSMenuItem()
    private let readItem = NSMenuItem()
    private var timers = [Timer]()
    private var observers = [(NotificationCenter, NSObjectProtocol)]()
    private var observingKeys = false
    private var homeOnly = false
    private var live = false
    private var captions = false
    private let relay = AudioRelay()
    private let stream = StreamTail()
    private var questions = PromptQueue()
    private var feedback = TaskFeedback()
    private var endGrace: TimeInterval?
    private var completionSound = false
    private var reading = false
    private var pendingReplay = false
    private var activePrompt: String?
    private var lastCapture = 0.0
    private var wake = VoiceWake()
    private var wakePause = WakePause()
    private var awaitingLatePause = false
    private var resumeEnabled = UserDefaults.standard.bool(forKey: "ResumeIncludedOnWake")
    private var preferOverlay = UserDefaults.standard.bool(forKey: "ReadOverlayOnVoice")
    private let resumeItem = NSMenuItem()
    private let overlayItem = NSMenuItem()
    private var useOverlay = false
    private var overlayTask: Task<Void, Never>?
    private var overlayID: CGWindowID?
    private var replies = ReplyQueue()
    private var overlayGeneration = 0
    private var overlayTime: TimeInterval = 0
    private var recovery = InputRecovery()
    private var automaticSession = false
    private var testedListener = false
    private var lookup: WakeLookup?
    private var background = BackgroundWake()
    private var probingBackground = false
    private var lastDispatch: Int?
    private var launchEpoch = 0
    private var quitEpoch = 0
    private var captionToken = 0
    private var appVerified = false
    private var quittingSound = false
    private var lastExitCue: TimeInterval = -.infinity
    private lazy var keys = BridgeKeys { [weak self] in self?.key($0) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: "local.holdtotask.controller")
        guard existing.count <= 1 else { NSApp.terminate(nil); return }
        appVerified = Target.check
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName:"waveform.circle", accessibilityDescription:"HoldToTask")
        item.button?.toolTip = "HoldToTask · RC003"
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ selector: Selector? = nil, _ entry: NSMenuItem = NSMenuItem()) {
            entry.title = title
            entry.target = self
            entry.action = selector
            entry.isEnabled = selector != nil
            menu.addItem(entry)
        }
        add("HoldToTask     ·     0.3.0     ·     RC003")
        add("退出提示已开启", nil, status)
        add("正在检查环境", nil, mode)
        add("", nil, check)
        menu.addItem(.separator())
        add("试听任务完成音", #selector(previewComplete))
        add("试听退出音", #selector(previewExit))
        add("刷新环境检查", #selector(refresh))
        menu.addItem(.separator())
        add("检查并申请控制权限…", #selector(prepareAccess), accessItem)
        add("检测遥控器按键", #selector(toggleKeys), keysItem)
        add("仅启用主页键退出", #selector(toggleHome), homeItem)
        add("原生语音联调…", #selector(toggleLive), liveItem)
        add("朗读 Skydive 回答和提问", #selector(toggleRead), readItem)
        add("重读本轮回复", #selector(replay))
        add("唤醒时恢复套餐内语音", #selector(toggleResume), resumeItem)
        resumeItem.state = resumeEnabled ? .on : .off
        add("识别独立字幕中的回答和提问…", #selector(toggleOverlay), overlayItem)
        overlayItem.state = preferOverlay ? .mixed : .off
        menu.addItem(.separator())
        add("退出 Skydive", #selector(quitTarget))
        add("关闭 HoldToTask", #selector(stop))
        item.menu = menu
        refresh()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observe(workspace, name) { [weak self] in self?.pollTarget() }
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.screensDidSleepNotification] {
            observe(workspace, name) { [weak self] in self?.systemPause() }
        }
        observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) {
            [weak self] in self?.systemPause()
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            observe(workspace, name) { [weak self] in self?.desktopReturned() }
        }
        observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) {
            [weak self] in self?.desktopReturned()
        }
        schedule(0.55) { [weak self] in
            guard let self else { return }
            // Screen wake can precede login by minutes. Keep checking while
            // suspended, even when the unlock notification was missed.
            if self.standbyReturn.pending { self.desktopReturned() }
            else if (self.live || self.captions) && !self.atDesktop { self.systemPause() }
            self.pollTarget()
        }
        trace("辅助功能 \(AXIsProcessTrusted()) · 输入监控 \(CGPreflightListenEventAccess()) · 麦克风 \(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)")
        trace("唤醒恢复 \(resumeEnabled) · 独立字幕偏好 \(preferOverlay)")
        if preferOverlay { trace("独立窗口权限 \(CGPreflightScreenCaptureAccess())") }
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        installed = [NSHomeDirectory() + "/Applications/HoldToTask.app",
                         "/Applications/HoldToTask.app"].contains(path)
        switch Startup.select(arguments: CommandLine.arguments, installed: installed, optedIn: directStandby) {
        case .menuCheck:
            print("菜单已构建，默认未开启按键、辅助功能读取和语音转发")
            NSApp.terminate(nil)
        case .prepareAccess:
            DispatchQueue.main.async { [weak self] in self?.prepareAccess() }
        case .standby:
            beginStandby()
        case .confirm:
            DispatchQueue.main.async { [weak self] in self?.toggleLive() }
        case .idle: break
        }
    }

    // A command-line default must never substitute for the user's saved choice.
    private var directStandby: Bool {
        let domain = UserDefaults.standard.persistentDomain(forName: "local.holdtotask.controller")
        return domain?["DirectStandbyEnabled"] as? Bool == true
    }

    private func systemPause() {
        relay.setOpen(false)
        // Preserve only the mode. A running target or an interrupted press
        // must not suppress return to standby, or carry audio across a lock.
        var intent = standbyReturn
        intent.pause(optedIn: installed && directStandby,
                     eligible: !homeOnly && !observingKeys && setupTask == nil,
                     ready: live || standbyTask != nil)
        if live { restoreRead = captions }
        suspend()
        needsFreshTurn = true
        lastDispatch = nil
        if control.clearSuspendedLaunch() { launchEpoch &+= 1 }
        wakePause = WakePause()
        awaitingLatePause = false
        interruptionPress = nil
        endGrace = nil
        stableInputSince = nil
        lastNativeMic = -.infinity
        lastListening = -.infinity
        standbyReturn = intent
        if intent.pending { trace("系统暂停 · 等待返回桌面") }
    }

    private func desktopReturned() {
        guard standbyReturn.pending else { return }
        let idle = !live && !captions && !observingKeys && !homeOnly && !control.held
            && standbyTask == nil && setupTask == nil
        let optedIn = installed && directStandby
        let active = atDesktop && control.quitting == nil
        guard standbyReturn.takeIfReady(optedIn: optedIn, atDesktop: active, idle: idle, now: now) else { return }
        trace("返回桌面 · 重新检查待命条件")
        beginStandby()
    }

    private func cancelStandby() {
        standbyReturn.cancel()
        standbyTask?.invalidate()
        standbyTask = nil
    }

    private func beginStandby() {
        let deadline = now + 90
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] timer in
            guard let self, self.standbyTask === timer else { timer.invalidate(); return }
            guard self.directStandby else { self.cancelStandby(); return }
            guard self.atDesktop else {
                self.systemPause()
                return
            }
            let permitted = AXIsProcessTrusted() && CGPreflightListenEventAccess()
                && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            let busy = self.control.held || self.control.quitting != nil || self.observingKeys
                || self.homeOnly || self.setupTask != nil
            let healthy = self.relay.isRunning && self.relay.healthy && Target.bridge
            switch Startup.step(expired: now >= deadline, permitted: permitted, busy: busy,
                                active: self.live, healthy: healthy) {
            case .wait:
                self.report("等待当前用户登录及控制权限")
            case .start:
                self.startLive(automatic: true)
            case .retry:
                self.disableLive()
                self.report("等待桥接与虚拟音频稳定")
            case .ready:
                self.cancelStandby()
                self.report("遥控器待命 · 按住语音键")
                if self.traceStatus && !self.testedListener && self.control.app == nil &&
                    Target.running.isEmpty && !self.control.held && !self.relay.isOpen &&
                    self.keys.disableOwnTapForTest() {
                    self.testedListener = true
                    self.trace("实机自检 · 已停用本进程的按键监听")
                }
            case .end:
                self.cancelStandby()
                if !busy && (!permitted || !self.live || !healthy) {
                    self.suspend()
                    self.report("未能自动待命，请检查权限、桥接和音频设备")
                }
            }
        }
        standbyTask = timer
        RunLoop.main.add(timer, forMode: .common)
        timer.fire()
    }
    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         handler: @escaping () -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { _ in handler() }))
    }
    @discardableResult
    private func schedule(_ interval: TimeInterval, _ block: @escaping () -> Void) -> Timer {
        let t = Timer(timeInterval: interval, repeats: true) { _ in block() }
        timers.append(t)
        RunLoop.main.add(t, forMode: .common)
        return t
    }
    // Only controller status labels are printable. Never include AX text, input
    // events from other devices, audio, or individual device identifiers.
    private func trace(_ message: String) {
        if traceStatus { print(String(format: "%.2f", now), message); fflush(stdout) }
    }
    @objc private func prepareAccess() {
        cancelStandby()
        guard !live, !homeOnly, !observingKeys, setupTask == nil else { return }
        let deadline = now + 180
        var askedForKeys = false
        var askedForAudio = false
        var askedForAccessibility = false
        var askedForOverlay = false
        let task = Timer(timeInterval: 0.8, repeats: true) { [weak self] t in
            guard let self, self.setupTask === t, now < deadline, !self.live,
                  !self.homeOnly, !self.observingKeys else {
                t.invalidate(); self?.setupTask = nil; return
            }
            if !AXIsProcessTrusted() {
                self.report("请在系统设置中为 HoldToTask 开启辅助功能")
                if !askedForAccessibility {
                    askedForAccessibility = true
                    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
                    _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
                }
                return
            }
            if !CGPreflightListenEventAccess() {
                self.report("请在系统设置中为 HoldToTask 开启输入监控")
                if !askedForKeys { askedForKeys = true; _ = CGRequestListenEventAccess() }
                return
            }
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .notDetermined:
                self.report("请允许 HoldToTask 读取虚拟音频输入")
                if !askedForAudio {
                    askedForAudio = true
                    AVCaptureDevice.requestAccess(for: .audio) { _ in }
                }
                return
            case .authorized:
                if self.preferOverlay && !CGPreflightScreenCaptureAccess() {
                    self.report("请为 HoldToTask 开启屏幕录制，以读取独立字幕层")
                    if !askedForOverlay {
                        askedForOverlay = true
                        _ = CGRequestScreenCaptureAccess()
                    }
                    return
                }
                self.report("控制和音频权限已就绪 · 尚未开启联调")
            default:
                self.report("请在麦克风设置中允许 HoldToTask 访问音频")
            }
            t.invalidate()
            self.setupTask = nil
        }
        setupTask = task
        RunLoop.main.add(task, forMode: .common)
        task.fire()
    }
    private func report(_ message: String) {
        if status.title != message { trace(message) }
        status.title = message
        item?.button?.toolTip = message
    }
    @objc private func refresh() {
        appVerified = Target.check
        pollTarget()
        check.title = AudioCheck.read(pid: control.app?.pid).summary
        if !appVerified { report("未找到可验证的 Skydive") }
    }

    /// A missing window or a hidden Dock icon is not process termination.
    private func pollTarget() {
        let list = Target.running
        let instances = list.compactMap(Target.instance)
        guard appVerified, instances.count == list.count, instances.count <= 1 else {
            // A terminating signed process can lose its code handle just
            // before Workspace drops it. Keep the gate closed; do not grant
            // the disappearing target any new action or infer termination.
            if appVerified, let closing = control.quitting, let tracked,
               list.count == 1, list.first == tracked, instances.isEmpty,
               closing.pid == tracked.processIdentifier, closing.launch == tracked.launchDate {
                relay.setOpen(false)
                return
            }
            if live {
                if !recovery.pending { inputFailed("Skydive 实例核验失败") }
            } else if captions { trace("Skydive 实例核验失败"); suspend() }
            mode.title = "目标不明确，暂停控制"
            return
        }
        if let candidate = list.first { tracked = candidate }
        let seen = watch.inspect(instances, terminated: tracked?.isTerminated == true, now: now)
        if seen != control.app {
            if seen == nil { tracked = nil }
            // A late process appearance can satisfy the current hold. Revoke
            // the pending click without cancelling that hold's mic checks.
            background.reset()
            lookup?.cancel()
            lookup = nil
            launchEpoch &+= 1
            quitEpoch &+= 1
            clearPrompts()
            feedback.reset()
            replies.clear()
            perform(control.observe(seen))
            if seen != nil { report("已检测到 Skydive") }
        }
        mode.title = (seen == nil ? "等待 Skydive" : "Skydive 运行中")
            + (recovery.pending ? "  ·  等待恢复" : live ? "  ·  原生语音联调" : homeOnly ? "  ·  仅主页键" : observingKeys ? "  ·  按键检测" : "")
        if speaker.busy { speaker.verifyRoute() }
        if captions && !live { readState() }
    }
    @objc private func previewComplete() { preview("complete") }
    @objc private func previewExit() { preview("exit") }
    private func preview(_ name: String) {
        guard !live, !control.held, control.app == nil, Target.running.isEmpty else {
            report("请在 Skydive 关闭、未联调时试听"); return
        }
        speaker.play(name) { [weak self] ok in
            self?.report(ok ? "试听结束" : "未播放，请检查内建扬声器和静音状态")
        }
    }

    private var fast: Timer?
    private func disableLive() {
        recovery.reset()
        automaticSession = false
        feedback.reset()
        replies.clear()
        useOverlay = false
        overlayItem.state = preferOverlay ? .mixed : .off
        fast?.invalidate()
        fast = nil
        timers.removeAll { !$0.isValid }
        live = false
        liveItem.state = .off
        relay.setOpen(false)
        relay.stop()
        stream.close()
        stopKeys()
        clearPrompts()
    }
    private func stopKeys() {
        withdrawLookup()
        wake.reset(&control)
        keys.stop()
        observingKeys = false
        homeOnly = false
        keysItem.state = .off
        homeItem.state = .off
        perform(control.interrupt())
        _ = control.up()
    }
    private func resetOverlay() {
        overlayGeneration &+= 1
        overlayTask?.cancel()
        overlayTask = nil
        overlayID = nil
        overlayTime = 0
    }
    private func clearPrompts() {
        resetOverlay()
        captionToken &+= 1
        activePrompt = nil
        pendingReplay = false
        questions.clear()
    }
    private func suspend() {
        cancelStandby()
        setupTask?.invalidate()
        setupTask = nil
        captions = false
        useOverlay = false
        overlayItem.state = preferOverlay ? .mixed : .off
        readItem.state = .off
        disableLive()
        report("已暂停按键、朗读和转发")
    }
    @objc private func toggleKeys() {
        cancelStandby()
        guard !live else { report("请先关闭原生语音联调"); return }
        if observingKeys { stopKeys(); report("按键检测已停止"); return }
        if homeOnly { stopKeys() }
        guard keys.start() else { report("按键检测需要辅助功能和输入监控权限"); return }
        observingKeys = true
        keysItem.state = .on
        report("按键检测中 · 不控制 Skydive")
    }
    @objc private func toggleHome() {
        cancelStandby()
        guard !live else { report("联调模式已启用主页键"); return }
        if homeOnly { stopKeys(); report("主页键控制已关闭"); return }
        if observingKeys { stopKeys() }
        guard appVerified, keys.start() else {
            report("请检查 Skydive、辅助功能和输入监控权限"); return
        }
        homeOnly = true
        homeItem.state = .on
        report("主页键可退出 Skydive · 不开启语音")
    }
    @objc private func toggleLive() {
        cancelStandby()
        if live { disableLive(); report("已停止转发，Skydive 可单独退出"); return }
        startLive(automatic: false)
    }
    private func startLive(automatic: Bool) {
        guard !live else { return }
        refresh()
        if automatic && standbyTask == nil { return }
        let route = AudioCheck.read(pid: control.app?.pid)
        guard appVerified, Target.bridge, AudioRelay.routeAvailable,
              route.loopbackDefault || route.appUsesLoopback, route.speakerReady else {
            report("请检查桥接、两路回环、16ch 输入及内建扬声器"); return
        }
        if !automatic {
            let alert = NSAlert()
            alert.messageText = "启用本次原生语音联调？"
            alert.informativeText = """
            桥接输出须独占 BlackHole 2ch，2ch 和 16ch 采样率须相同，建议均为 48 kHz。
            控制器只把本轮声音转给 BlackHole 16ch，其他使用 16ch 输入的应用也可能听到。
            按住语音键会将 ChatGPT 切到前台，将指针移到核验过的 Skydive 按钮并点击一次。操作期间请勿移动鼠标。接通可能使用额度。主页键会退出 Skydive。
            \(resumeEnabled ? "唤醒时遇到可核实的套餐余量暂停，将尝试恢复一次语音。" : "语音暂停时需手动恢复。")
            \(preferOverlay ? "已选独立字幕识别。松手后在本机识别并朗读 Skydive 的回复。附近的人也可能听到内容。" : "独立字幕识别默认关闭。")
            若刚打开的是文字输入框，持续按住会尝试按一次「Speak to Skydive」。只在确认聆听后送音。
            需辅助功能、输入监控及麦克风权限。只读取桥接日志新增的语音状态，数据不保存。
            """
            alert.addButton(withTitle: "启用联调")
            alert.addButton(withTitle: "取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        guard atDesktop else { systemPause(); return }
        if observingKeys || homeOnly { stopKeys() }
        guard keys.start() else { report("请检查辅助功能和输入监控权限"); return }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            keys.stop()
            if automatic { return }
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                DispatchQueue.main.async { self?.report("授权完成后请重新启用联调") }
            }
            return
        }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, stream.begin(), relay.start() else {
            disableLive(); report("请检查麦克风权限、桥接日志及两路回环设备"); return
        }
        live = true
        automaticSession = automatic
        liveItem.state = .on
        fast = schedule(0.06) { [weak self] in self?.tick() }
        if (automatic ? restoreRead : CommandLine.arguments.contains("--read-questions")) && !captions {
            toggleRead()
        }
        if captions && preferOverlay && !useOverlay && CGPreflightScreenCaptureAccess() {
            enableOverlay()
        }
        report(automatic ? "正在核对遥控器音频通道" : "原生语音联调中 · 按住语音键")
    }

    @objc private func toggleResume() {
        wakePause = WakePause()
        resumeEnabled.toggle()
        UserDefaults.standard.set(resumeEnabled, forKey: "ResumeIncludedOnWake")
        resumeItem.state = resumeEnabled ? .on : .off
        report(resumeEnabled ? "已允许唤醒时恢复套餐内语音" : "需要手动恢复暂停")
    }
    private func enableOverlay() {
        if !captions { toggleRead() }
        guard captions, CGPreflightScreenCaptureAccess() else { return }
        useOverlay = true
        overlayItem.state = .on
        trace("独立字幕识别已开启")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            OverlayReader.warmUp()
            DispatchQueue.main.async { [weak self] in self?.trace("本地识别预热结束") }
        }
    }
    @objc private func toggleOverlay() {
        if useOverlay || preferOverlay {
            if !completionSound && !quittingSound { speaker.cancel() }
            feedback.invalidate()
            replies.clear()
            useOverlay = false
            preferOverlay = false
            UserDefaults.standard.set(false, forKey: "ReadOverlayOnVoice")
            overlayItem.state = preferOverlay ? .mixed : .off
            clearPrompts()
            report("已关闭独立字幕识别")
            return
        }
        let alert = NSAlert()
        alert.messageText = "只识别 Skydive 的独立透明字幕层？"
        alert.informativeText = "需要 macOS 屏幕录制权限。仅在松手后检查匹配的 Skydive 窗口，不读取桌面和其他应用，不保存图片或文字。同一轮自动朗读一次。会过滤部分敏感信息，但不能识别所有隐私内容，附近的人也可能听到回复。"
        alert.addButton(withTitle: "随语音控制开启")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            report("未取得屏幕录制权限，无法识别独立字幕")
            return
        }
        preferOverlay = true
        UserDefaults.standard.set(true, forKey: "ReadOverlayOnVoice")
        if live { enableOverlay() }
        else { overlayItem.state = .mixed; report("下次启用语音控制时同步识别独立字幕") }
    }
    @objc private func toggleRead() {
        guard !captions else {
            feedback.invalidate()
            replies.clear()
            captions = false
            useOverlay = false
            preferOverlay = false
            UserDefaults.standard.set(false, forKey: "ReadOverlayOnVoice")
            overlayItem.state = preferOverlay ? .mixed : .off
            readItem.state = .off
            if !completionSound && !quittingSound { speaker.cancel() }
            clearPrompts()
            report("回复朗读已关闭")
            return
        }
        guard AXIsProcessTrusted(), appVerified else {
            report("请检查辅助功能权限和 Skydive 安装"); return
        }
        captions = true
        readItem.state = .on
        report("Skydive 回复朗读已开启")
    }
    @objc private func replay() {
        guard captions, let target = control.app, !control.held, !completionSound,
              !quittingSound, !relay.isOpen, control.quitting == nil else { return }
        if live {
            if let words = replies.replay(target, press: control.press, at: now) {
                sayReply(words, target: target, press: control.press, replay: true)
            }
            return
        }
        pendingReplay = true
        readState()
    }
    @objc private func quitTarget() {
        withdrawLookup()
        feedback.reset()
        replies.clear()
        wakePause = WakePause()
        wake.reset(&control)
        pollTarget()
        if control.app == nil && Target.running.isEmpty { report("未检测到正在运行的 Skydive") }
        perform(control.quit())
    }
    private func key(_ event: BridgeKeyEvent) {
        guard atDesktop else { systemPause(); return }
        if event == .lost {
            if live { inputFailed("按键监听失效") }
            else { suspend(); report("按键监听失效，请重新启用") }
            return
        }
        if homeOnly {
            if event == .quit { quitTarget() }
            return
        }
        if observingKeys {
            switch event {
            case .down: report("检测到 F13 按住")
            case .up: report("检测到 F13 松开")
            case .quit: report("检测到 F14 主页键")
            case .replay: report("检测到 F15 菜单键")
            case .lost: break
            }
            return
        }
        guard live else { return }
        if recovery.pending {
            if event == .quit { quitTarget() }
            return
        }
        cancelStandby()
        switch event {
        case .down:
            // Stop the old utterance before any route checks, even if the
            // next hold cannot open the audio gate.
            if !control.held && !quittingSound {
                replies.clear(keepFingerprint: true)
                clearPrompts()
                completionSound = false
                speaker.cancel()
            }
            pollTarget()
            guard live, !recovery.pending else { return }
            guard relay.isRunning else { inputFailed("回环已停止"); return }
            let route = AudioCheck.read(pid: control.app?.pid)
            guard live, !control.held, appVerified, relay.healthy, route.speakerReady,
                  route.loopbackDefault || route.appUsesLoopback else {
                report("音频通路未通过检查，请松开后重试"); return
            }
            wakePause = WakePause()
            awaitingLatePause = false
            stableInputSince = nil
            lastNativeMic = -.infinity
            lastListening = -.infinity
            feedback.invalidate()
            endGrace = nil
            completionSound = false
            stream.down(at: now)
            report("请持续按住，正在核验遥控器语音流")
            perform(wake.down(&control, at: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)))
            let n = control.press
            lastDispatch = nil
            background.begin(control.app, press: n)
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
                guard let self, self.control.press == n, self.control.phase == .waiting else { return }
                if self.lookup != nil {
                    self.withdrawLookup()
                    self.report("唤醒等待已结束，请松开再按")
                    return
                }
                self.perform(self.control.waitExpired(n))
                if self.lastDispatch == n, self.control.app == nil {
                    self.report("已发送唤醒请求，未检测到 Skydive 启动")
                }
            }
        case .up:
            withdrawLookup()
            wakePause = WakePause()
            stream.up()
            let phase = control.phase
            if let target = control.app, phase == .talking ||
                (phase == .cancelled && interruptionPress == control.press && now <= (endGrace ?? 0)) {
                feedback.released(target, press: control.press, at: now)
                if captions { replies.release(target, press: control.press, at: now) }
                trace("本轮已松手，核验任务回执")
            } else { feedback.invalidate() }
            endGrace = nil
            if phase == .cancelled && interruptionPress == control.press {
                speaker.cancel()
                interruptionPress = nil
                if control.app != nil && control.quitting == nil { report("送音已关闭 · 会话保留") }
            }
            wake.reset(&control)
            perform(control.up())
            if !relay.isRunning { inputFailed("回环已停止") }
            else if phase == .waiting && control.app == nil { report("已松开 · 未送音") }
            else if phase != .cancelled && control.app != nil && control.quitting == nil {
                report("送音已关闭 · 会话保留")
            }
        case .quit: quitTarget()
        case .replay: replay()
        case .lost: break
        }
    }

    private var lastInputCheck = 0.0
    private var interruptionPress: Int?
    private func warnIfStillHeld(_ press: Int) {
        // The Bluetooth STOP receipt can precede the keyboard release.
        // Close immediately, but allow that release to cancel the warning.
        interruptionPress = press
        endGrace = now + 0.45
        report("语音流已结束 · 送音已关闭")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, self.live, self.control.press == press, self.control.held,
                  self.control.phase == .cancelled, self.control.quitting == nil,
                  self.control.app != nil, self.interruptionPress == press,
                  !self.quittingSound, !self.relay.isOpen else { return }
            self.report("收音中断，请松开再按住")
            self.speaker.ask("收音中断，请松开再按住。")
        }
    }
    private var lastListening = 0.0
    private var stableInputSince: TimeInterval?
    private var lastNativeMic = -Double.infinity

    // Keep the user's live selection and caption preferences, but never the
    // old press, a pending AX action, an open audio lease or a stream receipt.
    private func inputFailed(_ reason: String) {
        guard live else { return }
        relay.setOpen(false)
        recovery.lost(at: now)
        cancelStandby()
        stopKeys()
        stream.close()
        relay.stop()
        wakePause = WakePause()
        awaitingLatePause = false
        interruptionPress = nil
        endGrace = nil
        feedback.reset()
        replies.clear()
        clearPrompts()
        report(reason + " · 已停止送音，正在自动恢复")
    }

    private var atDesktop: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["kCGSSessionOnConsoleKey"] as? Bool == true &&
            session?["CGSSessionScreenIsLocked"] as? Bool != true &&
            CGDisplayIsAsleep(CGMainDisplayID()) == 0
    }

    private func recoverInput() {
        let step = recovery.step(at: now)
        guard step != .wait else { return }
        guard !automaticSession || (installed && directStandby) else { suspend(); return }
        guard atDesktop else { systemPause(); return }
        let targetSafe = control.app.map { Target.resolve($0) != nil } ?? Target.running.isEmpty
        appVerified = Target.check
        guard targetSafe, appVerified, AXIsProcessTrusted(), CGPreflightListenEventAccess() else {
            keys.stop()
            stream.close()
            relay.stop()
            report("等待 Skydive 实例和控制权限恢复")
            return
        }
        // Home can still close an existing session while audio is unavailable.
        guard keys.start() else {
            stream.close()
            relay.stop()
            report("等待按键监听恢复")
            return
        }
        let route = AudioCheck.read(pid: control.app?.pid)
        guard Target.bridge, route.speakerReady, route.loopbackDefault || route.appUsesLoopback,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              AudioRelay.routeAvailable else {
            stream.close()
            relay.stop()
            report("等待桥接、音频通路和麦克风权限恢复")
            return
        }
        switch step {
        case .reconnect:
            if stream.begin(), relay.start() {
                recovery.started(at: now)
                report("监听已重建，正在核对音频通道")
                return
            }
        case .verify:
            // Seek to EOF again. No receipt from the recovery window can
            // qualify a later hold, even if the user pressed during startup.
            if relay.isRunning, relay.healthy, !relay.isOpen, stream.begin() {
                recovery.reset()
                report("遥控器监听已恢复 · 请重新按住语音键")
                return
            }
        case .wait: return
        }
        stream.close()
        relay.stop()
        report("正在等待桥接与虚拟音频稳定")
    }

    private func tick() {
        guard live else { return }
        if control.held && !atDesktop { systemPause(); return }
        if recovery.pending { recoverInput(); return }
        guard relay.isRunning else { inputFailed("回环已停止"); return }
        if recovery.stalled(healthy: relay.healthy, at: now) {
            inputFailed("回环长时间无响应"); return
        }
        guard stream.poll(at: now) else { inputFailed("语音状态监听中断"); return }
        if lookup != nil && (!stream.witness.active || !relay.sourceActive) {
            withdrawLookup()
            report("语音流已断开，请松开再按")
        }
        if control.phase == .waiting {
            let signal = relay.signalTime
            let effects = wake.poll(control, at: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW),
                                    stream: stream.witness.active,
                                    exclusiveWriter: relay.sourceActive && !relay.isOpen, signal: signal)
            if let target = control.app, lookup == nil, !probingBackground,
               background.needsCheck(target: target, press: control.press, at: now),
               heldForLaunch(control.press) {
                checkBackground(target, press: control.press)
            }
            if !effects.isEmpty {
                guard AudioCheck.read(pid: nil).speakerReady else {
                    perform(control.launchFailed())
                    report("请检查内建扬声器，松开后重试")
                    return
                }
                report("遥控器收音已确认，正在唤醒 Skydive")
                perform(effects)
            }
        }
        if control.phase == .talking {
            guard now - lastListening < 0.45 else {
                perform(control.interrupt())
                report("聆听控件核验超时，已停止送音")
                return
            }
            guard stream.witness.active, relay.sourceActive,
                  control.phase != .talking || relay.isOpen else {
                let stoppedDuringSpeech = control.phase == .talking && !stream.witness.active
                perform(control.interrupt())
                if stoppedDuringSpeech { warnIfStillHeld(control.press) }
                else { report("声音中断，请松开后重试") }
                return
            }
            if now - lastInputCheck > 0.14 {
                lastInputCheck = now
                guard let app = control.app, routeReady(app) else {
                    if recheckLaunchPause() { return }
                    perform(control.interrupt())
                    report("输入设备变化，已停止送音")
                    return
                }
            }
        }
        readState()
    }

    private func routeReady(_ target: Instance) -> Bool {
        guard Target.resolve(target) != nil else { return false }
        let a = AudioCheck.read(pid: target.pid)
        return a.speakerReady && (a.appUsesLoopback ||
            (now - lastNativeMic < 0.75 && a.loopbackDefault && AudioCheck.systemCaptureOnLoopback()))
    }

    private func recheckLaunchPause() -> Bool {
        guard resumeEnabled, let target = control.app, control.phase == .talking,
              wakePause.inScope(press: control.press, target: target, at: now) else { return false }
        perform(control.awaitWakePause(target))
        stableInputSince = nil
        awaitingLatePause = true
        report("已关闭送音，核对唤醒后的用量提示")
        return true
    }

    private func readState() {
        guard !live || !needsFreshTurn || control.held else { return }
        guard !reading, control.quitting == nil, let target = control.app, !quittingSound,
              (live && (control.phase == .waiting || control.phase == .talking))
                || ((captions || live) && !control.held && !completionSound) else { return }
        let delay = control.held ? (control.phase == .waiting ? 0.075 : 0.16) : 0.45
        guard now - lastCapture >= delay else { return }
        lastCapture = now
        let token = captionToken
        let n = control.press
        let held = control.held
        reading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let (snapshot, retried) = held ? CaptionProbe.readForHold(pid: target.pid)
                                           : (CaptionProbe.read(pid: target.pid), false)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reading = false
                guard token == self.captionToken, target == self.control.app,
                      n == self.control.press, held == self.control.held, self.control.quitting == nil,
                      Target.resolve(target) != nil, now - self.lastCapture < 0.6 else { return }
                if retried { self.trace(snapshot.readable ? "复查已读到语音控件" : "复查仍未读到语音控件") }
                self.handle(snapshot, target: target, press: n)
            }
        }
    }

    private func handle(_ snapshot: CaptionSnapshot, target: Instance, press: Int) {
        if live && control.held {
            if snapshot.blocked && snapshot.prompt == CaptionProbe.voiceFailureReminder {
                wakePause = WakePause()
                awaitingLatePause = false
                stableInputSince = nil
                lastNativeMic = -.infinity
                lastListening = 0
                if control.phase == .talking { perform(control.interrupt()) }
                relay.setOpen(false)
                report("Skydive 语音未启动，请退出后重试")
                if captions { present(CaptionProbe.voiceFailureReminder) }
                return
            }
            lastNativeMic = snapshot.nativeLauncher && snapshot.listening && !snapshot.blocked ? now : -.infinity
            let route = routeReady(target)
            if snapshot.nativeLauncher && !snapshot.blocked && route && stream.witness.active && relay.sourceActive {
                if stableInputSince == nil { stableInputSince = now }
            } else { stableInputSince = nil }
            let stableInput = stableInputSince.map { now - $0 >= 0.10 } ?? false
            let listening = snapshot.readable && !snapshot.blocked && snapshot.listening
                && (!snapshot.nativeLauncher || stableInput)
            lastListening = listening ? now : 0
            if control.phase == .talking && !listening {
                if recheckLaunchPause() { return }
                trace("收音核验中断 · 控件可读 \(snapshot.readable) · 聆听 \(snapshot.listening) · 暂停或弹窗 \(snapshot.blocked) · 原生 \(snapshot.nativeLauncher) · 路由 \(route) · 语音流 \(stream.witness.active) · 桥接 \(relay.sourceActive)")
                perform(control.interrupt())
                report("未确认 Skydive 在聆听")
                return
            }
            if control.phase == .waiting {
                if wakePause.startVoice(press: press, target: target, at: now,
                    snapshot: snapshot, inputActive: route || awaitingLatePause,
                    heldStream: stream.witness.active && relay.sourceActive && !relay.isOpen) {
                    guard heldForLaunch(press), !AudioCheck.read(pid: target.pid).appUsesLoopback,
                          Target.resolve(target) != nil,
                          let mic = CaptionProbe.initialMicrophone(pid: target.pid),
                          Target.resolve(target) != nil, heldForLaunch(press) else {
                        trace("未核实初始语音按钮，不操作")
                        return
                    }
                    let status = AXUIElementPerformAction(mic, kAXPressAction as CFString)
                    trace(status == .success ? "已请求 Speak to Skydive，等待聆听" : "原生语音按钮未确认响应")
                    return
                }
                if resumeEnabled && wakePause.consume(press: press, target: target, at: now,
                    eligible: snapshot.includedPause && snapshot.blocked,
                    holding: control.held && !relay.isOpen) {
                    if resumeOnWake(target) {
                        awaitingLatePause = false
                        if activePrompt != nil { speaker.cancel(); activePrompt = nil }
                        questions.clear()
                        report("已请求恢复原生语音，等待麦克风状态")
                        return
                    }
                    trace("未核实唤醒条件，保留手动确认")
                }
                // Only the fixed pause notice is allowed while waiting for voice.
                // No arbitrary text or speech is played into an open relay.
                if captions && !relay.isOpen {
                    let notice = snapshot.blocked && snapshot.prompt == CaptionProbe.resumeReminder
                        ? snapshot.prompt : nil
                    if activePrompt != nil && activePrompt != notice {
                        speaker.cancel()
                        activePrompt = nil
                    }
                    if let line = questions.update(notice, now: now, muted: false) {
                        trace("提示用户在电脑上确认是否继续")
                        activePrompt = line
                        speaker.ask(line)
                    }
                }
                let stamp = relay.signalTime
                let signal = stream.witness.active && wake.qualified(
                    at: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), signal: stamp)
                let sender = relay.sourceActive
                if snapshot.blocked { report("请查看屏幕上的提示") }
                else if !signal { report("等待本次遥控器语音流") }
                else if !sender { report("等待桥接输出到专用通道") }
                else if !route && snapshot.voiceStartAvailable { report("已识别文字输入框，等待原生语音") }
                else if !route && snapshot.nativeLauncher { report("语音已连接，正在核验系统音频采集") }
                else if !route && !snapshot.readable { report("尚未识别 Skydive 语音窗口") }
                else if !route { report("等待 Skydive 开启麦克风") }
                else if snapshot.nativeLauncher && !listening { report("正在核验原生语音的持续收音") }
                else if !listening { report("尚未识别聆听控件") }
                guard !awaitingLatePause else { return }
                perform(control.ready(press, target, listening: listening,
                                      stream: signal && sender, route: route,
                                      isolated: !relay.isOpen && relay.healthy))
            }
            return
        }
        guard !control.held, !quittingSound, !completionSound, !relay.isOpen else { return }
        if !snapshot.readable && !snapshot.blocked && Target.resolve(target)?.isHidden == false {
            // A transient AX tree rebuild must not clip a verified sentence.
            _ = feedback.observe(.uncertain, target: target, press: press, at: now)
            pendingReplay = false
            questions.clear()
            resetOverlay()
            return
        }
        if !snapshot.readable || snapshot.blocked || !snapshot.listening || !snapshot.nativeLauncher {
            if snapshot.blocked || (snapshot.readable && !snapshot.listening) { feedback.invalidate() }
            else { _ = feedback.observe(.uncertain, target: target, press: press, at: now) }
        }
        if snapshot.prompt != nil && !snapshot.overlayOnly {
            feedback.invalidate()
        }
        if live, snapshot.nativeLauncher, snapshot.listening, !snapshot.blocked,
           snapshot.overlayID == nil, snapshot.prompt == nil, let receipt = snapshot.receipt {
            if overlayID != nil { clearPrompts() }
            consume(CaptionFrame(receipt, words: snapshot.receiptWords), target: target)
            return
        }
        if snapshot.overlayID == nil && snapshot.nativeLauncher && snapshot.listening && !snapshot.blocked {
            _ = feedback.observe(snapshot.prompt != nil ? .attention : nil, target: target, press: press, at: now)
        }
        guard captions else { return }
        if live, useOverlay, let id = snapshot.overlayID, snapshot.overlayOnly,
           snapshot.nativeLauncher && snapshot.listening && !snapshot.blocked && !relay.isOpen {
            checkOverlay(id, target: target)
            return
        }
        let ended = snapshot.nativeLauncher && snapshot.listening && !snapshot.blocked && snapshot.prompt == nil
        if overlayID != nil {
            if !ended || activePrompt == CaptionProbe.reminder { speaker.cancel() }
            clearPrompts()
        }
        if snapshot.blocked && activePrompt != snapshot.prompt { speaker.cancel() }
        if live, snapshot.nativeLauncher, snapshot.listening, !snapshot.blocked {
            if let question = snapshot.prompt.flatMap(SpokenQuestion.read) {
                consume(CaptionFrame(.question(question)), target: target)
            } else {
                _ = replies.observe(snapshot.overlayID == nil && snapshot.prompt == nil
                    ? CaptionFrame(.empty) : .uncertain, target: target, press: press, at: now)
            }
            return
        }
        let notice = snapshot.prompt
        if live && notice != CaptionProbe.voiceFailureReminder && notice != CaptionProbe.resumeReminder {
            present(nil, allowFinish: ended)
        } else { present(notice, allowFinish: ended) }
    }

    private func present(_ value: String?, allowFinish: Bool = false) {
        // A generic AX marker is never a spoken message.
        let prompt = value == CaptionProbe.reminder ? nil : value
        if let activePrompt, prompt != activePrompt {
            // A verified utterance can outlast its subtitle. A new press, a
            // changed question or a blocker still cancels playback immediately.
            if !allowFinish || activePrompt == CaptionProbe.reminder { speaker.cancel() }
            self.activePrompt = nil
        }
        let line = questions.update(prompt, now: now, muted: false, replay: pendingReplay)
        pendingReplay = false
        if let line {
            trace(line == CaptionProbe.voiceFailureReminder ? "请求语音启动失败提醒" :
                line == CaptionProbe.resumeReminder ? "请求暂停提醒" : "请求朗读已核验的提问")
            activePrompt = line
            speaker.ask(line) { [weak self] played in
                self?.trace(played ? "语音提示已播完" : "未能朗读，请检查内建扬声器")
            }
        }
    }

    // A signed, cold-launched Skydive window is required. Never post Return,
    // a global shortcut or a generic Continue action.
    private func resumeOnWake(_ target: Instance) -> Bool {
        guard live, atDesktop, !relay.isOpen, relay.sourceActive, Target.resolve(target) != nil,
              let mic = CaptionProbe.includedWakeMicrophone(pid: target.pid),
              CGEventSource.keyState(.hidSystemState, key: 105),
              CGEventSource.keyState(.hidSystemState, key: 96),
              stream.poll(at: now), stream.witness.active,
              wake.qualified(at: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), signal: relay.signalTime),
              AudioCheck.read(pid: nil).loopbackDefault, Target.resolve(target) != nil else { return false }
        return AXUIElementPerformAction(mic, kAXPressAction as CFString) == .success
    }

    private func checkOverlay(_ id: CGWindowID, target: Instance) {
        if overlayID != id {
            if activePrompt != nil && overlayID != nil { speaker.cancel() }
            let replay = pendingReplay
            clearPrompts()
            pendingReplay = replay
            overlayID = id
        }
        guard overlayTask == nil else { return }
        let generation = overlayGeneration
        overlayTime = now
        overlayTask = Task.detached(priority: .utility) { [weak self] in
            let choice = await OverlayReader.response(for: target, expectedID: id)
            guard !Task.isCancelled else { return }
            let latest = CaptionProbe.read(pid: target.pid)
            await MainActor.run { [weak self] in
                guard let self, generation == self.overlayGeneration else { return }
                self.overlayTask = nil
                guard self.useOverlay, self.captions, !self.control.held, self.control.quitting == nil,
                      !self.relay.isOpen, self.control.app == target, Target.resolve(target) != nil,
                      latest.overlayID == id, latest.nativeLauncher, latest.listening, !latest.blocked,
                      latest.overlayOnly, now - self.overlayTime >= 0 else { return }
                let value = now - self.overlayTime < 2 ? (choice ?? .uncertain) : .uncertain
                self.consume(latest.verifiedOverlayFrame(value), target: target)
            }
        }
    }

    private func sayReply(_ words: String, target: Instance, press: Int, replay: Bool = false) {
        guard live, captions, control.app == target, control.press == press, !control.held,
              !keys.voiceDown, !relay.isOpen, !quittingSound, !completionSound, !recovery.pending,
              control.quitting == nil, atDesktop, Target.resolve(target)?.isHidden == false,
              replies.replay(target, press: press, at: now) == words else { return }
        activePrompt = nil
        questions.clear()
        trace(replay ? "手动重读本轮回复" : "自动朗读本轮回复")
        speaker.ask(words) { [weak self] played in
            self?.trace(played ? "本轮回复已播完" : "回复未能播完，请检查内建扬声器")
        }
    }

    private func consume(_ frame: CaptionFrame, target: Instance) {
        guard live, control.app == target, !control.held, control.quitting == nil, !relay.isOpen,
              !quittingSound, !completionSound, Target.resolve(target) != nil else { return }
        let time = now, press = control.press
        let response = frame.meaning
        if feedback.isTrailingQuestion(response, target: target, press: press, at: time) {
            _ = feedback.observe(.uncertain, target: target, press: press, at: time)
            return
        }
        let play = feedback.observe(response, target: target, press: press, at: time)
        let words = captions ? replies.observe(frame, target: target, press: press, at: time) : nil
        guard play else {
            if let words { sayReply(words, target: target, press: press) }
            return
        }
        // Keep the existing completion chime. Its callback cannot revive an
        // interrupted utterance or speak into the next microphone hold.
        completionSound = true
        trace("核实本轮完成回执 · 请求上行双音")
        speaker.play("complete") { [weak self] played in
            guard let self else { return }
            self.completionSound = false
            self.report(played ? "Skydive 已给出任务结果 · 完成音已播完" : "未能播放完成音，请检查内建扬声器")
            if let words { self.sayReply(words, target: target, press: press) }
        }
    }

    private func perform(_ effects: [Effect]) {
        for effect in effects {
            switch effect {
            case .closeGate:
                relay.setOpen(false)
            case .cancelAudio:
                completionSound = false
                speaker.cancel()
                activePrompt = nil
                quittingSound = false
            case .launch:
                launch()
            case .requestQuit(let target):
                requestQuit(target)
            case .exitSound:
                guard atDesktop, now - lastExitCue > 2 else { continue }
                lastExitCue = now
                report("Skydive 已退出")
                quittingSound = true
                speaker.play("exit") { [weak self] played in
                    self?.trace(played ? "退出提示已播完" : "退出提示播放失败")
                    self?.quittingSound = false
                    if !played { self?.report("已退出 · 内建扬声器不可用或静音") }
                }
            case .openGate(let n):
                guard live, n == control.press, control.held, control.phase == .talking else { continue }
                speaker.cancel()
                activePrompt = nil
                guard atDesktop, now - lastListening < 0.45, stream.poll(at: now), stream.witness.active,
                      relay.sourceActive, control.app.map(routeReady) == true else {
                    perform(control.interrupt())
                    report("声音状态已变化，请松开重试")
                    return
                }
                relay.setOpen(true)
                if relay.isOpen, let target = control.app {
                    needsFreshTurn = false
                    feedback.began(target, press: n)
                    report("正在送音 · 松开结束")
                }
                else { perform(control.interrupt()); report("无法打开转发，请检查设备") }
            case .alert(let text):
                report(text)
            }
        }
    }

    // A background sync helper can outlive a ChatGPT update without opening
    // a voice window. A live or ambiguous session never enters this path.
    private func checkBackground(_ target: Instance, press: Int) {
        probingBackground = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let idle = Target.mayOpen(target)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.probingBackground = false
                guard self.control.press == press, self.control.app == target,
                      self.lookup == nil, self.heldForLaunch(press) else { return }
                if self.background.observe(target: target, press: press, at: now, windowless: idle) {
                    self.trace("两次核实 Skydive 仅在后台，复用原进程请求打开")
                    self.launch(existing: target)
                } else {
                    self.trace(idle ? "后台实例首检通过" : "未确认空闲后台实例，不点击")
                }
            }
        }
    }

    private func withdrawLookup() {
        background.reset()
        guard let lookup else { return }
        self.lookup = nil
        launchEpoch &+= 1
        lookup.withdraw(&control)
    }

    private func heldForLaunch(_ press: Int) -> Bool {
        guard live, appVerified, !recovery.pending, atDesktop,
              control.press == press, control.held, control.phase == .waiting else { return false }
        let route = AudioCheck.read(pid: nil)
        return route.speakerReady && route.loopbackDefault && keys.voiceDown &&
            relay.sourceActive && !relay.isOpen && stream.poll(at: now) && stream.witness.active &&
            wake.qualified(at: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), signal: relay.signalTime)
    }

    private func launch(existing: Instance? = nil) {
        guard live, appVerified, lookup == nil, control.app == existing,
              Target.matches(existing), AudioCheck.read(pid: nil).loopbackDefault else {
            perform(existing == nil ? control.launchFailed() : control.interrupt())
            return
        }
        launchEpoch &+= 1
        let epoch = launchEpoch
        let press = control.press
        let request = WakeLookup()
        lookup = request
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let entry = Sidebar.findForWake(existing: existing, focus: { [weak self] host in
                DispatchQueue.main.sync {
                    guard let self, self.lookup === request, !request.cancelled,
                          self.launchEpoch == epoch, self.control.app == existing,
                          Target.mayOpen(existing), self.heldForLaunch(press) else { return false }
                    return host.activate(options: [])
                }
            }, cancelled: { request.cancelled }, reveal: { [weak self] show in
                DispatchQueue.main.sync {
                    guard let self, self.lookup === request, !request.cancelled,
                          self.launchEpoch == epoch else { return false }
                    let opened = Sidebar.press(show, as: .show) {
                        self.control.app == existing && Target.mayOpen(existing) && self.heldForLaunch(press)
                    }
                    if opened { self.trace("已自动展开 ChatGPT 侧栏") }
                    return opened
                }
            }) { [weak self] in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.lookup === request, !request.cancelled else { return }
                    self.report("正在重试查找 Skydive 入口 · 请保持按住")
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.lookup === request, !request.cancelled,
                      self.launchEpoch == epoch else { return }
                guard let entry, let destination = entry.destination else {
                    self.cancelOpen(existing, "未核实唯一可点击的 Skydive 入口")
                    return
                }
                guard self.heldForLaunch(press),
                      Sidebar.hover(destination, existing: existing, allowed: {
                          self.control.app == existing && Target.matches(existing) && self.heldForLaunch(press)
                      }) else {
                    self.cancelOpen(existing, "按键、音频或窗口有变化，未移动指针")
                    return
                }
                self.trace("已请求移动指针到 Skydive 按钮")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
                    guard let self, self.lookup === request, !request.cancelled,
                          self.launchEpoch == epoch, self.control.press == press else { return }
                    guard Sidebar.dispatch(destination, existing: existing, allowed: {
                        self.control.app == existing && Target.matches(existing) && self.heldForLaunch(press)
                    }) else {
                        self.cancelOpen(existing, "指针、按键或窗口有变化，已取消点击")
                        return
                    }
                    self.lookup = nil
                    self.wakePause.launched(press: press, at: now)
                    self.lastDispatch = press
                    self.trace("已点击前台 Skydive 入口一次，等待启动回执")
                    if existing == nil {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                            guard let self else { return }
                            if self.launchEpoch == epoch && self.control.press == press { self.pollTarget() }
                            self.perform(self.control.launchExpired(press))
                        }
                    }
                    // Keep the button steady until the host receives the mouse-up.
                    if let hide = entry.restore {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
                            guard let self, self.control.press == press, self.lastDispatch == press,
                                  self.control.quitting == nil, self.live, self.atDesktop else { return }
                            if Sidebar.press(hide, as: .hide, allowed: {
                                self.atDesktop && !request.cancelled
                            }) { self.trace("已请求恢复 ChatGPT 侧栏收起状态") }
                        }
                    }
                }
            }
        }
    }

    private func cancelOpen(_ existing: Instance?, _ reason: String) {
        lookup?.cancel()
        lookup = nil
        perform(existing == nil ? control.launchFailed() : control.interrupt())
        report(reason)
    }

    private func requestQuit(_ target: Instance) {
        clearPrompts()
        quitEpoch &+= 1
        let epoch = quitEpoch
        guard appVerified, let app = Target.resolve(target), app.terminate() else {
            perform(control.quitFailed(target))
            return
        }
        report("正在等待 Skydive 退出")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.quitEpoch == epoch else { return }
            self.pollTarget()
            self.perform(self.control.quitFailed(target))
        }
    }
    @objc private func stop() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        suspend()
        for t in timers { t.invalidate() }
        for (center, token) in observers { center.removeObserver(token) }
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }
}
