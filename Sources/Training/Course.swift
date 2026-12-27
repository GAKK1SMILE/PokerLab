import Content
import Foundation

/// One ordering for the gallery, the current topic and post-answer navigation.
/// Catalog order expresses teaching order. Difficulty is a label, not a sort key.
public struct Course: Sendable {
    public let areas:[Area]
    public let topics:[Topic]
    public let levels:[Level]
    private let byArea:[String:[Topic]]
    private let byTopic:[String:[Level]]
    private let topicIndex:[String:Int]
    private let levelIndex:[String:Int]

    public init(_ catalog:Catalog) {
        areas = catalog.areas
        let sections = Dictionary(grouping:catalog.modules,by:\.areaId)
        let groups = Dictionary(grouping:catalog.levels,by:\.moduleId)
        let ordered = catalog.areas.flatMap { sections[$0.id] ?? [] }
        let lessons = ordered.flatMap { groups[$0.id] ?? [] }
        byArea = sections
        byTopic = groups
        topics = ordered
        levels = lessons
        topicIndex = Dictionary(uniqueKeysWithValues:ordered.indices.map { (ordered[$0].id,$0) })
        levelIndex = Dictionary(uniqueKeysWithValues:lessons.indices.map { (lessons[$0].id,$0) })
    }

    public func topics(in area:String) -> [Topic] { byArea[area] ?? [] }
    public func levels(in topic:String) -> [Level] { byTopic[topic] ?? [] }
    public func areaLevels(_ id:String) -> [Level] { topics(in:id).flatMap { levels(in:$0.id) } }
    public func area(_ id:String) -> Area? { areas.first { $0.id == id } }
    public func topic(_ id:String) -> Topic? { topicIndex[id].map { topics[$0] } }
    public func level(_ id:String) -> Level? { levelIndex[id].map { levels[$0] } }
    public func neighbor(of id:String,offset:Int) -> Level? {
        guard let i = levelIndex[id], levels.indices.contains(i+offset) else { return nil }
        return levels[i+offset]
    }
    public func followingTopic(_ id:String) -> Topic? {
        guard let i = topicIndex[id],topics.indices.contains(i+1) else { return nil }
        return topics[i+1]
    }
    public func nextLabel(after source:Level) -> String {
        guard let next = neighbor(of:source.id,offset:1) else { return "回到图录" }
        if source.areaId != next.areaId { return "下一区" }
        return source.moduleId == next.moduleId ? "下一关":"下一专题"
    }
}

/// This is coverage, separate from challenge stars and mastery. A paused
/// exercise can be resumed. Merely viewing a page or skipping does not count.
public struct CourseProgress: Sendable {
    public let practiced:Set<String>
    private let active:[String:Session]
    private let recent: [String:Date]
    private let draftDates:[String:Date]
    public init(_ user:Learner) {
        var done = Set<String>(), latest = [String:Date]()
        var drafts = [String:Session](), dates = [String:Date]()
        for record in user.attempts.values where !record.skipped && record.problem.routeID == nil && user.reviewable(record) {
            done.insert(record.levelID)
            // A review, mix or random-ten session should not redirect the
            // main learning sequence away from the learner's last lesson.
            if [.practice,.challenge,.quick].contains(record.mode) {
                latest[record.levelID] = max(latest[record.levelID] ?? .distantPast,record.date)
            }
        }
        for s in user.sessions.values where s.isActive && !s.feedback && s.isCourseSession {
            let date = s.recordIDs.last.flatMap { user.attempts[$0]?.date } ?? s.created
            if date > (dates[s.level] ?? .distantPast) {
                drafts[s.level] = s
                dates[s.level] = date
            }
        }
        practiced = done
        recent = latest
        active = drafts
        draftDates = dates
    }
    public func draft(for level:String) -> Session? { active[level] }
    public func count(in levels:[Level]) -> Int {
        levels.reduce(0) { $0 + (practiced.contains($1.id) ? 1 : 0) }
    }
    /// Resume a current draft first. Otherwise start immediately after the
    /// last practiced lesson and circle back only to fill any remaining gaps.
    public func suggestion(in levels:[Level]) -> Level? {
        guard !levels.isEmpty else { return nil }
        var start = 0, draft:Level?
        var lastDate = Date.distantPast, draftDate = Date.distantPast
        for (i,item) in levels.enumerated() {
            if let date = recent[item.id],date >= lastDate {
                start = i+1
                lastDate = date
            }
            if let date = draftDates[item.id],date > draftDate {
                draft = item
                draftDate = date
            }
        }
        if let draft,draftDate >= lastDate { return draft }
        for k in levels.indices {
            let item = levels[(start+k)%levels.count]
            if !practiced.contains(item.id) { return item }
        }
        return draft
    }
}

public extension Session {
    var isCourseSession:Bool {
        (mode == .practice || mode == .quick || mode == .challenge) && current.routeID == nil
    }
    var hasNextLessonAction:Bool { isCourseSession && mode != .challenge && problems.count == 1 }
}

public extension Mode {
    /// Preserve old persisted enum values for previously completed exercises.
    var displayName:String { self == .route ? "综合练习":rawValue }
}

public struct CourseTerms:Sendable {
    public let core:[Concept], more:[Concept]
    public let disclosure:String
    public init(level:Level,terms:[Concept]) {
        let introduced = terms.filter { $0.levelId == level.id }
        let priorities:[String]
        switch level.template {
        case "A101": priorities = ["K001","K011","K265"]
        case "C101": priorities = ["K081","K082"]
        default: priorities = []
        }
        let focused = priorities.compactMap { id in terms.first { $0.id == id } }
        let ordered = introduced.isEmpty ? terms:introduced
        let leading = focused.isEmpty ? Array(ordered.prefix(3)):focused
        let keys = Set(leading.map(\.id))
        let rest = terms.filter { !keys.contains($0.id) }
        core = leading
        more = rest
        let name = level.template == "A101" ? "牌型与规则" :
            rest.allSatisfy { $0.levelId != level.id } ? "补充概念":"更多概念"
        disclosure = name+" · "+String(rest.count)
    }
}
