import Foundation
import AppKit
import CoreAudio

struct Status {
    static let id = "local.holdtotask.controller"
    static let app = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/HoldToTask.app")
    var current=false, bridge=false, profile=false, mapped=false, chat=false, speakers=false
    var two=false, sixteen=false, canGetBridge=false, prior=false, login=false
    var audio=[String]()
    var restoreAudio=false, restoreBridge=false, restoreApp=false
    var route:Bool {two && sixteen && audio.isEmpty}
    var ready:Bool {current && bridge && mapped && route && chat && speakers}
    var available:[Dependency] {
        var result=[Dependency]()
        if !bridge && canGetBridge {result.append(.bridge)}
        for (present,n,tool) in [(two,2,Dependency.two),(sixteen,16,Dependency.sixteen)] where !present {
            if !FileManager.default.fileExists(atPath:"/Library/Audio/Plug-Ins/HAL/BlackHole\(n)ch.driver") {
                result.append(tool)
            }
        }
        return result
    }
    static func live(_ n:Int) -> Bool {
        let name="BlackHole\(n)ch_UID" as CFString
        let id=withExtendedLifetime(name) { HAL.translate(kAudioHardwarePropertyTranslateUIDToDevice,Unmanaged.passUnretained(name)) }
        guard let id, id != 0, HAL.string(id,kAudioDevicePropertyDeviceUID)==name as String,
              HAL.word(id,kAudioDevicePropertyTransportType)==kAudioDeviceTransportTypeVirtual,
              HAL.word(id,kAudioDevicePropertyDeviceIsAlive)==1 else{return false}
        return true
    }
    static func read() -> Status {
        let fm=FileManager.default
        var v=Status()
        v.current=AppInstall.isCurrent
        v.prior=fm.fileExists(atPath:Self.app.path)
        v.chat=fm.fileExists(atPath:"/Applications/ChatGPT.app")
        v.bridge=Dependency.bridgeURL != nil
        v.canGetBridge = !Dependency.bridgeCandidates.contains(where:{fm.fileExists(atPath:$0.path)})
        v.profile=v.bridge && BridgeSetup.profileReady
        v.mapped=v.profile && BridgeSetup.isReady
        v.two=live(2)
        v.sixteen=live(16)
        v.audio=AudioSetup.inspect()
        v.speakers=AudioCheck.read(pid:nil).speakerReady
        v.restoreApp=v.current && AppInstall.hasBackup
        v.restoreAudio=AudioSetup.hasBackup
        v.restoreBridge=BridgeSetup.hasBackup
        v.login=fm.fileExists(atPath:NSHomeDirectory()+"/Library/LaunchAgents/local.holdtotask.standby.plist")
        return v
    }
    var summary:String {
        "installed \(current) · bridge \(bridge) · profile \(profile) · keys + bridge audio \(mapped) · 2ch \(two) · 16ch \(sixteen) · pending audio \(audio.count) · speakers \(speakers) · login file \(login) · backups \(restoreApp)/\(restoreAudio)/\(restoreBridge)"
    }
}

// The confirmation only covers the displayed changes. Refresh if a newly
// discovered device would change the original plan.
struct Options: Equatable {
    let install: Bool
    let audio: [String]
    let map: Bool
    let prior: Bool
    init(_ v:Status, sound:Bool, keys:Bool) {
        install = !v.current
        prior = v.prior
        audio = sound && v.two && v.sixteen ? v.audio : []
        map = keys && v.profile && v.two && !v.mapped
    }
    var changes:Bool {install || !audio.isEmpty || map}
    static func test() {
        var s=Status()
        s.two=true; s.sixteen=true; s.audio=["missing"]
        precondition(!Options(s,sound:false,keys:true).map)
        s.profile=true; s.current=true
        precondition(!Options(s,sound:false,keys:false).changes)
        let plan=Options(s,sound:true,keys:true)
        precondition(plan.map && plan.audio.count==1 && !plan.install)
        s.mapped=true; s.audio=[]
        precondition(!Options(s,sound:true,keys:true).changes)
        s.two=false
        precondition(!s.ready)
    }
}

