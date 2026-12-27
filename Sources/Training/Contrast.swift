import Foundation
import PokerCore
import Content

/// The second observation is a frozen description, never a new future board
/// pushed into the original solver. Only one additional check is graded.
public struct Contrast: Codable, Hashable, Sendable {
    public let condition: String
    public let hero: [Int], board: [Int], other: [Int], dead: [Int]
    public let lines: [String], columns: [String], rows: [[String]]
    public let originalIndex: Int?
    public let scenario: String

    init(_ source: Exercise, revised: Exercise, targetIndex: Int) {
        condition = revised.condition
        hero = revised.hero; other = revised.other; dead = revised.dead
        board = revised.frames.last?.board ?? revised.board
        columns = revised.columns; rows = revised.rows
        lines = revised.frames.map { $0.title+"　"+$0.text }+revised.lines
        scenario = revised.scenario
        let title = revised.fields[targetIndex].title
        originalIndex = source.fields.firstIndex { $0.title == title }
    }
}

extension Exercise {
    /// Use the changed quantity when possible, falling back to a fresh
    /// application of the main decision rule even where the decision holds.
    mutating func attachTransfer(_ other: Exercise) throws {
        guard transfer && other.levelID == levelID && seed == other.seed else { throw LabError("对照题和原始场景不匹配") }
        if levelID == "F203" {
            choose("若只更换未发河牌，哪一项可能改变？",["原跟注收益","原保本线","单次摊牌结果"],"单次摊牌结果")
            steps.append("未观察的河牌不属于当前决策输入。改变独立摊牌结果不能改写跟注收益。")
            return
        }
        let changes = other.fields.indices.filter { index in
            let f = other.fields[index]
            guard let old = fields.first(where:{ $0.title == f.title }) else { return true }
            if let a = f.value, let b = old.value { return abs(a-b) > max(f.tolerance,old.tolerance) }
            return !old.accepts(f.example) || !f.accepts(old.example)
        }
        let index = changes.first { other.fields[$0].kind == .single }
            ?? changes.first { other.fields[$0].value != nil }
            ?? changes.first ?? other.evIndex ?? other.fields.count-1
        contrast = Contrast(self,revised:other,targetIndex:index)
        var check = other.fields[index]
        check.title = "对照后 · "+check.title
        fields.append(check)
        steps += ["只改一个条件　"+variation+"。"]+other.steps
        if !other.actionEV.isEmpty {
            steps.append("对照后的净收益　"+other.actionEV.keys.sorted().map { $0+" "+signed(other.actionEV[$0]!) }.joined(separator:"，")+"。")
        }
        try validate()
    }
    public var exposure: Set<String> { [scenario,contrast?.scenario].compactMap { $0 }.reduce(into:Set<String>()) { $0.insert($1) } }
}
