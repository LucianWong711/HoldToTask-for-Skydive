import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct Review: Identifiable {
    let id=UUID()
    let operation:OperationKind
    let plan:Options
    let targets:[Dependency]
    let title:String
    let details:String
}

@MainActor private final class SetupModel:ObservableObject {
    @Published var zh=false
    @Published var tab=0
    @Published var state=Status()
    @Published var audio=true
    @Published var mapping=true
    @Published var review:Review?
    @Published var detail=""
    @Published var error=false
    @Published var busy=false
    @Published var taskLabel=""
    func t(_ en:String,_ cn:String)->String {zh ? cn : en}
    var plan:Options {Options(state,sound:audio,keys:mapping)}
    func refresh() {state=Status.read()}
    var toGet:[Dependency] {
        let pending=state.available
        return pending.filter{$0 == .bridge} + Array(pending.filter{$0 != .bridge}.prefix(1))
    }
    func explain(_ op:OperationKind) {
        guard !busy else{return}
        refresh()
        let title:String
        var lines=[String]()
        switch op {
        case .apply:
            title=t("Install & configure","安装并配置")
            guard plan.changes else {detail=t("Everything selected is already set. Continue with the remaining steps.","所选项目已经就绪，请继续其余步骤。"); error=false;return}
            if plan.install {
                lines.append(state.prior ? t("Keep the previous 0.2.x app for rollback and replace it with 0.3.0 in ~/Applications.","将原 0.2.x 版备份，再把新版装到 ~/Applications。") : t("Install HoldToTask 0.3.0 in ~/Applications.","把 HoldToTask 0.3.0 安装到 ~/Applications。"))
            }
            if !plan.audio.isEmpty {
                lines.append(t("Set both virtual devices to 48 kHz, Mac input to BlackHole 16ch, output and alerts to the built-in speakers. This can affect calls and sound in other apps. Volume stays unchanged.","两路虚拟设备设为 48 kHz，Mac 输入选 BlackHole 16ch，输出和提醒声选内建扬声器。会影响会议及其他应用，不会修改音量。"))
            }
            if plan.map {
                lines.append(t("Use BlackHole 2ch in the bridge and disable Fn mic and double-click switching. If F13–F15 need remapping, this replaces the entire button map and disables ten other keys. Existing matching keys are kept.","桥接输出设为 BlackHole 2ch，关闭 Fn 麦克风和双击切换。若三键不匹配，将替换整套映射并禁用其余十个键。已经匹配的映射会保留。"))
            }
            lines.append(t("Setup may close and reopen the controller or bridge. It saves changed settings for Restore. Approve access only for the installed app and bridge.","安装时可能关闭并重开控制器或桥接器，变更前保存相关设置供还原。只为已安装的控制器和桥接器授权。"))
        case .file,.download:
            title=op == .file ? t("Choose a local installer","选择本地安装文件") : t("Get missing tools","获取缺少的组件")
            guard !toGet.isEmpty else {detail=t("Check installed drivers and restart if needed.","请检查已装驱动，必要时重启。");return}
            lines.append(op == .download ? t("Download the listed files from the publishers at GitHub or existential.audio. Setup verifies the exact version and signature before use.","从 GitHub 或 existential.audio 的官方地址下载以下文件。助手会核验版本、哈希和签名。") : t("Select one of the listed files. It must match the published build.","选择下列任一文件，必须与已核对的发布版本匹配。"))
            lines.append(toGet.map(\.rawValue).joined(separator:"\n"))
            if toGet.contains(.bridge) {lines.append(t("Install Open Voice Bridge in ~/Applications and open it for pairing.","将桥接器装到 ~/Applications 并打开以便配对。"))}
            if toGet.contains(where:{$0 != .bridge}) {lines.append(t("One driver at a time opens in Apple Installer. Review it there and return here for the next one.","一次在系统安装器里打开一份驱动。请亲自核对并安装，完成后返回这里继续。"))}
        case .access,.start:
            title=op == .start ? t("Start remote","启动遥控器") : t("Request permissions","申请权限")
            lines.append(op == .start ? t("Reopen the installed controller and start the bridge. Standby reads virtual audio. Holding Voice may use your Skydive allowance. Home quits Skydive.","重开控制器，启动桥接器。待命时会读取虚拟音频，按住语音键接通后可能使用额度。小房子退出 Skydive。") : t("Reopen the installed controller in permission mode. Choose Allow in macOS for the permissions you want. Setup itself requires no microphone or screen access.","重开安装版进入授权模式。请按 macOS 提示授权。安装助手本身不需要麦克风或录屏权限。"))
        case .login,.disable:
            title=op == .login ? t("Standby at login","登录待命") : t("Turn off standby at login","关闭登录待命")
            lines.append(op == .login ? t("Start both apps at login and enable standby without the app confirmation. This may start them now and keeps the virtual input open. The login script makes ~/小米遥控器 private to your user. Skydive waits for Voice.","登录时启动两个应用，免确认待命，可能立即启动，待命时持续读取虚拟输入。脚本将 ~/小米遥控器 设为本人私有。按住语音键才唤醒 Skydive。") : t("Remove this login job and turn off direct standby. Running apps stay open.","移除此登录项并关闭自动待命。正在运行的应用会保持打开。"))
        case .restoreAudio,.restoreKeys,.restoreApp:
            if op == .restoreApp {title=t("Restore previous app","还原旧版应用")}
            else if op == .restoreKeys {title=t("Restore bridge settings","还原桥接设置")}
            else {title=t("Restore Mac audio","还原 Mac 音频")}
            lines.append(t("Quit the controller and restore only this backup. Later changes can prevent restoration. For audio, reconnect your original devices first. Reopen the controller when ready.","退出控制器并仅还原这份备份。后续手动改动可能阻止恢复。还原音频前先接回原设备。完成后请重新打开控制器。"))
        }
        review=Review(operation:op,plan:plan,targets:toGet,title:title,details:lines.joined(separator:"\n\n"))
    }
    private func get(_ r:Review) async throws {
        let local=r.operation == .file
        var pick:URL?
        if local {
            let panel=NSOpenPanel()
            panel.allowsMultipleSelection=false
            panel.canChooseDirectories=false
            panel.allowedContentTypes=["dmg","pkg"].compactMap{UTType(filenameExtension:$0)}
            guard panel.runModal() == .OK,let u=panel.url else{return}
            guard r.targets.contains(where:{$0.rawValue==u.lastPathComponent}) else {throw SetupError(t("Choose the exact filename listed.","请选择文件名完全匹配的安装包。"))}
            pick=u
        }
        for d in r.targets where !local || d.rawValue==pick?.lastPathComponent {
            guard Status.read().available.contains(d) else {throw SetupError(t("The installation changed. Refresh.","环境已变化，请刷新。"))}
            taskLabel=d.rawValue
            let url:URL
            if let pick {
                try d.verify(pick)
                let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at:tmp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                url=tmp.appendingPathComponent(d.rawValue)
                try FileManager.default.copyItem(at:pick,to:url)
                try Provenance.inherit(pick,url)
                try Provenance.protect(url,from:d.source)
            } else {url=try await d.fetch()}
            try d.verify(url)
            if d == .bridge {
                defer {try? FileManager.default.removeItem(at:url)}
                try await Task.detached {try Dependency.installBridge(url)}.value
                try await Session.openBridge()
                detail=t("Select RC003 Pro in the bridge, pair the remote and approve access.","请在桥接器选 RC003 Pro，完成配对并授权。")
            } else {
                try runTool("/usr/sbin/pkgutil",["--check-signature",url.path])
                try d.verify(url)
                guard NSWorkspace.shared.open(url) else {throw SetupError("Could not open Apple Installer.")}
                detail=t("Finish the driver in Apple Installer. Refresh for the next step. Restart after installing both drivers.","在系统安装器完成驱动安装，返回刷新。两路驱动都装完后重启。")
            }
        }
    }
    func perform(_ r:Review) {
        guard !busy else{return}
        busy=true; error=false; detail=""; taskLabel=r.title
        Task {
            defer {refresh(); busy=false; taskLabel=""}
            do {
                switch r.operation {
                case .apply:
                    try await Session.configure(r.plan,sound:audio,keys:mapping)
                    refresh()
                    tab=state.ready ? 2 : 1
                    detail=t("Selected changes verified. Check the remaining steps before speaking.","已核对本次所选变更。开始说话前请完成剩余步骤。")
                case .download,.file:try await get(r)
                case .access,.start:
                    try await Session.start(r.operation == .access)
                    detail=t("Check the waveform menu and any macOS prompts.","请查看波形菜单和 macOS 授权提示。")
                case .login,.disable:
                    try await Session.login(r.operation == .login)
                    detail=t("Login preference updated. Check the waveform menu.","登录选项已更新。请检查波形菜单。")
                case .restoreAudio,.restoreKeys,.restoreApp:
                    try await Session.restore(r.operation)
                    detail=t("Backup restored. Check your settings before reopening the controller.","已还原备份，请检查设置再重开控制器。")
                }
            } catch let err {
                error=true
                if err is URLError {
                    detail=t("Download failed. Retry or choose the original file from the publisher.","下载未完成。请重试，或选择来自上游的原版安装文件。")
                } else {
                    detail=((err as? Problem)?.message ?? err.localizedDescription)+" "+t("Refresh to check completed steps. Backups are under Restore.","请刷新核对已完成步骤。备份在「还原」中。")
                }
            }
        }
    }
}

