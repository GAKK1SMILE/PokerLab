import Foundation
import CoreServices
import Darwin

/// Keep the Launchpad-facing .app directory (and thus its Finder identity)
/// intact. The only item swapped during an update is its signed Contents.
struct InstallError: LocalizedError {
    let message:String
    init(_ message:String) { self.message = message }
    var errorDescription:String? { message }
}

let files = FileManager.default
let root = URL(fileURLWithPath:files.currentDirectoryPath,isDirectory:true)
let source = root.appendingPathComponent("dist/PokerLab.app",isDirectory:true)
let apps = files.homeDirectoryForCurrentUser.appendingPathComponent("Applications",isDirectory:true)
let installed = apps.appendingPathComponent("PokerLab.app",isDirectory:true)
let bundleID = "local.pokerlab.desktop"

func managed(_ app:URL) throws -> Bool {
    let content = app.appendingPathComponent("Contents",isDirectory:true)
    for item in [app,content] {
        let info = try item.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink != true else { return false }
    }
    let data = try Data(contentsOf:content.appendingPathComponent("Info.plist"))
    let info = try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any]
    return info?["CFBundleIdentifier"] as? String == bundleID &&
        info?["CFBundleExecutable"] as? String == "PokerLab" &&
        info?["PokerLabLocalBuild"] as? Bool == true
}

func verify(_ url:URL) throws {
    guard try managed(url) else { throw InstallError("未识别的应用包，保留原文件") }
    let task = Process()
    task.executableURL = URL(fileURLWithPath:"/usr/bin/codesign")
    task.arguments = ["--verify","--strict",url.path]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw InstallError("应用签名无效，未完成安装") }
}

func move(_ a:URL,_ b:URL,_ flag:Int32) throws {
    guard renamex_np(a.path,b.path,UInt32(flag)) == 0 else {
        throw InstallError("无法原子更新 \(b.path) · "+String(cString:strerror(errno)))
    }
}

func install(refresh: Bool) throws {
    let exists = files.fileExists(atPath:installed.path)
    if !exists && refresh { return }
    if exists && (try? managed(installed)) != true {
        if refresh { print("同名应用未由本工程安装，已跳过同步"); return }
        throw InstallError("应用程序目录已有其他同名项目，未覆盖")
    }
    try verify(source)
    if exists { try verify(installed) }
    try files.createDirectory(at:apps,withIntermediateDirectories:true)
    let scratch = try files.url(for:.itemReplacementDirectory,in:.userDomainMask,appropriateFor:apps,create:true)
    let staged = scratch.appendingPathComponent("PokerLab.app",isDirectory:true)
    try files.copyItem(at:source,to:staged)
    try verify(staged)
    if exists {
        let a = staged.appendingPathComponent("Contents")
        let b = installed.appendingPathComponent("Contents")
        try move(a,b,RENAME_SWAP)
        do { try verify(installed) }
        catch {
            try move(a,b,RENAME_SWAP)
            throw error
        }
    } else {
        try move(staged,installed,RENAME_EXCL)
        try verify(installed)
    }
    // Only the temporary staging area created above is retired. There is
    // no removal or re-creation of the user's Launchpad entry.
    try? files.removeItem(at:scratch)
    let status = LSRegisterURL(installed as CFURL,true)
    guard status == noErr else { throw InstallError("安装成功，系统注册返回 \(status)") }
    print(exists ? "已更新程序内容，保留启动台入口" : "已安装并注册启动台入口",installed.path)
}

do { try install(refresh:CommandLine.arguments.contains("--refresh")) }
catch {
    FileHandle.standardError.write(Data(("安装失败　"+error.localizedDescription+"\n").utf8))
    exit(1)
}
