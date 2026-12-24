import AppKit
import AVFoundation
import RemoteCore

let args = CommandLine.arguments.dropFirst()
if args.contains("--click-check") {
    // Establish a WindowServer connection for NSWindow.windowNumber(at:).
    _ = NSApplication.shared
    DispatchQueue.global(qos: .userInitiated).async {
        print("ChatGPT 前台按钮预检", Sidebar.checkDestination() ? "通过" : "不可用")
        exit(0)
    }
    RunLoop.main.run()
    exit(1)
}
if args.contains("--sidebar-check") {
    print("ChatGPT 侧栏 Skydive 按钮", Sidebar.status())
    exit(0)
}
if args.contains("--check") {
    let target = Target.running.compactMap(Target.instance)
    print("HoldToTask · 只读检查")
    print("Skydive 安装签名", Target.check ? "通过" : "未确认", "· 实例数", target.count)
    print(AudioCheck.read(pid: target.count == 1 ? target[0].pid : nil).summary)
    print("2ch → 16ch 设备预检", AudioRelay.routeAvailable ? "通过" : "未通过")
    print("桥接程序", Target.bridge ? "运行中" : "未运行")
    print("权限（当前进程） · 辅助功能", AXIsProcessTrusted(), "· 输入监控", CGPreflightListenEventAccess(),
          "· 音频", AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)
    print("可选独立字幕（当前进程）", CGPreflightScreenCaptureAccess())
    for (name,label) in [("complete","任务完成音"),("exit","退出音")] {
        guard let clip = try? AVAudioFile(forReading: Speaker.url(name)) else {
            print(label, "读取失败")
            exit(1)
        }
        let seconds = Double(clip.length) / clip.processingFormat.sampleRate
        print(label, String(format: "%.2f 秒", seconds))
    }
    exit(0)
}
if args.contains("--simulate") {
    var controller = Control()
    let fixture = Instance(12345, Date(timeIntervalSince1970: 1))
    func show(_ label: String, _ effects: [Effect]) {
        print(label, effects.map { String(describing: $0) }.joined(separator:" · "))
    }
    show("模拟按住", controller.down())
    show("发现实例", controller.observe(fixture))
    show("尚未就绪",controller.ready(1, fixture, listening:false, stream:true, route:true, isolated:true))
    show("就绪后直接送音",controller.ready(1, fixture, listening:true, stream:true, route:true, isolated:true))
    show("松开",controller.up())
    show("主页键",controller.quit())
    show("确认退出",controller.observe(nil))
    show("重复通知",controller.observe(nil))
    exit(0)
}
let app = NSApplication.shared
let menu = Menu()
app.setActivationPolicy(.accessory)
app.delegate = menu
app.run()
