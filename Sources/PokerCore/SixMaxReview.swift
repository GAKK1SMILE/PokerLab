import Foundation

/// A finished score sheet with the result, RNG, mucked and shown opponents'
/// hands deliberately omitted. Only the projection at a decision is scored.
public struct SixMaxReviewInput: Sendable {
    public let hero: Int
    public let hole: [Int]
    public let decisions: [SixMaxSpot]
    public let walk: Bool

    public init(hero: Int, hole: [Int], board: [Int], startingStacks: [Int], actions: [HandAction],
                profiles: [SixMaxProfile] = SixMaxProfile.defaults) throws {
        try SixMaxProfile.validate(profiles)
        guard ActionLedger.seats.indices.contains(hero), hole.count == 2,
              Cards.stages.contains(board.count), startingStacks.count == 6,
              startingStacks.allSatisfy({ (100...10_000_000).contains($0) }) else {
            throw LabError("缺少六人桌座位、手牌或起始筹码")
        }
        try Cards.validate(hole + board)
        var ledger = try ActionLedger(stacks: startingStacks.map { Double($0)/100 })
        var previous = [ActionLedger]()
        var prefix = [HandAction]()
        var decisions = [SixMaxSpot]()
        for var action in actions {
            guard action.street <= board.count else { throw LabError("当前牌谱缺少对应街道的公共牌") }
            action.id = "" // Never seed or match on a recording-specific identifier.
            let before = ledger
            try ledger.apply(action)
            if before.queue.first == hero {
                let turn = before.tableTurn(hero, hole: hole, board: Array(board.prefix(before.street)), history: prefix)
                var move = SixMaxMove(action.kind)
                if action.kind.usesAmount {
                    let target = (Double(action.amount) ?? 0) * 100
                    guard abs(target.rounded()-target) < 1e-6 else { throw LabError("点评需要精确到 0.01 BB 的金额") }
                    move = Int(target.rounded()) == turn.maxRaiseTo ? SixMaxMove(.allIn) : SixMaxMove(action.kind,to:Int(target.rounded()))
                }
                // A capped call is a call, even when a ledger encoded it as all-in.
                if move.kind == .allIn && turn.cost == turn.stacks[hero] { move = SixMaxMove(.call) }
                decisions.append(SixMaxSpot(turn:turn, ledger:before, move:move, prior:previous,profiles:profiles))
            }
            previous.append(before)
            prefix.append(action)
        }
        guard ledger.finished else { throw LabError("牌局结束后才能逐步点评") }
        self.hero = hero
        self.hole = hole
        self.decisions = decisions
        walk = decisions.isEmpty && ledger.active == [hero]
    }
}

extension ActionLedger {
    func tableTurn(_ seat: Int, hole: [Int], board: [Int], history: [HandAction]) -> SixMaxTurn {
        SixMaxTurn(seat:seat, hole:hole, board:board,
                   stacks:stacks.indices.map { Int(((stacks[$0]-paid[$0])*100).rounded()) },
                   contributions:contributions.map { Int(($0*100).rounded()) },
                   folded:folded, pot:Int((pot*100).rounded()), cost:Int((cost*100).rounded()),
                   minRaiseTo:Int((minRaiseTo*100).rounded()), maxRaiseTo:Int((maxRaiseTo*100).rounded()),
                   available:available, actions:history)
    }
}

/// The action is separated from the information available before it.
public struct SixMaxSpot: Sendable {
    public let turn: SixMaxTurn
    public let ledger: ActionLedger
    public let move: SixMaxMove
    let prior: [ActionLedger]
    public let profiles: [SixMaxProfile]
    public var index: Int { turn.actions.count }
    public var street: Int { turn.street }
    public var hero: Int { turn.seat }
    public var position: String { ActionLedger.seats[hero] }
    public var rivals: [Int] { ledger.active.filter { $0 != hero } }
    public var handClass: String { Cards.handClass(turn.hole[0],turn.hole[1]) }
    public var opening: Bool { street == 0 && turn.actions.allSatisfy { $0.kind == .fold } }
    public var effective: Int {
        let other = rivals.map { turn.stacks[$0]+turn.contributions[$0] }.max() ?? 0
        return min(turn.maxRaiseTo,other)
    }
    public var closingCall: Bool {
        guard turn.cost > 0, ledger.queue.count == 1 else { return false }
        return street == 5 || (ledger.active.filter {
            turn.stacks[$0] > ($0 == hero ? turn.cost : 0)
        }.count <= 1)
    }
    public var canReopen: Bool { turn.available.contains(.allIn) && turn.maxRaiseTo > turn.high }

