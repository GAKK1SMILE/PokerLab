import Foundation
import Content
import PokerCore

// Match the original POSIX decimal rounding, including halfway cases,
// without rebuilding a formatter and a trailing-zero regex for every cell.
private let decimalStyles = (0...10).map { places in
    FloatingPointFormatStyle<Double>.number.locale(Locale(identifier:"en_US_POSIX"))
        .grouping(.never).precision(.fractionLength(0...places))
}
public func fmt(_ x: Double, _ digits: Int = 2) -> String {
    let number = abs(x) < 0.00000001 ? 0:x
    if decimalStyles.indices.contains(digits) && number.isFinite {
        return number.formatted(decimalStyles[digits])
    }
    let s = String(format:"%.*f",locale:Locale(identifier:"en_US_POSIX"),digits,number)
    return s.contains(".") ? s.replacingOccurrences(of:"\\.?0+$",with:"",options:.regularExpression) : s
}
public func pct(_ x: Double, _ digits: Int = 2) -> String { fmt(100*x,digits) + "%" }
public func bb(_ x: Double) -> String { fmt(x)+" BB" }
public func signed(_ x: Double) -> String {
    if x != 0 && abs(x) < 0.005 { return (x < 0 ? "−" : "+")+"<0.005 BB" }
    return (x > 0 ? "+" : "") + bb(x)
}

public enum FieldKind: String, Codable, Sendable {
    case number, single, multiple, cards, matrix, ordered, slider, allocation
}
public struct Field: Codable, Hashable, Sendable {
    public var title: String
    public var kind: FieldKind
    public var options: [String] = []
    public var acceptable: [[String]] = []
    public var value: Double? = nil
    public var tolerance: Double = 0.00501
    public var unit = ""
    public var upper: Double? = nil
    public var allowsEmpty = false
    /// Explicitly stated in the task. Omitted for unknown-cardinality sets.
    public var requiredCount: Int? = nil
    public var example: [String] {
        if kind == .allocation, let v = value {
            return options.indices.map { fmt(min(1,max(0,v-Double($0))),6) }
        }
        if let value { return [fmt(value,6)] }
        return acceptable.first ?? []
    }
    public var answer: String {
        if kind == .allocation { return "合计 \(fmt(value ?? 0,4))，任意合规分配均可" }
        if let value { return fmt(value,4)+" "+unit }
        return acceptable.prefix(4).map { $0.isEmpty ? "空集" : $0.joined(separator:kind == .ordered ? " → " : "、") }.joined(separator:" 或 ")
    }
    public func isComplete(_ input: [String]) -> Bool {
        issue(input,at:0) == nil
    }
    public func accepts(_ input: [String]) -> Bool {
        guard isComplete(input) else { return false }
        if let v = value {
            return abs(input.compactMap { number(from:$0) }.reduce(0,+)-v) <= tolerance
        }
        return acceptable.contains { kind == .ordered ? $0 == input : Set($0) == Set(input) }
    }
}
public struct Frame: Codable, Hashable, Sendable {
    public let title: String, text: String, board: [Int]
    public init(_ title: String, _ text: String, _ board: [Int] = []) { self.title = title; self.text = text; self.board = board }
}
public struct Exercise: Codable, Hashable, Sendable {
    public var generatorVersion = 1
    public var gradingVersion = 1
    public var contentVersion: String
    public var levelID: String
    public var seed: UInt32
    public var transfer: Bool
    public var variant: Bool
    public var title: String, task: String, basis: String, variation: String, street: String
    public var condition = ""
    public var hero: [Int] = [], board: [Int] = [], other: [Int] = [], dead: [Int] = []
    public var frames: [Frame] = []
    public var lines: [String] = []
    public var columns: [String] = []
    public var rows: [[String]] = []
    public var fields: [Field] = []
    public var reasonOptions: [String] = []
    public var reason = ""
    public var steps: [String] = []
    public var hint = ""
    public var pitfall = ""
    public var key = ""
    public var showdown: String?
    public var actionEV: [String:Double] = [:]
    public var evModel: String?
    public var evIndex: Int?
    public var variantNote: String?
    public var contrast: Contrast?
    public var routeID: String?
    public var scenario: String { levelID + "|" + key }
    public var solution: [[String]] { fields.map(\.example) }
    public var maximumFrame: Int { max(0, frames.count-1) }
    public func validate() throws {
        try Cards.validate(hero+board+other+dead)
        guard !fields.isEmpty, !condition.isEmpty, !steps.isEmpty, !reason.isEmpty, !hint.isEmpty, !key.isEmpty,
              reasonOptions.contains(reason), reasonOptions.count >= 2, Set(reasonOptions).count == reasonOptions.count,
              rows.allSatisfy({ $0.count == columns.count }),
              fields.allSatisfy({ field in
                  (field.upper ?? 1) > 0 && field.tolerance >= 0 && field.accepts(field.example)
                  && (field.requiredCount.map { $0>0 && $0<=field.options.count } ?? true)
                  && ((field.value == nil) == ![FieldKind.number,.slider,.allocation].contains(field.kind))
                  && (field.kind != .slider || field.upper != nil)
                  && Set(field.options).count == field.options.count
                  && field.acceptable.allSatisfy(field.accepts)
                  && (field.kind != .matrix || Set(field.options).isSubset(of:Cards.grid))
              }) else {
            throw LabError("\(levelID) 题面或判分规则不完整，种子 \(seed)")
        }
        if let i = evIndex {
            guard fields.indices.contains(i), fields[i].kind == .single, Set(actionEV.keys) == Set(fields[i].options) else {
                throw LabError("动作收益与题面不匹配")
            }
        }
        for frame in frames { try Cards.validate(hero+frame.board) }
        if let contrast {
            try Cards.validate(contrast.hero+contrast.board+contrast.other+contrast.dead)
            guard contrast.rows.allSatisfy({ $0.count == contrast.columns.count }) else { throw LabError("对照表列不匹配") }
        }
    }
    public func result(_ draft: Draft) -> Evaluation {
        let checks = fields.indices.map { fields[$0].accepts(draft.input($0)) }
        let reasonOK: Bool? = draft.reason.isEmpty ? nil : draft.reason == reason
        var loss: Double?
        if let i = evIndex, let a = draft.input(i).first, let v = actionEV[a], let best = actionEV.values.max() {
            loss = max(0,best-v)
        }
        return Evaluation(fields:checks,reason:reasonOK,loss:loss)
    }

