import Foundation

public enum Verdict: String, Codable, CaseIterable, Sendable {
    case call = "跟注", fold = "弃牌", equal = "两者等值", uncertain = "区间跨过保本线"
    public var headline: String {
        switch self {
        case .call: return "跟注的期望更高"
        case .fold: return "弃牌的期望更高"
        case .equal: return "跟注与弃牌等值"
        case .uncertain: return "模拟精度不足以判定"
        }
    }
}
public struct Price: Sendable {
    public let pot: Double, bet: Double, cost: Double, equity: Double, error: Double, exact: Bool
    public init(pot: Double, bet: Double, cost: Double? = nil, equity: Double, margin: Double = 0, exact: Bool = true) {
        self.pot = pot; self.bet = bet; self.cost = cost ?? bet; self.equity = equity
        self.error = margin * (pot+bet+(cost ?? bet)); self.exact = exact
    }
    public var final: Double { pot+bet+cost }
    public var threshold: Double { cost/final }
    public var ev: Double { equity*final-cost }
    public var breakBet: Double? { equity < 0.5 ? pot*equity/(1-2*equity) : nil }
    public var action: Verdict {
        if !exact && abs(ev) <= error { return .uncertain }
        return abs(ev) < 1e-9 ? .equal : ev > 0 ? .call : .fold
    }
    public func accepts(_ choice: Verdict) -> Bool? {
        if action == .uncertain { return nil }
        return action == choice || action == .equal
    }
}

public struct Polar: Codable, Sendable {
    public let pot: Double, bet: Double, value: Double, air: Double
    public var airRate: Double, foldRate: Double
    public init(pot: Double, bet: Double, value: Double, air: Double, airRate: Double = 0.5, foldRate: Double = 0.5) {
        self.pot = pot; self.bet = bet; self.value = value; self.air = air
        self.airRate = airRate; self.foldRate = foldRate
    }
    public static func random(seed: UInt32 = .random(in: .min ... .max)) -> Polar {
        var r = DealRandom(seed)
        let p = Double(r.int(5...45)*2)
        return Polar(pot:p,bet:p*r.pick([0.25,0.5,0.75,1,1.25,1.5]),value:Double(r.int(2...18)),
                     air:Double(r.int(1...16)),airRate:Double(r.int(0...100))/100,foldRate:Double(r.int(0...100))/100)
    }
    public var required: Double { value * bet/(pot+bet) }
    public var feasible: Bool { required <= air + 1e-10 }
    public var optimalRate: Double { min(1,required/air) }
    public var callRate: Double { feasible ? pot/(pot+bet) : 0 }
    public var share: Double { air*airRate/(value+air*airRate) }
    public var bluffEV: Double { MathModel.bluff(pot,bet,foldRate) }
    public var catchEV: Double { Price(pot: pot,bet: bet,equity: share).ev }
    public var attacker: Double { (value*(pot + (1-foldRate)*bet)+air*airRate*bluffEV)/(value+air) }
    public var defender: Double { pot-attacker }
    public var solution: Self {
        var s = self; s.airRate = optimalRate; s.foldRate = 1-callRate; return s
    }
}

