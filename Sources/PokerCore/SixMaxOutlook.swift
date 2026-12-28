import Foundation

/// All deltas are BB relative to the stack just before the decision.
/// The paired error measures simulation noise, not strategy uncertainty.
public struct SixMaxAlternative: Sendable, Equatable {
    public let move: SixMaxMove
    public let value: Double
    public let difference: Double
    public let margin: Double
    public let foldThrough: Double?
    public let freeOnly: Bool
}

public struct SixMaxOutlook: Sendable, Equatable {
    public let alternatives: [SixMaxAlternative]
    public let samples: Int
    public let closingEquity: Double?
    public let exactClosingEquity: Bool
    public let liveResponses: Bool
    /// Equal-pot showdown share against the current estimated hands if
    /// everyone stayed in. Only compare with a price when the call closes.
    public let showdownShare: Double
}

/// Scoped to one practice hand. A previously observed action has the same
/// likelihood at every later decision. Keys end at that action's public prefix.
public final class SixMaxRangeCache: @unchecked Sendable {
    fileprivate struct Key: Hashable {
        let hero: Int
        let known: [Int]
        let stacks: [Double]
        let actions: [HandAction]
        let profile: SixMaxProfile
    }
    private let lock = NSLock()
    private var entries = [Key:[Double]]()
    public init() {}
    fileprivate func read(_ key:Key) -> [Double]? { lock.withLock { entries[key] } }
    fileprivate func store(_ values:[Double],for key:Key) { lock.withLock { entries[key] = values } }
}

/// The inferred weight of a holding is the product of how often the seat's
/// policy takes each observed action with that holding. Restrict only to
/// cards visible at this decision, never the eventual showdown.
private struct SeatRange {
    let seat: Int
    var pairs = [Combo]()
    var cdf = [Double]()

    init(spot:SixMaxSpot, seat:Int, cache:SixMaxRangeCache?) throws {
        self.seat = seat
        let profile = spot.profile(at:seat)
        let known = spot.turn.hole + spot.turn.board
        let observations = spot.prior.indices.filter { spot.prior[$0].queue.first == seat }
        var weights = Cards.pairs(Cards.remaining(known))
        for i in observations {
            let before = spot.prior[i]
            let action = spot.turn.actions[i]
            let board = Array(spot.turn.board.prefix(before.street))
            let history = Array(spot.turn.actions.prefix(i))
            let key = SixMaxRangeCache.Key(hero:spot.hero,known:spot.turn.hole + board,
                                           stacks:before.stacks,actions:history+[action],profile:profile)
            if let factors = cache?.read(key) {
                for j in weights.indices { weights[j].weight *= factors[weights[j].key] }
                continue
            }
            let all = Cards.pairs(Cards.remaining(key.known))
            var factors = [Double](repeating:0,count:52*52)
            let pre = board.isEmpty
            let repeats = pre ? 24 : 4
            var byClass = [String:Double]()
            for (j,pair) in all.enumerated() {
                if j.isMultiple(of:64) { try Task.checkCancellation() }
                if pre, let w = byClass[pair.name] {
                    factors[pair.key] = w
                    continue
                }
                let view = before.tableTurn(seat,hole:pair.cards,board:board,history:history)
                var matches = 0
                // In preflop play the policy is suit invariant within a class.
                // Postflop, use independent draws for different suit blockers.
                var rng = DealRandom(UInt32((i+1)*7919 + (pre ? 0 : pair.key)*397 + seat))
                for _ in 0..<repeats {
                    let proposal = SixMaxBot.response(view,profile:profile,seed:rng.next(),trials:48)
                    if Self.group(proposal.kind,view) == Self.group(action.kind,view) { matches += 1 }
                }
                // Smooth very rare and manually edited lines instead of ever
                // reading a real downcard to resolve an unlikely observation.
                let smooth = pre ? 0.002 : 0.065
                let weight = (Double(matches)+smooth)/(Double(repeats)+2*smooth)
                if pre { byClass[pair.name] = weight }
                factors[pair.key] = weight
            }
            cache?.store(factors,for:key)
            for j in weights.indices { weights[j].weight *= factors[weights[j].key] }
        }
        var total = 0.0
        for pair in weights {
            total += pair.weight
            cdf.append(total)
        }
        pairs = weights
    }

    private static func group(_ kind:HandAction.Kind, _ turn:SixMaxTurn) -> HandAction.Kind {
        if kind == .allIn { return turn.maxRaiseTo > turn.high ? .raise : .call }
        return kind == .bet ? .raise : kind
    }

    func draw(_ random:inout DealRandom) -> Combo {
        let value = random.unit() * cdf[cdf.count-1]
        var lo = 0, hi = cdf.count-1
        while lo < hi {
            let mid = (lo+hi)/2
            if cdf[mid] > value { hi = mid } else { lo = mid+1 }
        }
        return pairs[lo]
    }
}

