import Foundation

/// SplitMix64 for reproducible table shuffles. Course examples and saved
/// calculator codes continue to use their original generator.
private struct TableRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

/// One six-handed cash hand. The ledger runs the betting, while this value
/// controls when the next street and the opponents' cards become visible.
public struct SixMaxHand: Sendable {
    public static let stackLimit = 10_000_000 // 100,000 BB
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

    public init(stacks: [Int], hero: Int, seed: UInt64) throws {
        guard ActionLedger.seats.indices.contains(hero) else { throw LabError("请选择有效座位") }
        guard stacks.count == 6, stacks.allSatisfy({ (100...Self.stackLimit).contains($0) }) else {
            throw LabError("六个位置的起始筹码须在 1 至 100,000 BB 之间")
        }
        self.hero = hero
        startingStacks = stacks
        ledger = try ActionLedger(stacks: stacks.map { Double($0) / 100 })
        contributions = ledger.contributions.map(ActionLedger.chips)

        // Deal twice clockwise from the small blind. Burn one card before
        // each street, so only 20 draws are needed for a complete hand.
        var random = TableRandom(state:seed)
        var deck = Cards.deck
        for i in 0..<20 { deck.swapAt(i,Int.random(in:i..<52,using:&random)) }
        hands = stacks.indices.map { seat in
            let first = (seat + 2) % 6
            return [deck[first], deck[first + 6]]
        }
        runout = [deck[13], deck[14], deck[15], deck[17], deck[19]]
    }

    public var street: Int { board.count }
    public var folded: Set<Int> { ledger.folded }
    public var paid: [Int] { ledger.paid.map(ActionLedger.chips) }
    public var pot: Int { ActionLedger.chips(ledger.pot) }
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
        return ledger.tableTurn(seat,hole:hands[seat],board:board,history:actions)
    }

    public mutating func act(_ move: SixMaxMove) throws {
        guard let turn else { throw LabError("当前不能执行此行动") }
        try turn.validate(move)
        let seat = turn.seat
        let old = contributions[seat]
        let total = turn.total(move)
        let amount = move.to.map { $0.isMultiple(of:100) ? String($0/100) : String(Double($0)/100) } ?? ""
        let action = HandAction(ActionLedger.seats[seat], move.kind, amount, street: street)
        var next = ledger
        try next.apply(action)
        result = try settlement(for: next, board: board)
        ledger = next
        // The ledger may already have advanced. Keep the just-completed
        // round's chips on the table until the caller actually deals.
        if ledger.street == street { contributions = ledger.contributions.map(ActionLedger.chips) }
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
        let payout = try Payout(invested: ledger.paid.map(ActionLedger.chips), folded: ledger.folded,
                                scores: scores, first: 4)
        return SixMaxResult(awards: payout.awards, refunds: ledger.refunds.map(ActionLedger.chips),
                            pots: payout.shares.map { $0.reduce(0, +) },
                            winners: payout.winners, shares: payout.shares, showdown: showdown)
    }
}