public enum MathModel {
    public static func bluff(_ p: Double, _ b: Double, _ f: Double) -> Double { f*p-(1-f)*b }
    public static func bet(_ p: Double, _ b: Double, fold: Double, called: Double) -> Double {
        fold*p + (1-fold)*Price(pot:p,bet:b,equity:called).ev
    }
    public static func raise(_ pot: Double, _ lead: Double, _ to: Double) -> (cost: Double, final: Double, minTo: Double) {
        (to-lead, pot+2*to, to+(to-lead))
    }
    public static func plan(_ pot: Double, _ stack: Double, fraction: Double) -> (turn: Double, riverPot: Double, behind: Double) {
        let turn = (stack-fraction*pot)/(1+2*fraction)
        return (turn,pot+2*turn,stack-turn)
    }
    public static func geometric(_ pot: Double, _ stack: Double, streets: Int) -> (fraction: Double,bets:[Double],final:Double) {
        let f = (pow(1+2*stack/pot,1/Double(streets))-1)/2
        var p = pot, bets: [Double] = []
        for _ in 0..<streets { bets.append(f*p); p += 2*f*p }
        return (f,bets,p)
    }
    public static func wilson(_ successes: Int, _ count: Int) -> ClosedRange<Double>? {
        guard count > 0, (0...count).contains(successes) else { return nil }
        let n = Double(count), f = Double(successes)/n, z = 1.96, d = 1+z*z/n
        let m = (f+z*z/(2*n))/d, h = z*sqrt(f*(1-f)/n+z*z/(4*n*n))/d
        return max(0,m-h)...min(1,m+h)
    }
    public static func sidePots(_ paid: [Double], folded: Set<Int> = []) throws -> (pots:[Pot], refund:[Double]) {
        guard paid.count >= 2, paid.allSatisfy({ $0.isFinite && $0 >= 0 }), folded.allSatisfy(paid.indices.contains) else {
            throw LabError("各座位投入或弃牌位置不合法")
        }
        var previous = 0.0, pots = [Pot](), refund = [Double](repeating:0,count:paid.count)
        for high in Set(paid).sorted() where high > 0 {
            let seats = paid.indices.filter { paid[$0] >= high }
            let amount = (high-previous) * Double(seats.count)
            if seats.count == 1 { refund[seats[0]] = amount }
            else {
                let eligible = seats.filter { !folded.contains($0) }
                guard !eligible.isEmpty else { throw LabError("有一层底池没有可获胜玩家") }
                // A folded player's contribution adds dead money, not a
                // new side pot. Combine it before rounding any split.
                if let last = pots.last, last.eligible == eligible {
                    pots[pots.count-1] = Pot(amount:last.amount+amount,eligible:eligible)
                } else {
                    pots.append(Pot(amount:amount,eligible:eligible))
                }
            }
            previous = high
        }
        return (pots,refund)
    }
    public struct Pot: Equatable, Sendable { public let amount: Double, eligible: [Int] }
}

public enum Ranges {
    public static func update(_ range: [Combo], blocking: [Int], frequencies: [Double]) throws -> [Combo] {
        try Cards.validate(blocking); try Combo.validate(range)
        guard range.count == frequencies.count, frequencies.allSatisfy({ (0...1).contains($0) }) else {
            throw LabError("行动概率必须逐一对应且在 0 与 1 之间")
        }
        var result = zip(range, frequencies).compactMap { pair, rate -> Combo? in
            if pair.conflicts(blocking) || rate * pair.weight <= 0 { return nil }
            return Combo(pair.a,pair.b,pair.weight*rate)
        }
        let sum = result.reduce(0) { $0+$1.weight }
        guard sum > 0 else { throw LabError("历史到达概率为零，请检查范围与行动") }
        for i in result.indices { result[i].weight /= sum }
        return result
    }
    public static func joint(_ left: [Combo], _ right: [Combo], board: [Int]) throws -> Double {
        try Combo.validate(left); try Combo.validate(right); try Cards.validate(board)
        guard [3,4,5].contains(board.count) else { throw LabError("范围对照需要翻后公共牌") }
        var total = 0.0, value = 0.0
        for h in left where h.weight > 0 && !h.conflicts(board) {
            let others = right.filter { $0.weight > 0 && !$0.conflicts(h.cards + board) }
            guard !others.isEmpty else { continue }
            let w = h.weight * others.reduce(0) { $0+$1.weight }
            value += w * (try Odds.calculate(OddsInput(hero:h.cards,board:board,range:others))).equity
            total += w
        }
        guard total > 0 else { throw LabError("没有相容的双方组合对") }
        return value / total
    }
    public static func execute(_ frequencies: [Double], draw: Double) throws -> Int {
        guard (0..<1).contains(draw), frequencies.allSatisfy({ (0...1).contains($0) }), abs(frequencies.reduce(0,+)-1) < 1e-9 else {
            throw LabError("随机数需在 [0,1)，合法行动频率和须为 1")
        }
        // Interpret decimal chart boundaries as written. A tolerance here
        // would wrongly move the representable value just below 0.5.
        let locale = Locale(identifier:"en_US_POSIX")
        let point = Decimal(string:String(draw),locale:locale) ?? Decimal(draw)
        var sum = Decimal.zero
        for (i,f) in frequencies.enumerated() {
            sum += Decimal(string:String(f),locale:locale) ?? Decimal(f)
            if point < sum { return i }
        }
        return frequencies.lastIndex(where: { $0 > 0 })!
    }
}