/// Paired counterfactuals. Every candidate starts with the same sampled
/// opponents, runout and independent response stream, and runs to settlement.
extension SixMaxSpot {
    public var analysisSamples: Int { street == 0 ? 2048 : 1024 }

    public func estimate(samples:Int = 768) throws -> SixMaxOutlook {
        try prepare(samples:samples).outlook(for:move)
    }

    /// Warm common size branches before the click. A custom size can reuse
    /// the same deals and already simulated alternatives, without resampling.
    public func prepare(samples:Int,cache:SixMaxRangeCache? = nil,warmPresets:Bool = false) throws -> Forecast {
        guard (2...10_000).contains(samples) else { throw LabError("请检查比较次数") }
        try Task.checkCancellation()
        var options = candidates
        if warmPresets, let kind = turn.available.first(where:\.usesAmount) {
            let pool = turn.pot+turn.cost
            let preset = street == 0 && turn.high == 100 ? 300 : turn.high + Int((Double(pool)*0.5).rounded())
            let option = SixMaxMove(kind,to:preset)
            if preset >= turn.minRaiseTo && preset < effective && !options.contains(option) { options.append(option) }
        }
        let ranges = try rivals.map { try SeatRange(spot:self,seat:$0,cache:cache) }
        var exact = false
        var equity:Double?, callValue:Double?, callError = 0.0
        if closingCall, ranges.count == 1, let range = ranges.first {
            let input = OddsInput(hero:turn.hole,board:turn.board,range:range.pairs,seed:seed)
            let odds = try Odds.calculate(input)
            let pool = Double(eligibleAfterCall)/100
            exact = odds.exact
            equity = odds.equity
            callValue = odds.equity * pool - ledger.cost
            callError = odds.margin * pool
        }
        let live = options.contains { aggressive($0) } || !closingCall || ranges.count > 1
        let runs = live ? samples : 1
        var rng = DealRandom(seed)
        var deals = [Scenario]()
        deals.reserveCapacity(runs)
        var showdown = 0.0
        for n in 0..<runs {
            if n.isMultiple(of:32) { try Task.checkCancellation() }
            let deal = try scenario(ranges,random:&rng)
            deals.append(deal)
            if equity == nil, let best = deal.ranks.max(), deal.ranks[hero] == best {
                showdown += 1/Double(deal.ranks.filter { $0 == best }.count)
            }
        }
        let series = try options.map { try evaluate($0,deals:deals,callValue:callValue) }
        return Forecast(spot:self,options:options,series:series,deals:deals,exact:exact,equity:equity,
                        callError:callError,share:equity ?? showdown/Double(runs),live:live)
    }

    private func evaluate(_ option:SixMaxMove,deals:[Scenario],callValue:Double?) throws -> Samples {
        var series = Samples(count:deals.count)
        var line = HandAction("",.check)
        line.id = ""
        for (n,deal) in deals.enumerated() {
            if n.isMultiple(of:8) { try Task.checkCancellation() }
            if option.kind == .fold { series.add(0,0); continue }
            if option.kind == .call, let callValue { series.add(callValue,callValue); continue }
            let normal = try playOut(option,deal:deal,action:&line,freeOnly:false)
            // Choose between two complete policies after averaging all deals.
            // Never choose the better result on each individual deal.
            let safe = normal.reinvested ? try playOut(option,deal:deal,action:&line,freeOnly:true).value : normal.value
            series.add(normal.value,safe)
            if normal.wonDirectly { series.folds += 1 }
        }
        return series
    }

    public struct Forecast: Sendable {
        fileprivate let spot: SixMaxSpot
        fileprivate let options: [SixMaxMove]
        fileprivate let series: [Samples]
        fileprivate let deals: [Scenario]
        fileprivate let exact: Bool
        fileprivate let equity: Double?
        fileprivate let callError: Double
        fileprivate let share: Double
        fileprivate let live: Bool

        public func outlook(for action:SixMaxMove) throws -> SixMaxOutlook {
            try Task.checkCancellation()
            let observed = try spot.choosing(action)
            let choices = observed.candidates
            let rows = try choices.map { move -> Samples in
                if let i = options.firstIndex(of:move) { return series[i] }
                return try spot.evaluate(move,deals:deals,callValue:nil)
            }
            guard let anchor = choices.firstIndex(of:observed.move) else { throw LabError("请核对实战动作") }
            let count = Double(deals.count)
            let played = rows[anchor].returns
            let alternatives: [SixMaxAlternative] = choices.indices.map { i in
                let values = rows[i].returns
                let diff = (rows[i].total-rows[anchor].total)/count
                var residual = 0.0
                for n in values.indices {
                    let d = values[n]-played[n]-diff
                    residual += d*d
                }
                let error = 1.96 * sqrt(residual/(count*max(1,count-1)))
                let extra = i != anchor && (choices[i].kind == .call || observed.move.kind == .call) ? callError : 0
                let direct = observed.aggressive(choices[i]) ? Double(rows[i].folds)/count : nil
                return SixMaxAlternative(move:choices[i],value:rows[i].total/count,difference:diff,margin:error+extra,
                                         foldThrough:direct,freeOnly:rows[i].freeOnly)
            }
            return SixMaxOutlook(alternatives:alternatives,samples:live ? deals.count : 0,
                                closingEquity:equity,exactClosingEquity:exact,liveResponses:live,
                                showdownShare:share)
        }
    }

