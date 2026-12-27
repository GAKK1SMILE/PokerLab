import Foundation
import PokerCore

public struct Area: Decodable, Identifiable, Sendable {
    public let id: String, title: String, goal: String
}
public struct Topic: Decodable, Identifiable, Sendable {
    public let id: String, title: String, areaId: String
}
public struct Level: Decodable, Identifiable, Hashable, Sendable {
    public let id: String, areaId: String, moduleId: String, title: String, difficulty: Int
    public let interaction: String, task: String, check: String, variation: String
    public let tags: [String], answerBasis: String, related: [String], conceptIds: [String]
    public let trainingConstraints: String
    public let generator: String?
    public var template: String { generator ?? id }
    public var street: String {
        switch moduleId {
        case "B1","B2","B3": return "翻前"
        case "C1","C2": return "翻牌"
        case "C3": return "转牌"
        case "C4","D2": return "河牌"
        default:
            return ["翻前","翻牌","转牌","河牌"].first(where: { (title+task+trainingConstraints).contains($0) }) ?? "跨街"
        }
    }
}
public struct Concept: Decodable, Identifiable, Hashable, Sendable {
    public let id: String, levelId: String, zh: String, en: String, definition: String, caution: String, example: String, links: [String]
}
public struct Route: Decodable, Identifiable, Sendable {
    public let id: String, title: String, goal: String, diagnostic: String, pitfall: String, exitTask: String, levelIds: [String]
}
public struct Batch: Decodable, Identifiable, Sendable { public let id: String, title: String, levelIds: [String] }
public struct Lesson: Decodable, Sendable {
    public let intuition: String
    public let contrast: String
}
private struct LessonFile: Decodable {
    let version: Int, moduleId: String, lessons: [String:Lesson]
}
public struct Catalog: Decodable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, contentVersion, areas, modules, levels, concepts, buildBatches
        case legacyRoutes = "routes"
        case interactionLegend, difficultyLegend, answerBasisLegend, guides
    }
    private var levelIDs: [String:Int] = [:]
    private var conceptIDs: [String:Int] = [:]
    private let documents = SearchDocuments()
    public private(set) var guides: [String:Lesson]?
    public func guide(for level: Level) -> Lesson? { guides?[level.id] ?? guides?[level.template] }
    public let schemaVersion: Int, contentVersion: String, areas: [Area], modules: [Topic], levels: [Level]
    public let concepts: [Concept], buildBatches: [Batch]
    // Optional metadata used only to reproduce older integrated exercises.
    // The gallery and its sequence do not depend on it.
    private let legacyRoutes:[Route]?
    public var routes:[Route] { legacyRoutes ?? [] }
    public let interactionLegend: [String:String], difficultyLegend: [String:String], answerBasisLegend: [String:String]
    public static var dataURL: URL? {
        Bundle.main.url(forResource:"PokerLab-Levels",withExtension:"json")
            ?? Bundle.module.url(forResource:"PokerLab-Levels",withExtension:"json")
    }
    public static func load(from file: URL? = nil) throws -> Catalog {
        guard let url = file ?? dataURL else { throw ContentError("随附的课程清单缺失") }
        var catalog = try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
        let directory = dataURL?.deletingLastPathComponent().appendingPathComponent("Guides",isDirectory:true)
        var notes: [String:Lesson] = [:]
        for topic in catalog.modules {
            guard let path = directory?.appendingPathComponent(topic.id+".json") else { throw ContentError("缺少专题讲解目录") }
            let chapter = try JSONDecoder().decode(LessonFile.self,from:Data(contentsOf:path))
            guard chapter.moduleId == topic.id && chapter.version == 1 else { throw ContentError("专题讲解版本不兼容") }
            for (id,lesson) in chapter.lessons {
                guard notes[id] == nil, !lesson.intuition.isEmpty, !lesson.contrast.isEmpty else { throw ContentError("讲解重复或缺失") }
                notes[id] = lesson
            }
        }
        catalog.guides = notes
        try catalog.validate()
        // Only build the maps after checking for duplicate IDs.
        catalog.levelIDs = Dictionary(uniqueKeysWithValues:catalog.levels.indices.map { (catalog.levels[$0].id,$0) })
        catalog.conceptIDs = Dictionary(uniqueKeysWithValues:catalog.concepts.indices.map { (catalog.concepts[$0].id,$0) })
        return catalog
    }
    public func validate() throws {
        let ids = Set(levels.map(\.id)), cards = Set(concepts.map(\.id))
        guard schemaVersion == 1, ids.count == levels.count, cards.count == concepts.count,
              Set(areas.map(\.id)).count == areas.count, Set(modules.map(\.id)).count == modules.count,
              Set(modules.map(\.areaId)) == Set(areas.map(\.id)),
              Set(levels.map(\.moduleId)) == Set(modules.map(\.id)),
              buildBatches.flatMap(\.levelIds).sorted() == ids.sorted()
        else { throw ContentError("清单版本、唯一标识或专题覆盖不合法") }
        for l in levels {
            guard modules.contains(where: { $0.id == l.moduleId && $0.areaId == l.areaId }),
                  areas.contains(where: { $0.id == l.areaId }),
                  guide(for:l) != nil, !l.conceptIds.isEmpty, Set(l.conceptIds).isSubset(of:cards), Set(l.related).isSubset(of:ids),
                  (1...4).contains(l.difficulty), interactionLegend[l.interaction] != nil,
                  !l.trainingConstraints.isEmpty, !l.task.isEmpty, !l.check.isEmpty, !l.variation.isEmpty
            else { throw ContentError("关卡 \(l.id) 的关联或训练条件不完整") }
        }
        for k in concepts where !ids.contains(k.levelId) || !Set(k.links).isSubset(of:ids) {
            throw ContentError("概念 \(k.id) 的关联关卡不存在")
        }
    }
    public func level(_ id: String) -> Level? {
        if levelIDs.isEmpty { return levels.first { $0.id == id } }
        return levelIDs[id].map { levels[$0] }
    }
    public func concept(_ id: String) -> Concept? {
        if conceptIDs.isEmpty { return concepts.first { $0.id == id } }
        return conceptIDs[id].map { concepts[$0] }
    }
    public func route(_ id: String) -> Route? { routes.first { $0.id == id } }
    public static func normalize(_ s: String) -> String {
        s.folding(options:[.widthInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            .filter { !$0.isWhitespace && !"-−–‑_".contains($0) }
    }
    private func matched<T>(_ rows:[T], fields:[[String]], query:String, handRank:Int, related:(T)->Bool) -> [T] {
        // Ranking is stable within a bucket. A hand-class link is an
        // exact match at its original field, after any earlier fields.
        var buckets = Array(repeating:[T](),count:(fields.first?.count ?? 0)+1)
        for i in rows.indices {
            let row = rows[i]
            for (rank,s) in fields[i].enumerated() {
                if rank == handRank && related(row) {
                    buckets[0].append(row)
                    break
                }
                if !s.isEmpty && s.contains(query) {
                    buckets[s==query ? 0:rank+1].append(row)
                    break
                }
            }
        }
        return buckets.flatMap { $0 }
    }
    private static let aliases: [String:String] = [
        "K024":"底池保本线 跟注门槛 pot odds", "K025":"摊牌权益 equity", "K017":"成牌概率 命中概率",
        "K033":"169格 1326组合 手牌矩阵", "K068":"3-bet 3bet 三次下注",
        "K073":"4bet 4-bet 四次下注", "K077":"5bet 5-bet 五次下注", "K099":"Cbet C-bet 持续下注",
        "K150":"GTO", "K165":"MDF", "K162":"空气牌下注率 诈唬比例 bluff frequency", "K163":"诈唬价值比",
        "K172":"高频行动 主动作", "K173":"高EV行动 EV损失", "K187":"Wilson", "K218":"SPR"
    ]
    public static func handName(_ q: String) -> String? {
        let input = normalize(q).replacingOccurrences(of:"10",with:"t")
        guard (2...4).contains(input.count) else { return nil }
        if let cards = try? Cards.parse(input), cards.count == 2 { return Cards.handClass(cards[0],cards[1]) }
        return Cards.grid.first { $0.lowercased() == input.lowercased() }
    }
    private static func handTopics(_ q:String) -> Set<String> {
        guard let name = handName(q) else { return [] }
        var topics: Set<String> = ["K033","K034","K045"]
        if name.count == 2 { topics.insert("K270") }
        else if name.last == "o" { topics.insert("K049") }
        else {
            let chars = Array(name)
            let gap = Cards.ranks.firstIndex(of:String(chars[0]))! - Cards.ranks.firstIndex(of:String(chars[1]))!
            if gap == 1 { topics.insert("K048") }
            if gap == 2 { topics.insert("K271") }
        }
        return topics
    }
    private func index() -> SearchDocuments.Index {
        documents.load {
            let lessonFields = levels.map { l -> [String] in
                let cards = l.conceptIds.compactMap(concept)
                let names = cards.map { $0.zh+" "+$0.en+" "+(Self.aliases[$0.id] ?? "") }.joined(separator:" ")
                let text = l.task+l.check+l.variation+l.trainingConstraints+cards.map(\.example).joined()
                return [l.id,names,l.title,l.tags.joined(separator:" "),text].map(Self.normalize)
            }
            let termFields = concepts.map { k -> [String] in
                let l = level(k.levelId)
                return [k.zh,k.en,Self.aliases[k.id] ?? "",k.id,k.levelId,l?.title ?? "",
                        l?.tags.joined(separator:" ") ?? "",k.definition+k.caution+k.example].map(Self.normalize)
            }
            return .init(levels:lessonFields,terms:termFields)
        }
    }
    public func prepareSearch() { _ = index() }
    public func searchLevels(_ query: String) -> [Level] {
        let key = Self.normalize(query)
        guard !key.isEmpty else { return levels }
        let topics = Self.handTopics(key)
        return matched(levels,fields:index().levels,query:key,handRank:1) { row in
            !topics.isEmpty && !topics.isDisjoint(with:row.conceptIds)
        }
    }
    public func searchConcepts(_ query: String) -> [Concept] {
        let key = Self.normalize(query)
        guard !key.isEmpty else { return concepts }
        let topics = Self.handTopics(key)
        return matched(concepts,fields:index().terms,query:key,handRank:2) { topics.contains($0.id) }
    }
}

/// The catalog content is immutable. Copies share only this once-built
/// index. The lock guards initialization and all reads of the optional.
private final class SearchDocuments: @unchecked Sendable {
    struct Index: Sendable {
        let levels: [[String]]
        let terms: [[String]]
    }
    private let lock = NSLock()
    private var index: Index?
    func load(_ build: () -> Index) -> Index {
        lock.withLock {
            if let index { return index }
            let value = build()
            index = value
            return value
        }
    }
}
public struct ContentError: LocalizedError {
    let message: String
    public init(_ s: String) { message = s }
    public var errorDescription: String? { message }
}
