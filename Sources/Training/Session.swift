import Foundation
import Content
import PokerCore

public enum Mode: String, Codable, Sendable {
    case quick = "只选动作", route = "路线迁移", practice = "自由练习", challenge = "挑战 5 题", mix = "自选混练", ten = "连续十手", retry = "原题重做", variant = "单条件变式"
    public var canFinishEarly: Bool { self == .mix || self == .ten }
}
public struct Session: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let mode: Mode
    public let seed: UInt32
    public var problems: [Exercise]
    public var index: Int = 0
    public var draft = Draft()
    public var feedback = false
    public var ended = false
    public var abandoned = false
    public var immediate: Bool
    public var created: Date
    public var recordIDs: [String] = []
    public var current: Exercise { problems[min(index,problems.count-1)] }
    public var submissionID: String { id+"-"+String(index) }
    public var isActive: Bool { !ended && !abandoned }
    public var level: String { problems.first?.levelID ?? "" }
    public var independentTarget: Int { mode == .challenge ? 5 : problems.count }
    public init(_ questions: [Exercise], mode: Mode, seed: UInt32, immediate: Bool, now: Date = Date(), id: String = UUID().uuidString) {
        self.id = id; self.mode = mode; self.seed = seed; self.problems = questions
        self.immediate = immediate; self.created = now
    }
    public mutating func advance() {
        feedback = false
        if index+1 >= problems.count { ended = true }
        else { index += 1; draft = Draft() }
    }
}
public struct Attempt: Identifiable, Hashable, Codable, Sendable {
    public let id: String, sessionID: String, mode: Mode, date: Date
    public let problem: Exercise
    public var draft: Draft
    public let skipped: Bool
    public let first: Bool
    public let recheck: Bool
    public let evaluation: Evaluation
    public var levelID: String { problem.levelID }
    public var independent: Bool { first && !skipped && !draft.hinted && mode != .retry && mode != .variant && problem.routeID == nil }
    public var issue: String {
        if skipped { return "跳过" }
        if !evaluation.correct { return draft.confidence == .high ? "高信心错题" : "结论有误" }
        if evaluation.reason == false { return "动作对、依据错" }
        if draft.confidence == .low { return "低信心答对" }
        return evaluation.reason == nil ? "未填依据" : "结论和依据均对"
    }
    public var needsReview: Bool { !skipped && (!evaluation.correct || evaluation.reason == false || draft.confidence == .low) }
}
public struct Stars: Hashable, Sendable {
    public let answers: Int, reasons: Int, transfers: Int
    public init(_ records: [Attempt]) {
        let set = records.filter(\.independent)
        answers = set.filter(\.evaluation.correct).count
        reasons = set.filter { $0.evaluation.reason == true }.count
        transfers = set.filter { $0.problem.transfer && $0.evaluation.both }.count
    }
    public var earned: [Bool] { [answers >= 4,reasons >= 4,transfers >= 2] }
    public var total: Int { earned.filter { $0 }.count }
}
public struct Competency: Sendable {
    public let count: Int, both: Int, transfers: Int
    public var stable: Bool { count >= 10 && both >= 8 && transfers >= 2 }
    public var label: String { count < 10 ? "样本 \(count)/10" : stable ? "稳定" : "继续巩固" }
    public init(_ records: [Attempt]) {
        var keys = Set<String>()
        var selected = [Attempt]()
        for record in Learner.mostRecent(records) {
            guard record.independent, record.evaluation.reason != nil,
                  keys.insert(record.problem.scenario).inserted else { continue }
            selected.append(record)
            if selected.count == 10 { break }
        }
        count = selected.count; both = selected.filter(\.evaluation.both).count
        transfers = selected.filter { $0.problem.transfer && $0.evaluation.both }.count
    }
}
public struct ReviewItem: Hashable, Codable, Sendable {
    public var interval = 0
    public var last: Date
    public var due: Date { last.addingTimeInterval(Double([1,3,7,14][min(3,max(0,interval))])*86400) }
}
public struct LabRecord: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID().uuidString
    public var date = Date()
    public var deal: Deal
    public var choice: Verdict?
    public var estimate: Double?
    public var equity: Double?
    public var verdict: Verdict?
    public var marked: Bool
    public init(deal: Deal, choice: Verdict?, estimate: Double?, result: Odds?, marked: Bool) {
        self.deal = deal; self.choice = choice; self.estimate = estimate
        equity = result?.equity; verdict = result?.price(pot:deal.pot,bet:deal.bet).action; self.marked = marked
    }
}
public struct Learner: Codable, Sendable, Equatable {
    public var schema = 1
    public var sessions: [String:Session] = [:]
    public var attempts: [String:Attempt] = [:]
    public var favorites: Set<String> = []
    public var notes: [String:String] = [:]
    public var review: [String:ReviewItem] = [:]
    public var spaced = false
    public var hands: [String:HandHistory] = [:]
    public var lab: [LabRecord] = []
    public var imported: TeachingTable?
    public init() {}
    public var exampleKeys: Set<String>?
    public var seen: Set<String> { Set(sessions.values.flatMap { $0.problems.flatMap(\.exposure) }).union(exampleKeys ?? []) }
    public func active(_ level: String, mode: Mode) -> Session? {
        sessions.values.filter { $0.level == level && $0.mode == mode && $0.isActive }.max { $0.created < $1.created }
    }
    // Sorting large exercises by moving the full structs is costly. Only
    // sort their integer positions, retaining the existing order for ties.
    static func mostRecent(_ rows: [Attempt]) -> [Attempt] {
        guard rows.count > 1 else { return rows }
        return rows.indices.sorted { rows[$0].date > rows[$1].date }.map { rows[$0] }
    }
    public var ordered: [Attempt] { Self.mostRecent(Array(attempts.values)) }
    public func at(_ level: String) -> [Attempt] {
        Self.mostRecent(attempts.values.filter { $0.levelID == level })
    }
    public func records(_ s: Session) -> [Attempt] { s.recordIDs.compactMap { attempts[$0] } }
    public func challengeScores(_ level: String) -> [Stars] {
        sessions.values.filter { $0.mode == .challenge && $0.level == level && $0.ended && !$0.abandoned }
            .sorted { $0.created > $1.created }.map { Stars(records($0)) }
    }
    public mutating func add(_ s: Session) throws {
        guard !s.problems.isEmpty else { throw LabError("没有生成题目") }
        sessions[s.id] = s
    }
    @discardableResult
    public mutating func submit(_ sessionID: String, expected: String, catalog: Catalog, skip: Bool = false, at now: Date = Date(), replacement: Exercise? = nil) throws -> Attempt? {
        guard var s = sessions[sessionID], s.isActive, !s.feedback, s.submissionID == expected, attempts[expected] == nil else { return nil }
        let q = s.current, draft = s.draft
        guard !skip || s.mode != .challenge else { throw LabError("挑战可暂停或放弃，不能跳过") }
        if !skip, let issue = s.readiness.first { throw LabError(issue.message) }
        if s.mode == .challenge && draft.hinted {
            guard let l = catalog.level(q.levelID) else { throw LabError("未找到原关卡") }
            let new = try replacement ?? Planner.unique(l,catalog:catalog,seed:q.seed ^ 0x59cc861a,transfer:q.transfer,avoiding:seen)
            guard new.levelID == q.levelID, new.transfer == q.transfer, new.exposure.isDisjoint(with:seen) else {
                throw LabError("补题未达到独立性要求")
            }
            s.problems.append(new)
        }
        let prior = attempts.values.filter { $0.problem.scenario == q.scenario }
        let first = prior.isEmpty && s.mode != .retry
        let last = prior.filter { !$0.skipped }.max { $0.date < $1.date }
        let recheck = !first && !draft.hinted && !skip && (last.map {
            $0.sessionID != sessionID && now.timeIntervalSince($0.date) >= 86400
        } ?? false)
        let record = Attempt(id:expected,sessionID:sessionID,mode:s.mode,date:now,problem:q,draft:draft,skipped:skip,first:first,recheck:recheck,evaluation:q.result(draft))
        attempts[expected] = record; s.recordIDs.append(expected)
        if record.needsReview { review[expected] = ReviewItem(last:now) }
        if !skip && !draft.hinted && record.evaluation.both {
            for old in prior where review[old.id] != nil && review[old.id]!.due <= now {
                review[old.id]!.interval = min(3,review[old.id]!.interval+1)
                review[old.id]!.last = now
            }
        }
        if s.immediate && !skip { s.feedback = true } else { s.advance() }
        sessions[sessionID] = s
        return record
    }
    public func validate(catalog: Catalog) throws {
        guard schema == 1 else { throw LabError("学习记录版本不支持") }
        for (id,s) in sessions {
            guard s.id == id, !s.problems.isEmpty, s.problems.indices.contains(s.index),
                  s.recordIDs.count <= s.problems.count,
                  s.recordIDs.enumerated().allSatisfy({ $0.element == s.id+"-"+String($0.offset) }),
                  !s.isActive || s.recordIDs.count == s.index+(s.feedback ? 1 : 0),
                  Set(s.recordIDs).count == s.recordIDs.count,
                  s.recordIDs.allSatisfy({ attempts[$0]?.sessionID == id }),
                  s.draft.frame >= 0, s.draft.frame <= s.current.maximumFrame else { throw LabError("会话题序或关联不完整") }
            if s.mode == .challenge {
                let count = s.problems.count
                let hinted = records(s).filter(\.draft.hinted)
                guard !s.immediate, count == 5+hinted.count,
                      s.problems.filter(\.transfer).count == 2+hinted.filter(\.problem.transfer).count,
                      Set(s.problems.map(\.scenario)).count == count,
                      s.problems.allSatisfy({ $0.levelID == s.level }),
                      !s.ended || s.abandoned || s.recordIDs.count == count else {
                    throw LabError("挑战轮次、迁移题或提示记录不完整")
                }
            }
            for q in s.problems {
                guard catalog.level(q.levelID) != nil else { throw LabError("未识别的关卡 \(q.levelID)") }
                try q.validate()
            }
        }
        for (key,a) in attempts {
            guard key == a.id, let session = sessions[a.sessionID],session.recordIDs.contains(key),
                  let i = session.recordIDs.firstIndex(of:key), session.problems.indices.contains(i),
                  session.problems[i] == a.problem, a.mode == session.mode,
                  a.evaluation.fields.count == a.problem.fields.count,
                  a.skipped || a.draft.validRecordedInput(for:a.problem,mode:a.mode) else { throw LabError("提交与题目快照不匹配") }
            if a.problem.gradingVersion == 1 && a.problem.result(a.draft) != a.evaluation { throw LabError("作答结果与评分版本不符") }
        }
        guard Set(review.keys).isSubset(of:Set(attempts.keys)) else { throw LabError("复习列表有失效关联") }
        guard Set(lab.map(\.id)).count == lab.count, hands.allSatisfy({ $0.key == $0.value.id }) else {
            throw LabError("个人记录标识无效")
        }
        for item in lab { try item.deal.validate() }
        try imported?.validate()
    }
}

