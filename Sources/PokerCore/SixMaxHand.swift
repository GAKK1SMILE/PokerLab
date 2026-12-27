import Foundation

/// One six-handed cash hand. The ledger runs the betting, while this value
/// controls when the next street and the opponents' cards become visible.
public struct SixMaxHand: Sendable {
    public let hero: Int
    public let startingStacks: [Int]
    public private(set) var board = [Int]()
    public private(set) var contributions: [Int]
    public private(set) var actions = [HandAction]()
    public private(set) var events = [SixMaxEvent]()
    public private(set) var result: SixMaxResult?

    private var ledger: ActionLedger
    private let hands: [[Int]]
    private let runout: [Int]

    public init(stacks: [Int], hero: Int, seed: UInt32) throws {
        guard ActionLedger.seats.indices.contains(hero) else { throw LabError("请选择有效座位") }
        guard stacks.count == 6, stacks.allSatisfy({ (100...10_000_000).contains($0) }) else {
            throw LabError("六个位置的起始筹码须在 1 至 100,000 BB 之间")
        }
        self.hero = hero
        startingStacks = stacks
        ledger = try ActionLedger(stacks: stacks.map { Double($0) / 100 })
        contributions = ledger.contributions.map(Self.units)

        // Deal twice clockwise from the small blind. Burn one card before
        // each street, so only 20 draws are needed for a complete hand.
        var random = DealRandom(seed)
        let deck = random.sample(Cards.deck, 20)
        hands = stacks.indices.map { seat in
            let first = (seat + 2) % 6
            return [deck[first], deck[first + 6]]
        }
        runout = [deck[13], deck[14], deck[15], deck[17], deck[19]]
    }

    private static func units(_ bb: Double) -> Int { Int((bb * 100).rounded()) }

    public var street: Int { board.count }
    public var folded: Set<Int> { ledger.folded }
    public var paid: [Int] { ledger.paid.map(Self.units) }
    public var pot: Int { Self.units(ledger.pot) }
    public var stacks: [Int] {
        let invested = paid
        return startingStacks.indices.map { i in
            startingStacks[i] - invested[i] + (result?.awards[i] ?? 0)
        }
    }
    public var visibleHands: [Int: [Int]] {
        var shown = [hero: hands[hero]]
        if result?.showdown == true {
            for seat in ledger.active { shown[seat] = hands[seat] }
        }
        return shown
    }
    public var needsDeal: Bool {
        result == nil && street < 5 && (ledger.finished || ledger.street > street)
    }
    public var turn: SixMaxTurn? {
        guard ledger.street == street, let seat = ledger.queue.first else { return nil }
        return SixMaxTurn(seat: seat, hole: hands[seat], board: board, stacks: stacks,
                          contributions: contributions, folded: folded, pot: pot, cost: Self.units(ledger.cost),
                          minRaiseTo: Self.units(ledger.minRaiseTo), maxRaiseTo: Self.units(ledger.maxRaiseTo),
                          available: ledger.available, actions: actions)
    }

    public mutating func act(_ move: SixMaxMove) throws {
        guard let turn, turn.available.contains(move.kind) else { throw LabError("当前不能执行此行动") }
        let seat = turn.seat
        let old = contributions[seat]
        let total: Int
        var amount = ""
        if move.kind.usesAmount {
            guard let to = move.to, to >= turn.minRaiseTo, to <= turn.maxRaiseTo else {
                throw LabError("请在本轮允许的范围内填写下注总额")
            }
            total = to
            amount = to.isMultiple(of: 100) ? String(to / 100) : String(Double(to) / 100)
        } else {
            guard move.to == nil else { throw LabError("该行动无需填写金额") }
            switch move.kind {
            case .allIn: total = turn.maxRaiseTo
            case .call: total = old + turn.cost
            default: total = old
            }
        }

        let action = HandAction(ActionLedger.seats[seat], move.kind, amount, street: street)
        var next = ledger
        try next.apply(action)
        result = try settlement(for: next, board: board)
        ledger = next
        // The ledger may already have advanced. Keep the just-completed
        // round's chips on the table until the caller actually deals.
        if ledger.street == street { contributions = ledger.contributions.map(Self.units) }
        else { contributions[seat] = total }
        actions.append(action)
        events.append(SixMaxEvent(seat: seat, street: street, move: move, added: total - old, total: total, pot: pot))
    }

    public mutating func dealNextStreet() throws {
        guard needsDeal else { throw LabError("当前不能继续发牌") }
        let nextBoard = Array(runout.prefix(street == 0 ? 3 : street + 1))
        result = try settlement(for: ledger, board: nextBoard)
        board = nextBoard
        contributions = Array(repeating: 0, count: startingStacks.count)
    }

    private func settlement(for ledger: ActionLedger, board: [Int]) throws -> SixMaxResult? {
        guard ledger.finished else { return nil }
        let showdown = ledger.active.count > 1
        var scores = Array(repeating: 0, count: hands.count)
        if showdown {
            guard board.count == 5 else { return nil }
            for seat in ledger.active { scores[seat] = try Rank.evaluate(hands[seat] + board) }
        }
        // The ledger has already removed uncalled chips. Start odd-chip
        // distribution at the first seat clockwise after the button.
        let payout = try Payout(invested: ledger.paid.map(Self.units), folded: ledger.folded,
                                scores: scores, first: 4)
        return SixMaxResult(awards: payout.awards, refunds: ledger.refunds.map(Self.units),
                            pots: payout.shares.map { $0.reduce(0, +) },
                            winners: payout.winners, shares: payout.shares, showdown: showdown)
    }
}
