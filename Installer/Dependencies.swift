import Foundation
import AppKit
import CryptoKit
import CoreServices
import Security

struct SetupError: LocalizedError {
    let message: String
    init(_ message:String) { self.message = message }
    var errorDescription: String? { message }
}
func runTool(_ tool:String, _ args:[String]) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath:tool)
    p.arguments=args
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    p.environment = ["PATH":"/usr/bin:/bin:/usr/sbin:/sbin","HOME":NSHomeDirectory(), "TMPDIR":NSTemporaryDirectory()]
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw SetupError("Could not finish the requested operation (\(p.terminationStatus)).") }
}

// Mark external downloads at the point of receipt. Preserve existing system
// metadata on copies. A local build of the controller is not a web download.
enum Provenance {
    static func properties(_ item:URL) throws -> [String:Any]? {
        let fields=try (item as NSURL).resourceValues(forKeys:[.quarantinePropertiesKey])
        return fields[.quarantinePropertiesKey] as? [String:Any]
    }
    static func protect(_ item:URL, from origin:URL) throws {
        if try properties(item) != nil {return}
        let fields:[String:Any]=[kLSQuarantineTypeKey as String:kLSQuarantineTypeWebDownload,
                                  kLSQuarantineDataURLKey as String:origin]
        try mark(item,fields)
    }
    static func inherit(_ source:URL, _ copy:URL) throws {
        if let existing=try properties(source),try properties(copy)==nil {try mark(copy,existing)}
    }
    private static func mark(_ item:URL, _ fields:[String:Any]) throws {
        try (item as NSURL).setResourceValue(fields,forKey:.quarantinePropertiesKey)
        guard try properties(item) != nil else {throw SetupError("Could not preserve download information.")}
    }
}

// No request is made until the person accepts the displayed download plan.
// A redirect can change hosts only for the upstream binary attached to a release.
final class DownloadPolicy: NSObject, URLSessionTaskDelegate, URLSessionDownloadDelegate, @unchecked Sendable {
    static func allowed(_ url:URL?) -> Bool {
        guard let url, url.scheme=="https", url.user==nil, url.password==nil,
              url.port==nil || url.port==443, let host=url.host?.lowercased() else {return false}
        return ["existential.audio","www.existential.audio","github.com","release-assets.githubusercontent.com","objects.githubusercontent.com"].contains(host)
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void) {
        let original=task.originalRequest?.url?.host?.lowercased()
        let isDriver=original=="existential.audio"
        let target=request.url?.host?.lowercased() ?? ""
        let sameGroup=isDriver ? ["existential.audio","www.existential.audio"].contains(target)
                             : original=="github.com" && ["github.com","release-assets.githubusercontent.com","objects.githubusercontent.com"].contains(target)
        completionHandler(Self.allowed(request.url) && sameGroup ? request : nil)
    }
    func urlSession(_ session:URLSession, downloadTask:URLSessionDownloadTask, didWriteData:Int64, totalBytesWritten:Int64,totalBytesExpectedToWrite:Int64) {
        if max(totalBytesWritten,totalBytesExpectedToWrite)>14_000_000 {downloadTask.cancel()}
    }
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL) {}
}

