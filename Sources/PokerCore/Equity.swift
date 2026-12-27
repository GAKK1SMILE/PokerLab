import Foundation

public struct OddsInput: Codable, Hashable, Sendable {
    /// Fixed for new decisions. Individual archived inputs keep the original sample count.
    public static let defaultSamples = 1_280_000
    public var hero: [Int], board: [Int], range: [Combo]?, seed: UInt32, samples: Int
    public init(hero: [Int], board: [Int], range: [Combo]? = nil, seed: UInt32 = 1, samples: Int = OddsInput.defaultSamples) {
        self.hero = hero; self.board = board; self.range = range; self.seed = seed; self.samples = samples
    }
    public func validate() throws {
        try Cards.validate(hero+board)
        guard hero.count == 2, Cards.stages.contains(board.count), (2...5_000_000).contains(samples) else {
            throw LabError("请检查底牌数量、街道或抽样次数")
        }
        if let range {
            try Combo.validate(range)
            let blocked = hero+board
            guard range.contains(where: { $0.weight > 0 && !$0.conflicts(blocked) }) else {
                throw LabError("移除冲突牌后没有正权重的对手组合")
            }
        }
    }
}

public struct Counts: Codable, Hashable, Sendable {
    public private(set) var win: Double = 0, tie: Double = 0, loss: Double = 0
    public var total: Double { win + tie + loss }
    public var equity: Double { total == 0 ? 0 : (win + tie/2)/total }
    public var values: [Double] { [win,tie,loss] }
    @inline(__always) mutating func add(_ result: Int, _ weight: Double) {
        if result > 0 { win += weight } else if result == 0 { tie += weight } else { loss += weight }
    }
}

public struct Odds: Codable, Hashable, Sendable {
    public let counts: Counts
    public let categories: [Double]
    public let next: [Counts]
    public let opponents: Int
    public let trials: Int
    public let exact: Bool
    public var equity: Double { counts.equity }
    public var margin: Double {
        if exact { return 0 }
        let n = Double(trials)
        return 1.96 * sqrt(max(0, (counts.win + 0.25*counts.tie - n*equity*equity)/(n-1))/n)
    }
    public var nextTotal: Double { next.reduce(0) { $0 + $1.total } }
    public func price(pot: Double, bet: Double) -> Price {
        Price(pot:pot, bet:bet, equity:equity, margin:margin, exact:exact)
    }

    public static func calculate(_ input: OddsInput, cancelled: () -> Bool = { Task.isCancelled }) throws -> Odds {
        try input.validate()
        if cancelled() { throw CancellationError() }
        let h = input.hero, b = input.board, known = h+b
        let unseen = Cards.remaining(known)
        let hm = Rank.mask(h), bm = Rank.mask(b)
        if !b.isEmpty && input.range == nil {
            return try publicBoard(hero:hm,board:bm,unseen:unseen,street:b.count,cancelled:cancelled)
        }
        let opts = input.range?.filter { $0.weight > 0 && !$0.conflicts(known) } ?? Cards.pairs(unseen)
        let exact = !b.isEmpty || opts.count == 1
        var counts = Counts(), cats = [Double](repeating:0,count:9), next = [Counts](repeating:Counts(),count:52)
        var trials = 0
        @inline(__always) func visit(_ mine: Int, _ opponent: Int, _ weight: Double, _ turn: Int = -1, _ river: Int = -1) {
            let result = mine - opponent
            counts.add(result,weight); trials += 1
            cats[mine/1_000_000] += weight
            if turn >= 0 { next[turn].add(result,weight) }
            if river >= 0 { next[river].add(result,weight) }
        }
        if !exact {
            var r = DealRandom(input.seed), cumulative = [Double](), sum = 0.0
            let uniform = opts.allSatisfy { $0.weight == opts[0].weight }
            let masks = opts.map { (1 << $0.a) | (1 << $0.b) }
            if !uniform {
                cumulative.reserveCapacity(opts.count)
                for p in opts { sum += p.weight; cumulative.append(sum) }
            }
            for j in 0..<input.samples {
                if j & 1023 == 0 && cancelled() { throw CancellationError() }
                let vm: Int
                if uniform { vm = masks[r.cardIndex(masks.count)] }
                else {
                    let value = r.unit()*sum
                    var lo = 0, hi = opts.count-1
                    while lo < hi {
                        let m = (lo+hi)/2
                        if cumulative[m] > value { hi = m } else { lo = m+1 }
                    }
                    vm = masks[lo]
                }
                // Five draws are always required. Combine them first,
                // then consume exactly the same rejection stream as before.
                let available = ~(hm | vm)
                var run = (r.bit() | r.bit() | r.bit() | r.bit() | r.bit()) & available
                while run.nonzeroBitCount < 5 { run |= r.bit() & available }
                visit(Rank.score(hm | run),Rank.score(vm | run),1)
            }
        } else {
            // Each possible runout has one hero score, independent of
            // range weights. Keep the original opponent-major sum order.
            let ranks: [Int]
            if b.count == 3 && opts.count > 1 {
                var table = [Int](repeating:0,count:52*52)
                for i in 0..<(unseen.count-1) {
                    let t = unseen[i], first = hm | bm | (1 << t)
                    for r in unseen[(i+1)...] { table[t*52+r] = Rank.score(first | (1 << r)) }
                }
                ranks = table
            } else if b.count == 4 {
                var table = [Int](repeating:0,count:52)
                for r in unseen { table[r] = Rank.score(hm | bm | (1 << r)) }
                ranks = table
            } else { ranks = [] }
            let made = b.count == 5 ? Rank.score(hm | bm) : 0
            for p in opts {
                if cancelled() { throw CancellationError() }
                let vm = (1 << p.a) | (1 << p.b), w = p.weight
                if b.count == 5 { visit(made,Rank.score(vm | bm),w); continue }
                let d = unseen.filter { $0 != p.a && $0 != p.b }
                switch b.count {
                case 4:
                    for c in d { visit(ranks[c],Rank.score(vm | bm | (1 << c)),w,c) }
                case 3:
                    for i in 0..<(d.count-1) {
                        let first = bm | (1 << d[i])
                        for j in (i+1)..<d.count {
                            let board = first | (1 << d[j])
                            let mine = ranks.isEmpty ? Rank.score(hm | board) : ranks[d[i]*52+d[j]]
                            visit(mine,Rank.score(vm | board),w,d[i],d[j])
                        }
                    }
                default:
                    let bits = d.map { 1 << $0 }
                    for i in 0..<44 {
                        for j in (i+1)..<45 {
                            if cancelled() { throw CancellationError() }
                            let ij = bits[i] | bits[j]
                            for k in (j+1)..<46 {
                                let ijk = ij | bits[k]
                                for l in (k+1)..<47 {
                                    let ijkl = ijk | bits[l]
                                    let mine = hm | ijkl, rival = vm | ijkl
                                    for m in (l+1)..<48 { visit(Rank.score(mine | bits[m]),Rank.score(rival | bits[m]),w) }
                                }
                            }
                        }
                    }
                }
            }
        }
        return Odds(counts:counts,categories:cats,next:next,opponents:opts.count,trials:trials,exact:exact)
    }
}

private extension DealRandom {
    // For 1...1326 candidates the full product fits exactly in the
    // 53-bit significand of the original unit() * n expression.
    @inline(__always) mutating func cardIndex(_ n:Int) -> Int {
        Int((UInt64(next()) * UInt64(n)) >> 32)
    }
    @inline(__always) mutating func bit() -> Int { 1 << cardIndex(52) }
}