    fileprivate struct Samples: Sendable {
        var normal = [Double](), safe = [Double]()
        var normalSum = 0.0, safeSum = 0.0, folds = 0
        init(count:Int) { normal.reserveCapacity(count); safe.reserveCapacity(count) }
        mutating func add(_ value:Double,_ limited:Double) {
            normal.append(value); normalSum += value
            safe.append(limited); safeSum += limited
        }
        var freeOnly: Bool { safeSum > normalSum + 1e-8 }
        var total: Double { freeOnly ? safeSum : normalSum }
        var returns: [Double] { freeOnly ? safe : normal }
    }

    // Seeds depend on this public prefix only. An alternative river, another
    // hero action, a new UUID or a different winner cannot change the draw.
    private var seed: UInt32 {
        var s = UInt32(hero + 9173)
        for c in turn.hole.sorted() + turn.board + [index,turn.pot] {
            s = s &* 1664525 &+ UInt32(truncatingIfNeeded:c) &+ 1013904223
        }
        return s
    }

    fileprivate struct Scenario: Sendable {
        let hole: [[Int]]
        let board: [Int]
        let ranks: [Int]
        let seed: UInt32
    }

    private func scenario(_ ranges:[SeatRange],random:inout DealRandom) throws -> Scenario {
        let blocked = Rank.mask(turn.hole+turn.board)
        var used = blocked
        var hands = [[Int]](repeating:[],count:6)
        hands[hero] = turn.hole
        // Reject the *whole* tuple on a collision. Resampling just the last
        // seat would give earlier seats undue weight in multiway pots.
        var tries = 0
        deal: while true {
            tries += 1
            if tries.isMultiple(of:128) { try Task.checkCancellation() }
            guard tries <= 4096 else { throw LabError("剩余组合太少，无法稳定比较这一步") }
            used = blocked
            for range in ranges {
                let pair = range.draw(&random)
                let mask = (1 << pair.a) | (1 << pair.b)
                if used & mask != 0 { continue deal }
                used |= mask
                hands[range.seat] = pair.cards
            }
            break
        }
        var board = turn.board
        while board.count < 5 {
            let card = random.index(52), bit = 1 << card
            if used & bit == 0 { used |= bit; board.append(card) }
        }
        let mask = Rank.mask(board)
        let scores = hands.map { $0.isEmpty ? 0 : Rank.score(mask | Rank.mask($0)) }
        return Scenario(hole:hands,board:board,ranks:scores,seed:random.next())
    }

    private func playOut(_ proposed: SixMaxMove, deal:Scenario, action:inout HandAction, freeOnly:Bool)
        throws -> (value:Double,reinvested:Bool,wonDirectly:Bool) {
        var reinvested = false, direct = aggressive(proposed)
        var state = ledger
        var actions = turn.actions
        var next = proposed
        var counts = [UInt32](repeating:0,count:6)
        while let seat = state.queue.first {
            if actions.count != index {
                let visible = state.tableTurn(seat,hole:deal.hole[seat],board:Array(deal.board.prefix(state.street)),history:actions)
                let stream = deal.seed &+ UInt32(seat*17+state.street) &* 2654435761 &+ counts[seat]
                counts[seat] &+= 1
                if freeOnly && seat == hero { next = SixMaxMove(state.cost > 0 ? .fold : .check) }
                else { next = SixMaxBot.response(visible,profile:profile(at:seat),seed:stream,trials:48) }
                if seat == hero && next.kind != .fold && next.kind != .check { reinvested = true }
                if next.kind != .fold { direct = false }
            }
            action.position = ActionLedger.seats[seat]
            action.kind = next.kind
            action.street = state.street
            action.amount = next.to.map { String(Double($0)/100) } ?? ""
            try state.apply(action)
            actions.append(action)
            if state.folded.contains(hero) { return (ledger.paid[hero]-state.paid[hero],reinvested,false) }
        }
        if state.active.count == 1 { return (ledger.paid[hero]+state.pot-state.paid[hero],reinvested,direct) }
        let invested = state.paid.map { Int(($0*100).rounded()) }
        let payout = try Payout(invested:invested,folded:state.folded,scores:deal.ranks,first:4)
        return (ledger.paid[hero]-state.paid[hero]+Double(payout.awards[hero])/100,reinvested,false)
    }
}