enum Dependency: String, CaseIterable {
    case bridge = "OpenVoiceBridge-macOS-0.4.0.dmg"
    case two = "BlackHole2ch-0.7.1.pkg"
    case sixteen = "BlackHole16ch-0.7.1.pkg"
    var source: URL {
        let origin = self == .bridge ? "https://github.com/nijez/open-voice-bridge/releases/download/v0.4.0/" : "https://existential.audio/downloads/"
        return URL(string:origin+rawValue)!
    }
    var pin:(Int,String) {
        switch self {
        case .bridge: return (12973308,"d2bdd05473e5c445c1ee0d345e4c91aaaaa5ec5df30e8960d3430826056003c2")
        case .two: return (103021,"57b540f27a3e29c37e310e01bee0fdfab76733087e47f997ef9dccf851400dcf")
        case .sixteen: return (103302,"57254e2f76cd40db7f3f715238b1a2cb2bd08819d38abf4087f2944f71a3641a")
        }
    }
    func verify(_ file:URL) throws {
        let meta = try file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard meta.isRegularFile == true, meta.isSymbolicLink != true, meta.fileSize == pin.0,
              try SHA256.hash(data:Data(contentsOf:file)).map({String(format:"%02x",$0)}).joined()==pin.1 else {
            throw SetupError("Verification failed for \(rawValue). The file will not be opened.")
        }
    }
    func fetch() async throws -> URL {
        do {return try await fetchOnce()}
        catch let failure as URLError where [.timedOut,.networkConnectionLost,.cannotConnectToHost].contains(failure.code) {
            try await Task.sleep(nanoseconds:750_000_000)
            return try await fetchOnce()
        }
    }
    private func fetchOnce() async throws -> URL {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache=nil
        config.httpCookieStorage=nil
        config.urlCredentialStorage=nil
        config.timeoutIntervalForResource=100
        config.timeoutIntervalForRequest=25
        let session=URLSession(configuration:config)
        defer {session.invalidateAndCancel()}
        let (file,response)=try await session.download(for:URLRequest(url:source),delegate:DownloadPolicy())
        defer {try? FileManager.default.removeItem(at:file)}
        guard let http=response as? HTTPURLResponse, http.statusCode==200, DownloadPolicy.allowed(response.url) else {throw SetupError("Download unavailable. Use the publisher link in the guide.")}
        try verify(file)
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("holdtotask-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let dest=folder.appendingPathComponent(rawValue)
        try fm.moveItem(at:file,to:dest)
        try Provenance.protect(dest,from:source)
        return dest
    }
    static var bridgeCandidates:[URL] {
        [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),URL(fileURLWithPath:"/Applications")].map{$0.appendingPathComponent("小米遥控器桥接.app")}
    }
    static var bridgeURL:URL? {
        let present=bridgeCandidates.filter {FileManager.default.fileExists(atPath:$0.path)}
        guard present.count==1, let url=present.first, url.resolvingSymlinksInPath().standardizedFileURL.path==url.standardizedFileURL.path, (try? checkBridge()) != nil else {return nil}
        return url
    }
    static func validateBridge(_ url:URL) throws {
        let rule = #"identifier "com.kingwell.XiaomiRemoteBridgeMac" and anchor apple generic and certificate leaf[subject.OU] = "T486HD59BP""#
        guard let bundle=Bundle(url:url),bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String=="0.4.0" else { throw SetupError("Unexpected Open Voice Bridge build.") }
        try runTool("/usr/bin/codesign",["--verify","--strict","-R="+rule,url.path])
    }
    // Caller supplies a fresh staging folder next to the final destination.
    static func stageBridge(_ image:URL, at staging:URL) throws {
        try Dependency.bridge.verify(image)
        let fm=FileManager.default
        let mount=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:mount,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { _ = rmdir(mount.path) }
        try runTool("/usr/bin/hdiutil",["attach","-readonly","-mountpoint",mount.path,"-noautoopen","-nobrowse",image.path])
        defer {try? runTool("/usr/bin/hdiutil",["detach",mount.path])}
        let app=mount.appendingPathComponent("小米遥控器桥接.app")
        guard try app.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {throw SetupError("Unexpected app link.")}
        try validateBridge(app)
        try fm.copyItem(at:app,to:staging)
        try Provenance.inherit(image,staging)
        try Provenance.protect(staging,from:Dependency.bridge.source)
        try validateBridge(staging)
    }
    static func installBridge(_ image:URL) throws {
        let fm=FileManager.default
        guard getuid() != 0, getuid()==geteuid(), let dest=bridgeCandidates.first,
              !bridgeCandidates.contains(where:{fm.fileExists(atPath:$0.path)}) else {throw SetupError("An existing bridge must be checked manually.")}
        let parent=dest.deletingLastPathComponent()
        try fm.createDirectory(at:parent,withIntermediateDirectories:true)
        let attrs=try fm.attributesOfItem(atPath:parent.path)
        guard (attrs[.ownerAccountID] as? NSNumber)?.uint32Value==getuid(),
              parent.resolvingSymlinksInPath().path==parent.path else {throw SetupError("Check the Applications folder.")}
        let temp=parent.appendingPathComponent(".holdtotask-"+UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:temp)}
        let staged=temp.appendingPathComponent(dest.lastPathComponent)
        try stageBridge(image,at:staged)
        guard renamex_np(staged.path,dest.path,UInt32(RENAME_EXCL)) == 0 else {throw SetupError("The bridge destination is occupied or unavailable.")}
        try validateBridge(dest)
    }
    static func selfTest() throws {
        for d in allCases {precondition(DownloadPolicy.allowed(d.source) && d.pin.1.count==64)}
        for bad in ["http://github.com/test","https://github.com.example.com","https://example.org","https://existential.audio:8080"] {precondition(!DownloadPolicy.allowed(URL(string:bad)))}
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data(repeating:0,count:Dependency.two.pin.0).write(to:path,options:.withoutOverwriting)
        defer {try? FileManager.default.removeItem(at:path)}
        precondition((try? Dependency.two.verify(path)) == nil)
        try Provenance.protect(path,from:Dependency.two.source)
        let verified=try Provenance.properties(path) != nil
        precondition(verified)
    }
}