@MainActor
enum Session {
    static var idle:Bool {active("com.openai.sky.dive").isEmpty}
    static func active(_ id:String)->[NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier:id).filter{!$0.isTerminated}
    }
    static func stop(_ id:String, _ url:URL) async throws -> Bool {
        guard idle else { throw SetupError("Quit Skydive first. 请先退出 Skydive。") }
        let list=active(id)
        if list.isEmpty { return false }
        guard list.count==1,let proc=list.first,proc.bundleURL?.standardizedFileURL.path==url.standardizedFileURL.path,
              url.resolvingSymlinksInPath().path==url.standardizedFileURL.path else {throw SetupError("Check for duplicate or moved apps. 请检查应用是否重复或被移动。")}
        if id==domain {try Dependency.validateBridge(url)}
        else {try runTool("/usr/bin/codesign",["--verify","--strict","-R=identifier \"local.holdtotask.controller\"",url.path])}
        guard proc.terminate() else { throw SetupError("Quit the app from the menu bar first. 请先从菜单栏退出应用。") }
        for _ in 0..<40 {
            if active(id).isEmpty {return true}
            try await Task.sleep(nanoseconds:150_000_000)
        }
        throw SetupError("The app is still running. Quit it and retry. 请退出正在运行的应用后重试。")
    }
    static func open(_ url:URL,_ args:[String]=[]) async throws {
        let c=NSWorkspace.OpenConfiguration()
        c.arguments=args
        c.activates=false
        let app=try await NSWorkspace.shared.openApplication(at:url,configuration:c)
        guard app.bundleURL?.standardizedFileURL.path==url.standardizedFileURL.path else {throw SetupError("macOS did not open the installed copy. Check for a system alert. If blocked, use the source guide. 若系统拦截，请改用源码构建。")}
    }
    static func openBridge() async throws {
        guard let url=Dependency.bridgeURL else { throw SetupError("Check Open Voice Bridge 0.4.0.") }
        if active(domain).isEmpty {try await open(url)}
    }
    static func start(_ permissions:Bool) async throws {
        guard AppInstall.isCurrent,idle else {throw SetupError("Check the installed app and quit Skydive first.")}
        if !permissions {try await openBridge()}
        _ = try await stop(Status.id,Status.app)
        guard AppInstall.isCurrent, idle else {throw SetupError("Refresh and retry.")}
        try await open(Status.app,permissions ? ["--prepare-access"] : ["--voice-test","--read-questions"])
    }
    static func configure(_ plan:Options,sound:Bool,keys:Bool) async throws {
        guard idle, Options(Status.read(),sound:sound,keys:keys)==plan else {
            throw SetupError("Quit Skydive and refresh the plan. 请退出 Skydive，刷新后重试。")
        }
        guard plan.changes else {return}
        let stopped=try await stop(Status.id, Status.app)
        var resumeBridge=false
        do {
            guard idle else {throw SetupError("Quit Skydive first.")}
            if plan.install { _ = try AppInstall.install() }
            guard AppInstall.isCurrent else {throw SetupError("Check the installed controller.")}
            if plan.map {
                guard let b=Dependency.bridgeURL else {throw SetupError("Check the bridge installation.")}
                resumeBridge=try await stop(domain,b)
            }
            guard idle else {throw SetupError("Quit Skydive first.")}
            if !plan.audio.isEmpty {
                guard AudioSetup.inspect()==plan.audio else {throw SetupError("Sound settings changed. Refresh and retry.")}
                _ = try AudioSetup.apply()
            }
            if plan.map { _ = try BridgeSetup.apply() }
            if resumeBridge || (plan.map && Dependency.bridgeURL != nil) {try await openBridge()}
            if plan.install {
                try await open(Status.app,["--prepare-access"])
            } else if stopped {
                try await open(Status.app,["--read-questions"])
            }
        } catch {
            if resumeBridge {try? await openBridge()}
            if stopped && active(Status.id).isEmpty && idle && !AppInstall.isCurrent {
                if (try? runTool("/usr/bin/codesign",["--verify","--strict","-R=identifier \"local.holdtotask.controller\"",Status.app.path])) != nil {
                    try? await open(Status.app,["--read-questions"])
                }
            }
            throw error
        }
    }
    static func login(_ enable:Bool) async throws {
        guard idle,let root=Bundle.main.resourceURL else {throw SetupError("Quit Skydive and check the installer.")}
        if enable {
            guard Status.read().ready else {throw SetupError("Check the bridge, audio and app before enabling standby.")}
            try await openBridge()
        }
        try runTool("/bin/bash",[root.appendingPathComponent("login-standby.sh").path, enable ? "enable":"disable"])
    }
    static func restore(_ action:OperationKind) async throws {
        guard idle else {throw SetupError("Quit Skydive first.")}
        _ = try await stop(Status.id,Status.app)
        switch action {
        case .restoreApp: _ = try AppInstall.restore()
        case .restoreAudio: _ = try AudioSetup.restore()
        case .restoreKeys:
            guard let b=Dependency.bridgeURL else {throw SetupError("Check the bridge.")}
            let stopped=try await stop(domain,b)
            do { _ = try BridgeSetup.restore() }
            catch { if stopped {try? await openBridge()}; throw error }
            if stopped {try await openBridge()}
        default: throw SetupError("Choose a backup.")
        }
    }
}

enum OperationKind { case apply, download, file, access, start, login, disable, restoreAudio, restoreKeys, restoreApp }