    mutating func number(_ label: String, _ value: Double, _ unit: String = "BB", tolerance: Double = 0.00501) {
        fields.append(Field(title:label,kind:.number,value:value,tolerance:tolerance,unit:unit))
    }
    mutating func percent(_ label: String, _ q: Double) { number(label,100*q,"%") }
    mutating func slider(_ label: String, _ value: Double, _ upper: Double, _ unit: String = "%", tolerance: Double = 0.00501) {
        fields.append(Field(title:label,kind:.slider,value:value,tolerance:tolerance,unit:unit,upper:upper))
    }
    mutating func choose(_ label: String, _ options: [String], _ correct: String) {
        oneOf(label,options,[correct])
    }
    mutating func oneOf(_ label: String, _ options: [String], _ correct: [String]) {
        fields.append(Field(title:label,kind:.single,options:options,acceptable:correct.map { [$0] }))
    }
    mutating func pick(_ label: String, _ options: [String], _ correct: [String], kind: FieldKind = .multiple, empty: Bool = true) {
        fields.append(Field(title:label,kind:kind,options:options,acceptable:[correct],allowsEmpty:empty))
    }
    mutating func cards(_ label: String, _ available: [Int], _ correct: [Int]) {
        pick(label,available.map(Cards.label),correct.sorted().map(Cards.label),kind:.cards)
    }
    mutating func action(_ label: String, _ names: [String], _ values: [Double], model: String) {
        let best = values.max() ?? 0
        evIndex = fields.count; evModel = model
        actionEV = Dictionary(uniqueKeysWithValues:zip(names,values))
        oneOf(label,names,zip(names,values).filter { abs(best-$1) < 1e-9 }.map(\.0))
    }
    mutating func call(_ price: Price, label: String = "只比较跟注与弃牌") {
        if price.action == .uncertain { choose(label,["跟注","弃牌","估计不足"],"估计不足") }
        else { action(label,["跟注","弃牌"],[price.ev,0],model:"单挑终局跟弃") }
    }
    mutating func explain(_ correct: String, _ wrong: String, _ other: String, _ working: [String], hint guidance: String? = nil) {
        reason = correct
        var r = DealRandom(seed ^ 0x88b53a19)
        reasonOptions = r.shuffle([correct,wrong,other])
        steps = working
        hint = guidance ?? correct
        pitfall = wrong
    }
    mutating func finish() throws {
        if key.isEmpty {
            // Exclude presentation, ordering of answers and the seed. Canonicalize suit permutations.
            let cards = [hero,board,other,dead].map(Cards.show).joined(separator:"|")
            let raw = ([condition,cards] + lines + rows.map { $0.joined(separator:"/") } + frames.map { $0.text+Cards.show($0.board) }).joined(separator:"|")
            var suits = [Character:String]()
            var out = ""
            for c in raw {
                if "♠♥♦♣".contains(c) {
                    if suits[c] == nil { suits[c] = "#\(suits.count)" }
                    out += suits[c]!
                } else { out.append(c) }
            }
            key = out
        }
        try validate()
    }
}
public struct Evaluation: Codable, Hashable, Sendable {
    public let fields: [Bool], reason: Bool?, loss: Double?
    public var correct: Bool { !fields.isEmpty && fields.allSatisfy { $0 } }
    public var both: Bool { correct && reason == true }
}
public enum Confidence: String, CaseIterable, Codable, Sendable {
    case none = "未选", low = "较低", medium = "一般", high = "很高"
}
public struct Draft: Hashable, Codable, Sendable {
    public var answers: [[String]] = []
    public var reason = ""
    public var confidence: Confidence = .none
    public var note = ""
    public var flagged = false
    public var hinted = false
    public var frame = 0
    public init() {}
    public func input(_ i: Int) -> [String] { answers.indices.contains(i) ? answers[i] : [] }
    public mutating func set(_ i: Int, _ value: [String]) {
        while answers.count <= i { answers.append([]) }
        answers[i] = value
    }
    public func complete(for q: Exercise, requireReason: Bool) -> Bool {
        readiness(for:q,requireReason:requireReason).canSubmit
    }
}