    /// A short stack cannot buy the part of the pot above its total outlay.
    /// Dead money below its cap still counts. Do not use the last bet twice.
    public var eligibleAfterCall: Int {
        var paid = ledger.paid.map { Int(($0*100).rounded()) }
        paid[hero] += turn.cost
        return paid.reduce(0) { $0 + min($1,paid[hero]) }
    }
    public var price: Double? {
        turn.cost > 0 ? Double(turn.cost) / Double(eligibleAfterCall) : nil
    }
    public var aggressor: Int? {
        for i in turn.actions.indices.reversed() where turn.actions[i].street == street {
            let a = turn.actions[i]
            if a.kind.usesAmount || (a.kind == .allIn && prior[i].maxRaiseTo > prior[i].high + 1e-7) {
                return prior[i].queue.first
            }
        }
        return nil
    }
    public func profile(at seat:Int) -> SixMaxProfile {
        let offset = (seat-hero+6)%6
        return offset == 0 ? SixMaxProfile(.steady) : profiles[offset-1]
    }
    public func style(at seat:Int) -> SixMaxStyle? { profile(at:seat).preset }
    public func total(_ action:SixMaxMove) -> Int {
        switch action.kind {
        case .allIn: return turn.maxRaiseTo
        case .call: return turn.contributions[hero] + turn.cost
        default: return action.to ?? turn.contributions[hero]
        }
    }
    public func risk(_ action:SixMaxMove) -> Int {
        max(0,min(total(action),effective)-turn.contributions[hero])
    }
    public func aggressive(_ action:SixMaxMove) -> Bool { total(action) > turn.high }

    /// Include the actual size, the passive option and a few legal anchors.
    /// No free folds, uncallable overbets, duplicate shoves or closed raises.
    public var candidates: [SixMaxMove] {
        var options = turn.cost == 0 ? [SixMaxMove(.check)] : [SixMaxMove(.fold),SixMaxMove(.call)]
        func add(_ action:SixMaxMove) {
            if !options.contains(action) { options.append(action) }
        }
        func sized(_ to:Int) {
            guard let kind = turn.available.first(where:\.usesAmount) else { return }
            let target = min(effective,max(turn.minRaiseTo,to))
            guard target >= turn.minRaiseTo else { return }
            add(target == turn.maxRaiseTo ? SixMaxMove(.allIn) : SixMaxMove(kind,to:target))
        }
        if canReopen {
            if street == 0 && turn.high <= 100 {
                let callers = turn.actions.filter { $0.kind == .call }.count
                sized((hero >= 4 ? 300 : 250) + callers*100)
                sized(400 + callers*100)
            } else {
                let after = turn.pot + turn.cost
                let ratios = street == 0 ? [0.65,1.0] : (turn.cost == 0 ? [1.0/3,2.0/3,1.0] : [0.5,1.0])
                for fraction in ratios {
                    sized(turn.high + Int((Double(after)*fraction).rounded()))
                }
            }
            if turn.maxRaiseTo < turn.minRaiseTo || (effective < turn.minRaiseTo && effective > turn.high) {
                if turn.available.contains(.allIn) && turn.maxRaiseTo < turn.minRaiseTo { add(SixMaxMove(.allIn)) }
                else if let kind = turn.available.first(where:\.usesAmount) { add(SixMaxMove(kind,to:turn.minRaiseTo)) }
            } else if effective-turn.high <= (turn.pot+turn.cost)*2 || (street == 0 && effective <= 1200) {
                sized(effective)
            }
        }
        // A nominal all-in can exceed the highest callable total. Price it
        // exactly once and keep the label of the player's actual action.
        if aggressive(move) { options.removeAll { aggressive($0) && risk($0) == risk(move) } }
        add(move)
        return options
    }
}

