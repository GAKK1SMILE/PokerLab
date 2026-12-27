import Foundation

public enum Opponent: String, Codable, CaseIterable, Sendable {
    case any = "随机两张", range = "随机范围", known = "明牌对手"
}

public enum Change {
    case hero, board, river, prices, stage(Int), opponent(Opponent), next(Int)
    case amounts(Double,Double), replace(Int,Int)
}

public struct Deal: Codable, Hashable, Sendable {
    public let version: Int
    public let seed: UInt32
    public private(set) var source: UInt32
    public private(set) var simulation: UInt32
    public private(set) var mode: Opponent
    public private(set) var hero: [Int]
    public private(set) var board: [Int]
    public private(set) var base: [Combo]?
    public private(set) var pot: Double
    public private(set) var bet: Double
    public private(set) var samples: Int
    public var street: String { Cards.street(board.count) }
    public var legal: [Combo] {
        let blocked = hero+board
        return (base ?? Cards.allPairs).filter { $0.weight > 0 && !$0.conflicts(blocked) }
    }
    public var legalCount: Int {
        base == nil ? Cards.choose(52-hero.count-board.count,2) : legal.count
    }
    public var known: [Int] { mode == .known ? base?.first?.cards ?? [] : [] }
    public var visible: [Int] { hero + board + known }
    public var signature: OddsInput { OddsInput(hero: hero, board: board, range: base, seed: simulation, samples: samples) }

    public init(seed: UInt32 = .random(in: .min ... .max), mode: Opponent = .any, stage: Int? = nil) {
        var r = DealRandom(seed)
        self.version = 2; self.seed = seed; source = seed; simulation = 0
        self.mode = mode; hero = r.sample(Cards.deck,2); board = []; base = nil
        pot = 0; bet = 0; samples = OddsInput.defaultSamples
        choose(&r)
        let n = stage.flatMap { Cards.stages.contains($0) ? $0 : nil } ?? r.pick(Cards.stages)
        complete(to: n, using: &r)
        amounts(&r)
        simulation = r.next(); source = r.state
    }
    public func validate() throws {
        guard version == 1 || version == 2 else { throw LabError("不支持此牌局版本") }
        guard (mode == .any && base == nil) || (mode == .range && base != nil) || (mode == .known && base?.count == 1) else {
            throw LabError("对手模型和候选范围不匹配")
        }
        try signature.validate()
        guard pot.isFinite, bet.isFinite, (0.01...100000).contains(pot), (0.01...100000).contains(bet) else {
            throw LabError("底池和跟注额需在 0.01 至 100,000 BB 之间")
        }
    }
    private mutating func choose(_ r: inout DealRandom) {
        base = mode == .any ? nil : r.sample(Cards.pairs(Cards.remaining(hero+board)),mode == .known ? 1 : 8+r.index(25))
    }
    private mutating func amounts(_ r: inout DealRandom) {
        pot = Double(2 * (2 + r.index(39)))
        let cap = Int(min(100-pot/2,(pot*2.25).rounded())), low = max(1,Int(pot*0.2))
        bet = Double(r.int(low...cap))
    }
    private mutating func complete(to target: Int, using r: inout DealRandom) {
        if target <= board.count { board = Array(board.prefix(target)); return }
        var blocked = hero + board
        if base != nil {
            let range = legal
            blocked += range[r.weighted(range.map(\.weight))].cards
        }
        board += r.sample(Cards.remaining(blocked), target-board.count)
    }
    public func changing(_ change: Change) throws -> Deal {
        try validate()
        var s = self, r = DealRandom(source)
        let n = board.count
        var keepSample = false
        switch change {
        case .stage(let target):
            guard Cards.stages.contains(target) else { throw LabError("街道不合法") }
            s.complete(to:target,using:&r)
        case .opponent(let m): s.mode = m; s.choose(&r)
        case .prices: s.amounts(&r); keepSample = true
        case .amounts(let p,let b): s.pot = p; s.bet = b; keepSample = true
        case .hero:
            let old = Combo(hero[0],hero[1])
            let available = Cards.pairs(Cards.remaining(board)).filter { h in
                h.key != old.key && (base?.contains { $0.weight > 0 && !$0.conflicts(h.cards) } ?? true)
            }
            guard !available.isEmpty else { throw LabError("没有其他相容手牌") }
            s.hero = r.pick(available).cards
        case .board:
            s.board = []
            s.complete(to: n == 0 ? 3 : n, using: &r)
        case .river:
            if n == 5 {
                let old = s.board.removeLast()
                // Restore all combos blocked by the old river before conditioning on a replacement.
                let range = s.legal, options = Cards.remaining(hero+s.board+[old])
                let weights = options.map { card in range.reduce(0.0) { $0 + ($1.a == card || $1.b == card ? 0 : $1.weight) } }
                guard weights.contains(where: { $0 > 0 }) else { throw LabError("没有其他可用河牌") }
                s.board.append(options[r.weighted(weights)])
            } else { s.complete(to: 5,using: &r) }
        case .next(let c):
            guard n == 3 || n == 4 else { throw LabError("仅在翻牌或转牌可逐张发牌") }
            s.board.append(c)
        case .replace(let old,let new):
            guard visible.contains(old) else { throw LabError("只能修改可见牌") }
            if let i = hero.firstIndex(of:old) { s.hero[i] = new }
            else if let i = board.firstIndex(of:old) { s.board[i] = new }
            else if let pair = base?.first { s.base = [Combo(pair.a == old ? new : pair.a,pair.b == old ? new : pair.b)] }
        }
        if !keepSample { s.simulation = r.next() }
        s.source = r.state
        try s.validate()
        return s
    }
    public func showdown(seed: UInt32 = .random(in: .min ... .max)) throws -> Showdown {
        try validate()
        var r = DealRandom(seed)
        let range = legal, other = range[r.weighted(range.map(\.weight))].cards
        let end = board + r.sample(Cards.remaining(hero+board+other),5-board.count)
        return try Showdown(board:end, opponent:other, mine:Rank.evaluate(hero+end), theirs:Rank.evaluate(other+end))
    }
    public func copyCode() throws -> String {
        "PL1." + (try JSONEncoder().encode(self)).base64EncodedString()
    }
    public static func restore(_ code: String) throws -> Deal {
        let s = code.trimmingCharacters(in:.whitespacesAndNewlines)
        guard s.count < 1_000_000, s.hasPrefix("PL1."), let data = Data(base64Encoded:String(s.dropFirst(4))) else {
            throw LabError("请粘贴由 PokerLab 复制的完整 PL1 牌局码")
        }
        let deal = try JSONDecoder().decode(Deal.self, from:data)
        try deal.validate()
        return deal
    }
}
public struct Showdown: Codable, Hashable, Sendable {
    public let board: [Int], opponent: [Int], mine: Int, theirs: Int
    public var result: String { mine > theirs ? "你胜出" : mine == theirs ? "平分底池" : "对手胜出" }
}