private struct Wizard:View {
    @StateObject private var m=SetupModel()
    private var s:Status {m.state}
    private func t(_ en:String,_ cn:String)->String {m.t(en,cn)}
    private func label(_ en:String,_ cn:String)->some View {Text(t(en,cn)).font(.title2.bold())}
    private func info(_ en:String,_ cn:String)->some View {
        Text(t(en,cn)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
    }
    private func item(_ text:String,_ ok:Bool,_ detail:String)->some View {
        HStack(spacing:10) {
            Image(systemName:ok ? "checkmark.circle.fill":"circle.dashed").font(.title3).foregroundColor(ok ? .green:.orange)
            Text(text).fontWeight(.medium)
            Spacer()
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }.padding(10).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:10))
    }
    private func button(_ en:String,_ cn:String,_ op:OperationKind)->some View {
        Button(t(en,cn)){m.explain(op)}
    }
    private func link(_ en:String,_ cn:String,_ url:String)->some View {
        Button(t(en,cn)){if let u=URL(string:url){NSWorkspace.shared.open(u)}}
    }
    @ViewBuilder private var page:some View {
        switch m.tab {
        case 0:
            label("Install on this Mac","安装到这台 Mac")
            item("HoldToTask 0.3.0",s.current,s.current ? t("Installed","已安装") : s.prior ? t("Keep old app as backup","备份后升级") : "~/Applications")
            item("ChatGPT for Mac",s.chat,s.chat ? t("Check Skydive voice in ChatGPT","请确认 Skydive 语音可用") : t("Install and sign in","请安装并登录"))
            item("Open Voice Bridge 0.4.0",s.bridge,s.bridge ? t("Verified","已核验") : t("Check installation","请检查安装"))
            item("BlackHole 2ch + 16ch",s.two && s.sixteen,s.two && s.sixteen ? t("Both detected","均已找到") : t("Install missing drivers","请安装缺失的驱动"))
            if !m.toGet.isEmpty {
                HStack {button("Get missing tools","获取缺少的组件",.download);button("Choose local file…","选择本地文件…",.file)}
            }
            if !s.chat {link("Get ChatGPT ↗","下载 ChatGPT ↗","https://chatgpt.com/download/")}
            settings
            info("A local signature is used for this community build. It has no Apple notarization. Setup leaves voice activation to you.","此社区版使用本地签名，未经 Apple 公证。安装助手不会主动唤醒 Skydive。")
        case 1:
            label("Pair once, then configure","先配对，再配置")
            info("Hold Home and Menu to pair via Bluetooth. Select RC003 Pro in the bridge. Allow Bluetooth, Input Monitoring and Accessibility for the bridge.","按住小房子和三横线进行蓝牙配对。在桥接器选 RC003 Pro，允许蓝牙、输入监控和辅助功能。")
            HStack {
                link("Bluetooth","蓝牙设置","x-apple.systempreferences:com.apple.BluetoothSettings")
                if s.bridge {Button(t("Open bridge","打开桥接器")){if let url=Dependency.bridgeURL { NSWorkspace.shared.open(url) }}}
                link("Sound settings","声音设置","x-apple.systempreferences:com.apple.Sound-Settings.extension")
            }
            item("RC003 Pro",s.profile,s.profile ? t("Profile selected","已选型号") : t("Select in bridge","请在桥接器选择"))
            item(t("Voice · Home · Menu","语音 · 小房子 · 菜单"),s.mapped,"F13 · F14 · F15   /   2ch")
            item(t("Mac audio","Mac 音频"),s.route,"2ch → 16ch   /   48 kHz")
            if !s.audio.isEmpty {Text(s.audio.joined(separator:" · ")).font(.callout).foregroundStyle(.secondary)}
            if !s.speakers {info("Select and unmute the built-in speakers. Setup never raises volume.","请选内建扬声器并取消静音，助手不会提高音量。")}
            settings
            if !m.toGet.isEmpty {HStack{button("Get missing tools","获取缺少的组件",.download);button("Choose local file…","选择本地文件…",.file)}}
        case 2:
            label("Grant access to HoldToTask","为 HoldToTask 授权")
            info("Use the installed controller for Accessibility, Input Monitoring and Microphone. Approve requests in macOS. If you reopen the app, repeat the check. Setup itself needs none of these permissions.","辅助功能、输入监控和麦克风请授权给安装版 HoldToTask。若系统要求退出重开，请再次检查。安装助手本身无需这些权限。")
            HStack {button("Request permissions","申请权限",.access).disabled(!s.current);link("Privacy & Security","隐私与安全性","x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension")
                Button(t("Show app","显示应用")){ NSWorkspace.shared.activateFileViewerSelecting([Status.app]) }.disabled(!s.current)}
            info("Optional read-aloud uses 识别独立字幕中的回答和提问… in the waveform menu and Screen Recording. People nearby can hear your replies.","如需朗读独立字幕，请在波形菜单选择「识别独立字幕中的回答和提问…」，并允许录屏。旁人也能听到回复。")
            Divider()
            label("Try your first command","试试第一条指令")
            info("Check Skydive voice in ChatGPT first. Start the remote and accept the controller prompt. Keep the pointer still and hold Voice until listening. Ask Calculator for 6 × 13. Release, check for 78, then press Home to quit.","先确认 ChatGPT 中的 Skydive 原生语音可用。启动遥控器并按提示启用。鼠标保持静止，按住语音键，接通后说「用计算器算六乘十三」，松手核对 78，最后按小房子退出。")
            HStack {
                button("Start remote","启动遥控器",.start).disabled(!s.ready).buttonStyle(.borderedProminent)
                if s.login {button("Turn off standby at login","关闭登录待命",.disable)}
                else {button("Standby at login","登录待命",.login).disabled(!s.ready)}
            }
            if !s.ready {info("Review the Apps and Remote tabs. Check speaker volume and bridge settings.","请返回「安装」和「遥控器」检查安装情况、音量及桥接器配置。")}
            info("An open session can use your allowance, even after release. Enable standby at login only after testing.","松手后会话可能继续使用额度。实测通过后再开启登录待命。")
        default:
            label("Restore a previous setting","还原先前的设置")
            info("Only backed-up changes can be restored. Reconnect original devices first. If the app or configuration has changed since setup, review it manually. These actions keep your third-party apps and drivers.","仅可还原已有备份的项目。请先接回原设备。若安装后另有改动，请手动检查。还原不会卸载第三方应用或驱动。")
            button("Restore bridge settings","还原桥接设置",.restoreKeys).disabled(!s.restoreBridge)
            button("Restore Mac audio","还原 Mac 音频",.restoreAudio).disabled(!s.restoreAudio)
            button("Restore previous app","还原旧版应用",.restoreApp).disabled(!s.restoreApp)
            if s.login {button("Turn off standby at login","关闭登录待命",.disable)}
            info("Keep this disk image for rollback. Quit Skydive first. Check permissions and reopen the installed apps after restoring.","还原前请退出 Skydive。保留此磁盘映像，以备日后恢复。还原后检查权限再重开已安装的应用。")
        }
    }
    @ViewBuilder private var settings:some View {
        if !s.route && s.two && s.sixteen {
            Toggle(t("Configure Mac input, built-in speakers, alerts and 48 kHz audio","配置 Mac 输入、内建扬声器、提醒声和 48 kHz 采样率"),isOn:$m.audio)
        }
        if s.profile && s.two && !s.mapped {
            Toggle(t("Configure the bridge output and three remote buttons","配置桥接输出和三个遥控器按键"),isOn:$m.mapping)
        }
        if s.route && s.mapped {info("Audio and button settings already match. These will be kept.","现有音频和按键设置均符合要求，将原样保留。")}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                Image(systemName:"waveform.circle.fill").font(.system(size:39)).foregroundStyle(.blue)
                VStack(alignment:.leading,spacing:3){Text("HoldToTask for Skydive").font(.title3.bold()); Text("0.3.0   ·   Apple silicon").font(.callout).foregroundStyle(.secondary)}
                Spacer()
                Button(m.zh ? "English":"简体中文"){m.zh.toggle();m.detail=""}
            }
            Picker("",selection:$m.tab){
                Text(t("Install","安装")).tag(0);Text(t("Remote","遥控器")).tag(1)
                Text(t("Access & start","授权与启动")).tag(2);Text(t("Restore","还原")).tag(3)
            }.labelsHidden().pickerStyle(.segmented)
            ScrollView {VStack(alignment:.leading,spacing:13){page}.frame(maxWidth:.infinity,alignment:.leading).padding(2)}.id(m.tab)
            if m.busy { HStack { ProgressView().controlSize(.small);Text(m.taskLabel) } }
            else if !m.detail.isEmpty {Text(m.detail).textSelection(.enabled).foregroundStyle(m.error ? Color.orange : Color.primary).lineLimit(4)}
            Divider()
            HStack {
                Button(t("Refresh","刷新")){m.refresh();m.detail=""}
                link("Guide ↗","教程 ↗","https://github.com/lucianwongfm/HoldToTask-for-Skydive/blob/main/docs/INSTALL."+(m.zh ? "zh-CN":"en")+".md")
                Spacer()
                if m.tab<2 && m.plan.changes {
                    button("Install & configure","安装并配置",.apply).buttonStyle(.borderedProminent)
                } else if m.tab<2 {
                    Button(t("Continue","继续")){m.tab += 1}.buttonStyle(.borderedProminent)
                } else {Button(t("Close","关闭")){NSApp.terminate(nil)}}
            }
        }.padding(24).frame(minWidth:605,idealWidth:655,minHeight:555,idealHeight:666)
        .disabled(m.busy)
        .onAppear {m.refresh()}
        .onChange(of:m.tab){_,_ in if !m.busy {m.refresh()}}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in if !m.busy && m.review==nil {m.refresh()}}
        .alert(item:$m.review){ r in
            Alert(title:Text(r.title),message:Text(r.details),
                  primaryButton:.default(Text(t("Continue","继续"))){m.perform(r)},
                  secondaryButton:.cancel(Text(t("Cancel","取消"))))
        }
    }
}

@main struct Installer:App {
    init() {
        let args=Array(CommandLine.arguments.dropFirst())
        if args==["--check"] {print(Status.read().summary);exit(0)}
        if args==["--self-test"] {
            do {
                try selfTest()
                try AppInstall.selfTest()
                try AudioSetup.selfTest()
                try BridgeSetup.selfTest()
                try Dependency.selfTest()
                Options.test()
                print("Install, audio, mapping, download and plan checks passed.")
                exit(0)
            } catch {print("Installer check failed",error.localizedDescription);exit(1)}
        }
    }
    var body:some Scene {Window("Install HoldToTask",id:"setup"){Wizard()}}
}
