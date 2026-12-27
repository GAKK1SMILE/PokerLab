import Foundation

/// Identifies a real input, never an expected answer. A weight row may
/// be several screens below the start of its parent field.
public enum AnswerTarget: Hashable, Sendable {
    case replay
    case field(Int)
    case weight(Int,Int)
    case reason
    public var fieldIndex:Int? {
        switch self {
        case .field(let i), .weight(let i,_): return i
        default: return nil
        }
    }
}

public struct AnswerIssue: Equatable, Sendable {
    public let target: AnswerTarget
    public let title: String
    public let instruction: String
    public var message: String { title+" · "+instruction }
}

public struct AnswerReadiness: Sendable {
    public let pending: [AnswerIssue]
    public let unselectedSets: Int
    public var canSubmit: Bool { pending.isEmpty }
    public var first: AnswerIssue? { pending.first }
}

public enum AnswerNumber {
    /// All objects use the units printed alongside the input. Accept a
    /// matching pasted suffix, full-width digits, and typographic minus.
    public static func text(_ raw:String,unit:String) -> String {
        if Double(raw) != nil { return raw }
        var s = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            .folding(options:.widthInsensitive,locale:Locale(identifier:"en_US_POSIX"))
            .replacingOccurrences(of:"−",with:"-")
        if !unit.isEmpty && s.lowercased().hasSuffix(unit.lowercased()) {
            s.removeLast(unit.count)
            s = s.trimmingCharacters(in:.whitespacesAndNewlines)
        }
        return s
    }
    public static func value(_ raw:String,unit:String) -> Double? {
        let value = Double(raw) ?? Double(text(raw,unit:unit))
        guard let value, value.isFinite else { return nil }
        return value
    }
}

/// Form validation is independent of grading. In particular, the number
/// of outs, matching hands or admissible choices cannot be inferred from
/// the grading key to decide whether to enable a submission.
public extension Field {
    func numericText(_ raw:String) -> String { AnswerNumber.text(raw,unit:unit) }
    func number(from raw:String) -> Double? { AnswerNumber.value(raw,unit:unit) }
    func formattedInput(_ input:[String]) -> String {
        guard !input.isEmpty else { return "空集" }
        if kind == .number || kind == .slider { return numericText(input[0])+unit }
        return input.joined(separator:kind == .ordered ? " → " : "、")+unit
    }
    func issue(_ input:[String],at index:Int) -> AnswerIssue? {
        func problem(_ instruction:String) -> AnswerIssue {
            AnswerIssue(target:.field(index),title:title,instruction:instruction)
        }
        switch kind {
        case .number,.slider:
            guard input.count == 1, !input[0].trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
                return problem(kind == .slider ? "请拖动滑块或输入数值":"请填写数值")
            }
            guard let n = number(from:input[0]) else { return problem("请输入有效数字") }
            if kind == .slider {
                let limit = upper ?? 100
                if !(0...limit).contains(n) { return problem("请填 0 至 "+fmt(limit,5)+unit) }
            }
        case .allocation:
            for i in options.indices {
                let entry = input.indices.contains(i) ? input[i]:""
                guard let n = number(from:entry), (0...1).contains(n) else {
                    let empty = entry.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
                    return AnswerIssue(target:.weight(index,i),title:title+" · "+options[i],
                                       instruction:empty ? "请填写权重或设为 0":"请输入 0 至 1 的数值")
                }
            }
            if input.count != options.count { return problem("请重新分配各项权重") }
        case .single:
            guard input.count == 1, options.contains(input[0]) else { return problem("请选择一项") }
        case .cards,.multiple,.matrix,.ordered:
            if !input.isEmpty {
                let chosen = Set(input)
                if chosen.count != input.count || !chosen.isSubset(of:options) {
                    return problem("选择有重复或失效，请清空重选")
                }
            }
            if kind == .ordered {
                if input.count != options.count { return problem("还需依次选择 \(options.count-input.count) 项") }
            } else if let count = requiredCount {
                let diff = count-input.count
                let measure = kind == .cards ? "张":kind == .matrix ? "格":"项"
                if diff > 0 { return problem("还需选 \(diff) "+measure) }
                if diff < 0 { return problem("请取消 \(-diff) "+measure) }
            } else if input.isEmpty && !allowsEmpty {
                return problem(kind == .matrix ? "请至少选一格":kind == .cards ? "请至少选一张":"请至少选一项")
            }
        }
        return nil
    }

    /// Mouse, card faces and keyboard shortcuts follow the same toggle rule.
    func toggling(_ option:String,in input:[String]) -> [String] {
        guard options.contains(option) else { return input }
        if kind == .single { return [option] }
        if input.contains(option) { return input.filter { $0 != option } }
        if let maximum = requiredCount, input.count >= maximum { return input }
        return input + [option]
    }
}

public extension Exercise {
    /// In-flight A101 drafts from the original build lack a count on the
    /// snapshot. Apply the public five-card rule while editing these drafts.
    /// Historical attempts retain the exact original submission rules.
    func entryField(_ index:Int) -> Field {
        var field = fields[index]
        if field.requiredCount == nil && levelID == "A101" && field.kind == .cards {
            field.requiredCount = 5
        }
        return field
    }
    func requiresReason(in mode:Mode) -> Bool { mode == .challenge || routeID != nil }
}

public extension Draft {
    func readiness(for q:Exercise,requireReason:Bool) -> AnswerReadiness {
        if frame < q.maximumFrame {
            return AnswerReadiness(pending:[AnswerIssue(target:.replay,title:"行动回放",instruction:"请先看到决策点")],unselectedSets:0)
        }
        var pending = [AnswerIssue](), emptySets = 0
        for i in q.fields.indices {
            let field = q.entryField(i), answer = input(i)
            if let issue = field.issue(answer,at:i) { pending.append(issue) }
            else if field.allowsEmpty && answer.isEmpty { emptySets += 1 }
        }
        if requireReason && !q.reasonOptions.contains(reason) {
            pending.append(AnswerIssue(target:.reason,title:"判断依据",instruction:"请选择一项"))
        }
        return AnswerReadiness(pending:pending,unselectedSets:emptySets)
    }

    /// A previous release accepted partial A101 hands as incorrect. They
    /// remain readable in history without weakening new submission checks.
    internal func validRecordedInput(for q:Exercise,mode:Mode) -> Bool {
        frame >= q.maximumFrame && (!q.requiresReason(in:mode) || q.reasonOptions.contains(reason)) &&
            q.fields.indices.allSatisfy { q.fields[$0].isComplete(input($0)) }
    }
}

public extension Session {
    var requiresReason:Bool { current.requiresReason(in:mode) }
    var readiness:AnswerReadiness { draft.readiness(for:current,requireReason:requiresReason) }
}