public enum Planner {
    public static func unique(_ level: Level, catalog: Catalog, seed: UInt32, transfer: Bool, avoiding: Set<String>) throws -> Exercise {
        var r = DealRandom(seed)
        for _ in 0..<96 {
            try Task.checkCancellation()
            let q = try Generator.make(level,catalog:catalog,seed:r.next(),transfer:transfer)
            if q.exposure.isDisjoint(with:avoiding) { return q }
        }
        throw LabError("没有找到新的独立场景，可从复盘重做原题，或改用自由练习。")
    }
    public static func plan(_ ids: [String], catalog: Catalog, mode: Mode, count: Int = 1,
                            seed: UInt32 = .random(in:.min ... .max), immediate: Bool = true,
                            avoiding: Set<String> = [], now: Date = Date()) throws -> Session {
        guard !ids.isEmpty, (1...20).contains(count) else { throw LabError("请先选择关卡及题数") }
        var r = DealRandom(seed), seen = avoiding, questions = [Exercise]()
        let n = mode == .challenge ? 5 : mode == .ten ? 10 : count
        let order = mode == .ten ? try quickOrder(catalog,rng:&r) : ids
        for i in 0..<n {
            guard let l = catalog.level(order[i%order.count]) else { throw LabError("找不到所选关卡") }
            let transfer = mode == .challenge ? i >= 3 : mode != .ten && mode != .quick && r.index(4) == 0
            let q = try unique(l,catalog:catalog,seed:r.next(),transfer:transfer,avoiding:seen)
            questions.append(mode == .quick || mode == .ten ? try q.decisionOnly() : q); seen.formUnion(q.exposure)
        }
        return Session(questions,mode:mode,seed:seed,immediate:mode == .challenge || mode == .ten ? false : immediate,now:now)
    }
}
