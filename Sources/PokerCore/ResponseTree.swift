import Foundation

/// Terminal branches are measured relative to the current decision.
public struct ResponseTree: Sendable {
    public let check: Double, bet: Double, foldRate: Double, calledEquity: Double?
    public let foldContribution: Double, callContribution: Double, raiseContribution: Double
    public init(pot: Double, size: Double, equity: [Double], weights: [Double], calls: [Double], raises: [Double]? = nil) throws {
        let raise = raises ?? weights.map { _ in 0.0 }
        let n = weights.count, total = weights.reduce(0,+)
        guard pot > 0, size > 0, total > 0, calls.count == n, raise.count == n, equity.count == n,
              equity.allSatisfy({ (0...1).contains($0) }),weights.allSatisfy({ $0 >= 0 && $0.isFinite }) else { throw LabError("响应树缺少合法权重、权益或筹码") }
        var checked = 0.0, fold = 0.0, called = 0.0, raised = 0.0, weightedWin = 0.0
        for i in weights.indices {
            let c = calls[i], r = raise[i], f = 1-c-r, w = weights[i]/total
            guard c >= 0, r >= 0, f >= -1e-9 else { throw LabError("对手的跟弃加概率不合法") }
            checked += w*equity[i]*pot
            fold += w*f; called += w*c; raised += w*r; weightedWin += w*c*equity[i]
        }
        check = checked
        foldRate = fold
        calledEquity = called > 0 ? weightedWin/called : nil
        foldContribution = fold*pot
        callContribution = weightedWin*(pot+2*size)-called*size
        raiseContribution = -raised*size
        bet = foldContribution+callContribution+raiseContribution
    }
}
public extension Rank {
    static func nuts(board: [Int]) throws -> (score: Int, hands: [Combo]) {
        guard (3...5).contains(board.count) else { throw LabError("请给出翻后牌面") }
        try Cards.validate(board)
        var highest = -1, hands = [Combo]()
        let publicMask = mask(board)
        for pair in Cards.pairs(Cards.remaining(board)) {
            let value = score(publicMask | (1 << pair.a) | (1 << pair.b))
            if value > highest { highest = value; hands = [] }
            if value == highest { hands.append(pair) }
        }
        return (highest,hands)
    }
    static func topPairLabel(_ combo: Combo, board: [Int]) throws -> String {
        let high = board.map { $0%13 }.max() ?? 0
        let one = try evaluate(combo.cards+board)/1_000_000 == 1
        if one && combo.a%13 == combo.b%13 && combo.a%13 > high { return "超对" }
        if one && (combo.a%13 == high || combo.b%13 == high) { return "顶对" }
        return "其余"
    }
}
