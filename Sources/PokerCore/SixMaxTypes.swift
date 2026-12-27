import Foundation

/// Position indices follow ActionLedger.seats. All amounts in the table
/// engine are exact chip units (100 units = 1 BB). Only the UI formats BB.
public struct SixMaxMove: Equatable, Sendable {
    public let kind: HandAction.Kind
    public let to: Int?
    public init(_ kind: HandAction.Kind, to: Int? = nil) {
        self.kind = kind
        self.to = to
    }
}

/// The only input a decision-maker can receive. No deck, deal seed, opponent
/// hole cards or future board is reachable through this value.
public struct SixMaxTurn: Sendable {
    public let seat: Int
    public let hole: [Int]
    public let board: [Int]
    public let stacks: [Int]
    public let contributions: [Int]
    public let folded: Set<Int>
    public let pot: Int
    public let cost: Int
    public let minRaiseTo: Int
    public let maxRaiseTo: Int
    public let available: [HandAction.Kind]
    public let actions: [HandAction]
    public var street: Int { board.count }
    public var high: Int { contributions.max() ?? 0 }

    public init(seat:Int, hole:[Int], board:[Int], stacks:[Int], contributions:[Int],
                folded:Set<Int>, pot:Int, cost:Int, minRaiseTo:Int, maxRaiseTo:Int,
                available:[HandAction.Kind], actions:[HandAction]) {
        self.seat = seat
        self.hole = hole
        self.board = board
        self.stacks = stacks
        self.contributions = contributions
        self.folded = folded
        self.pot = pot
        self.cost = cost
        self.minRaiseTo = minRaiseTo
        self.maxRaiseTo = maxRaiseTo
        self.available = available
        self.actions = actions
    }
}

public struct SixMaxEvent: Sendable {
    public let seat: Int
    public let street: Int
    public let move: SixMaxMove
    public let added: Int       // New investment before any uncalled amount is returned
    public let total: Int       // Acting seat's street total before any refund
    public let pot: Int         // Actual pot after this action and any refunds
}

public struct SixMaxResult: Sendable {
    public let awards: [Int]    // Per seat, excluding refunds
    public let refunds: [Int]   // Uncalled bets returned, already included in final stacks
    public let pots: [Int]      // Main pot first, then side pots
    public let winners: [[Int]] // Winners by pot
    public let shares: [[Int]]  // Same order as winners, in chip units
    public let showdown: Bool
}