public extension SixMaxSpot {
    enum OpeningBand: Sendable { case core, fringe, outside }

    /// A seat-specific teaching baseline for an unopened, non-short table.
    /// Do not transfer opening ranges to a limp, a re-raise or a short stack.
    var openingBand: OpeningBand? {
        guard opening, hero < 5, effective >= 2000 else { return nil }
        let strength = SixMaxBot.topPercent[handClass] ?? 100
        let width = SixMaxBot.openWidths[hero]
        if strength < width * 0.72 { return .core }
        if strength <= width * 1.2 { return .fringe }
        return .outside
    }

    /// Count one-card straight and flush completions separately from
    /// winning outs. A shared straight or flush on the board doesn't count.
    func drawCards() throws -> (straight: Set<Int>, flush: Set<Int>) {
        guard [3,4].contains(street), try Rank.evaluate(turn.hole + turn.board) < 4_000_000 else { return ([],[]) }
        let outs = try Rank.outs(turn.hole+turn.board)
        return (outs.straight.filter { !Rank.made(turn.board+[$0]).straight },
                outs.flush.filter { !Rank.made(turn.board+[$0]).flush })
    }

    enum RiverStrength: Sendable { case boardLocked, unbeatable, playsBoard, ordinary }
    var riverStrength: RiverStrength {
        guard street == 5 else { return .ordinary }
        let board = Rank.mask(turn.board)
        let hero = Rank.score(board | Rank.mask(turn.hole))
        let playsBoard = Rank.score(board) == hero
        let unseen = Cards.remaining(turn.board+turn.hole)
        for i in unseen.indices {
            for j in (i+1)..<unseen.count {
                if Rank.score(board | (1 << unseen[i]) | (1 << unseen[j])) > hero {
                    return playsBoard ? .playsBoard : .ordinary
                }
            }
        }
        return playsBoard ? .boardLocked : .unbeatable
    }
}

public extension SixMaxSpot {
    /// Reconstruct exactly one live decision, without a deal seed, opponents'
    /// downcards, or future actions. The passive branch is just a baseline.
    static func pending(_ visible:SixMaxTurn, startingStacks:[Int],
                        profiles:[SixMaxProfile] = SixMaxProfile.defaults) throws -> SixMaxSpot {
        try SixMaxProfile.validate(profiles)
        guard startingStacks.count == 6, visible.hole.count == 2, Cards.stages.contains(visible.street) else {
            throw LabError("正在等待完整决策信息")
        }
        try Cards.validate(visible.hole+visible.board)
        var history = visible.actions
        for i in history.indices { history[i].id = "" }
        let replay = ReplayAudit(actions:history,stacks:startingStacks.map { Double($0)/100 })
        guard replay.issue == nil, let ledger = replay.last,
              ledger.queue.first == visible.seat, ledger.street == visible.street else {
            throw LabError("当前行动和牌局记录不匹配")
        }
        let turn = ledger.tableTurn(visible.seat,hole:visible.hole,board:visible.board,history:history)
        return SixMaxSpot(turn:turn,ledger:ledger,move:SixMaxMove(turn.cost == 0 ? .check : .call),
                          prior:Array(replay.states.dropLast()),profiles:profiles)
    }

    func choosing(_ action:SixMaxMove) throws -> SixMaxSpot {
        guard turn.available.contains(action.kind) else { throw LabError("当前不能执行此操作") }
        var chosen = action
        if action.kind.usesAmount {
            guard let to = action.to, to >= turn.minRaiseTo, to <= turn.maxRaiseTo else {
                throw LabError("金额超出本轮允许范围")
            }
            if to == turn.maxRaiseTo { chosen = SixMaxMove(.allIn) }
        } else if action.to != nil { throw LabError("该动作不需要金额") }
        if chosen.kind == .allIn && turn.cost == turn.stacks[hero] { chosen = SixMaxMove(.call) }
        return SixMaxSpot(turn:turn,ledger:ledger,move:chosen,prior:prior,profiles:profiles)
    }
}
