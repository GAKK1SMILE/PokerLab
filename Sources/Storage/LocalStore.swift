import Foundation
import SwiftData
import Training
import Content
import PokerCore

public struct Archive: Codable, Sendable {
    public let version: Int
    public let exported: Date
    public let content: String
    public let learner: Learner
    public init(_ state: Learner, catalog: Catalog) {
        version = 1; exported = Date(); content = catalog.contentVersion; learner = state
    }
    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
    public static func preview(_ data: Data, catalog: Catalog) throws -> Archive {
        let file = try JSONDecoder().decode(Self.self,from:data)
        guard file.version == 1 else { throw LabError("无法恢复该版本的备份") }
        try file.learner.validate(catalog:catalog)
        return file
    }
}

/// One row per session, answer and private hand. A submit and its progress
/// live in the same ModelContext save. Unchanged rows are never rewritten.
@MainActor public final class LocalStore {
    public static var defaultDirectory: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("PokerLab",isDirectory:true)
    }
    public let directory: URL
    private let container: ModelContainer
    private let context: ModelContext
    private var rows: [String:Record] = [:]
    private var current: Learner?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(directory: URL? = nil, memory: Bool = false) throws {
        self.directory = directory ?? Self.defaultDirectory
        let config: ModelConfiguration
        if memory {
            config = ModelConfiguration(isStoredInMemoryOnly:true,cloudKitDatabase:.none)
        } else {
            try FileManager.default.createDirectory(at:self.directory,withIntermediateDirectories:true)
            config = ModelConfiguration(url:self.directory.appendingPathComponent("PokerLab.store"),cloudKitDatabase:.none)
        }
        container = try ModelContainer(for:Record.self,configurations:config)
        context = ModelContext(container)
        context.autosaveEnabled = false
        encoder.outputFormatting = [.sortedKeys]
    }
    public func load(catalog: Catalog) throws -> Learner {
        var records: [String:Record] = [:]
        for row in try context.fetch(FetchDescriptor<Record>()) {
            guard records.updateValue(row,forKey:row.key) == nil else { throw LabError("记录键重复，已停止写入") }
        }
        if !records.isEmpty && records["settings"] == nil { throw LabError("学习记录缺少索引，已保留原库") }
        var state = try records["settings"].map { try decoder.decode(Learner.self,from:$0.payload) } ?? Learner()
        for (k,row) in records {
            if k.hasPrefix("s:") { state.sessions[String(k.dropFirst(2))] = try decoder.decode(Session.self,from:row.payload) }
            else if k.hasPrefix("a:") { state.attempts[String(k.dropFirst(2))] = try decoder.decode(Attempt.self,from:row.payload) }
            else if k.hasPrefix("h:") { state.hands[String(k.dropFirst(2))] = try decoder.decode(HandHistory.self,from:row.payload) }
            else if k != "settings" { throw LabError("记录来自更新版本，已保留原库") }
        }
        try state.validate(catalog:catalog)
        rows = records; current = state
        return state
    }
    public func save(_ state: Learner) throws {
        guard let last = current else { throw LabError("学习库尚未通过校验，暂不写入") }
        guard state != last else { return }
        var next = rows
        func upsert(_ key: String, _ data: Data) {
            if let record = next[key] {
                if record.payload != data { record.payload = data }
            } else {
                let row = Record(key:key,payload:data)
                context.insert(row); next[key] = row
            }
        }
        func sync<T: Equatable & Encodable>(_ prefix: String, _ old: [String:T], _ new: [String:T]) throws {
            // An unchanged Swift dictionary shares its backing storage.
            // A single metadata change need not scan session and hand rows.
            guard old != new else { return }
            for (id,value) in new where old[id] != value { upsert(prefix+id,try encoder.encode(value)) }
            for id in old.keys where new[id] == nil {
                if let row = next.removeValue(forKey:prefix+id) { context.delete(row) }
            }
        }
        do {
            try sync("s:",last.sessions,state.sessions)
            try sync("a:",last.attempts,state.attempts)
            try sync("h:",last.hands,state.hands)
            func metadata(_ value:Learner) -> Learner {
                var head = value
                head.sessions = [:]; head.attempts = [:]; head.hands = [:]
                return head
            }
            let head = metadata(state)
            if next["settings"] == nil || head != metadata(last) {
                upsert("settings",try encoder.encode(head))
            }
            try context.save()
            rows = next; current = state
        } catch {
            context.rollback()
            throw error
        }
    }
    @discardableResult public func restore(_ file: Archive, catalog: Catalog) throws -> URL {
        guard let current, file.version == 1 else { throw LabError("请先打开原库并校验备份") }
        try file.learner.validate(catalog:catalog)
        let folder = directory.appendingPathComponent("Backups",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let backup = folder.appendingPathComponent("before-restore-\(UUID().uuidString).json")
        try Archive(current,catalog:catalog).data().write(to:backup,options:.atomic)
        try save(file.learner)
        return backup
    }
}