struct Workshop {
    let id: String
    var q: Exercise
    var r: DealRandom
    let v: Bool
    let t: Bool
    init(_ level: Level, catalog: Catalog, seed: UInt32, transfer: Bool, variant: Bool) {
        id = level.template; r = DealRandom(seed); v = variant; t = transfer
        q = Exercise(contentVersion:catalog.contentVersion, levelID:level.id,seed:seed,transfer:transfer,variant:variant,
                     title:level.title,task:level.task,basis:catalog.answerBasisLegend[level.answerBasis] ?? "",variation:level.variation,street:level.street)
    }
    mutating func amount(_ range: ClosedRange<Int> = 5...40) -> Double { Double(r.int(range)) }
    mutating func rate(_ range: ClosedRange<Int> = 1...19) -> Double { Double(r.int(range))/20 }
    mutating func cards(_ n: Int, excluding: [Int] = []) -> [Int] { r.sample(Cards.remaining(excluding),n) }
    mutating func pair(_ names: [String]) -> Combo { r.pick(names.flatMap { Cards.combos($0) }) }
    mutating func weightRange(_ n: Int, excluding: [Int]) -> [Combo] {
        let combos = r.sample(Cards.pairs(Cards.remaining(excluding)),n)
        return combos.map { Combo($0.a,$0.b,amount(1...4)) }
    }
    func change(_ x: Double, by delta: Double, limit: Double = 1) -> Double {
        v ? (x+delta > limit ? x-delta : x+delta) : x
    }
    func reach(_ p: Price) -> [String] {
        ["跟后底池 = \(fmt(p.pot)) + \(fmt(p.bet)) + \(fmt(p.cost)) = \(bb(p.final))。保本权益 \(pct(p.threshold))。",
         "跟注 EV = \(pct(p.equity,4)) × \(fmt(p.final)) − \(fmt(p.cost)) = \(signed(p.ev))。弃牌 EV 为 0。"]
    }
}

public enum Generator {
    public static func make(_ level: Level, catalog: Catalog, seed: UInt32, transfer: Bool = false, variant: Bool = false) throws -> Exercise {
        var question = try scene(level,catalog:catalog,seed:seed,transfer:transfer,variant:variant)
        if transfer {
            let changed = try scene(level,catalog:catalog,seed:seed,transfer:true,variant:!variant)
            try question.attachTransfer(changed)
        }
        return question
    }
    private static func scene(_ level: Level, catalog: Catalog, seed: UInt32, transfer: Bool, variant: Bool) throws -> Exercise {
        var w = Workshop(level,catalog:catalog,seed:seed,transfer:transfer,variant:variant)
        switch level.template {
        case "A103","A204","B104","C402","C408","D203","E303","F207": try w.firstBatch()
        case let code where code.hasPrefix("A1"): try w.handSkills()
        case let code where code.hasPrefix("A2"): try w.potMath()
        case let code where code.hasPrefix("A3"): try w.combinations()
        case let code where code.hasPrefix("B1"): try w.openSkills()
        case let code where code.hasPrefix("B2"): try w.defenseSkills()
        case let code where code.hasPrefix("B3"): try w.reraiseSkills()
        case let code where code.hasPrefix("C1"): try w.structure()
        case let code where code.hasPrefix("C2"): try w.flopActions()
        case let code where code.hasPrefix("C3"): try w.turnSkills()
        case let code where code.hasPrefix("C4"): try w.riverSkills()
        case let code where code.hasPrefix("D1"): try w.toyGame()
        case let code where code.hasPrefix("D2"): try w.polarSkills()
        case let code where code.hasPrefix("D3"): try w.reportSkills()
        case let code where code.hasPrefix("E1"): try w.evidence()
        case let code where code.hasPrefix("E2"): try w.exploitFlop()
        case let code where code.hasPrefix("E3"): try w.exploitRiver()
        case let code where code.hasPrefix("F1"): try w.specialPots()
        case let code where code.hasPrefix("F2"): try w.wholeHands()
        default: throw LabError("此题型尚未注册 \(level.template)")
        }
        try w.q.finish()
        return w.q
    }
}
