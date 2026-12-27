import Foundation

public struct Payout: Sendable {
    public let awards: [Int]
    public let winners: [[Int]]
    public let shares: [[Int]]
    public let returned: [Int]
    public init(invested: [Int],folded: Set<Int> = [],scores: [Int],first: Int = 0) throws {
        guard invested.count == scores.count, scores.indices.contains(first),
              invested.allSatisfy({ (0...10_000_000).contains($0) }) else { throw LabError("投入与摊牌记录不一致") }
        let ledger = try MathModel.sidePots(invested.map(Double.init),folded:folded)
        var distribution = ledger.refund.map(Int.init), winners = [[Int]](), shares = [[Int]]()
        let n = invested.count
        for pot in ledger.pots {
            let best = pot.eligible.map { scores[$0] }.max()!
            let recipients = pot.eligible.filter { scores[$0] == best }.sorted { ($0+n-first)%n < ($1+n-first)%n }
            let amount = Int(pot.amount)
            let portion = recipients.indices.map { amount/recipients.count + ($0 < amount%recipients.count ? 1 : 0) }
            for (i,s) in recipients.enumerated() { distribution[s] += portion[i] }
            winners.append(recipients); shares.append(portion)
        }
        guard distribution.reduce(0,+) == invested.reduce(0,+) else { throw LabError("底池分配不守恒") }
        awards = distribution; self.winners = winners; self.shares = shares; returned = ledger.refund.map(Int.init)
    }
}
public extension MathModel {
    static func rake(_ amount: Double,rate: Double,cap: Double,unit: Double = 0.01) -> Double {
        floor((min(amount*rate,cap)+1e-10)/unit)*unit
    }
    static func reopened(lastFull: Double, matchedAt: Double, current: Double, acted: Bool) -> Bool {
        !acted || current-matchedAt >= lastFull-1e-9
    }
}
