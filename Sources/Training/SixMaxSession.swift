import Foundation
import PokerCore

/// The hero stays at the bottom. The six ledger positions move one place
/// counterclockwise between hands, keeping chips and style with the player.
public struct SixMaxSession: Sendable {
    public static let buyIn = 10_000
    public private(set) var hand: SixMaxHand
    /// Physical opponents 1...5 clockwise from the user. Never indexed by position.
    public private(set) var profiles: [SixMaxProfile]
    public private(set) var id = UUID().uuidString
    public private(set) var number = 1
    public private(set) var reloaded = Set<Int>()
    /// Cumulative excess by physical player, so moving the button cannot
    /// transfer a player's reserve to the next seat.
    public private(set) var banked = [Int](repeating:0,count:6)
    public private(set) var transferred = [Int](repeating:0,count:6)
    private var previousNet = 0
    private var started = Date()

    public init(seed: UInt64 = .random(in: .min ... .max), profiles: [SixMaxProfile] = SixMaxProfile.defaults) throws {
        try self.init(hand:SixMaxHand(stacks:Array(repeating:Self.buyIn,count:6),hero:0,seed:seed),profiles:profiles)
    }

    init(hand:SixMaxHand,profiles:[SixMaxProfile]) throws {
        try SixMaxProfile.validate(profiles)
        self.profiles = profiles
        self.hand = hand
    }

    public func seat(for player: Int) -> Int { (player + hand.hero) % 6 }
    public func player(at seat: Int) -> Int { (seat - hand.hero + 6) % 6 }
    public func profile(at seat: Int) -> SixMaxProfile? {
        let i = player(at: seat)
        return i == 0 ? nil : profiles[i-1]
    }

    public mutating func setProfilesBeforeAction(_ profiles: [SixMaxProfile]) throws {
        guard hand.actions.isEmpty else { throw LabError("本手已有行动，新的打法从下一手生效") }
        try SixMaxProfile.validate(profiles)
        self.profiles = profiles
    }
    public var delta: Int {
        hand.result == nil ? 0 : hand.stacks[hand.hero] - hand.startingStacks[hand.hero]
    }
    public var net: Int { previousNet + delta }

    public mutating func act(_ move: SixMaxMove) throws { try hand.act(move) }
    public mutating func deal() throws { try hand.dealNextStreet() }

    public mutating func next(seed: UInt64 = .random(in: .min ... .max), profiles: [SixMaxProfile]? = nil) throws {
        guard hand.result != nil else { throw LabError("请先完成这一手") }
        if let profiles { try SixMaxProfile.validate(profiles) }
        let final = hand.stacks
        let rotated = final.indices.map { final[($0 + 1) % 6] }
        let reload = Set(rotated.indices.filter { rotated[$0] < 100 })
        let excess = rotated.map { max(0,$0-SixMaxHand.stackLimit) }
        let next = try SixMaxHand(stacks: rotated.map { $0 < 100 ? Self.buyIn : min($0,SixMaxHand.stackLimit) },
                                  hero: (hand.hero + 5) % 6, seed: seed)
        // Book only settled profits, never the practice-chip reload.
        previousNet += delta
        transferred = excess
        for i in excess.indices where excess[i] > 0 {
            banked[(i-next.hero+6)%6] += excess[i]
        }
        if let profiles { self.profiles = profiles }
        hand = next
        number += 1
        reloaded = reload
        id = UUID().uuidString
        started = Date()
    }

    public func label(_ seat: Int) -> String {
        ActionLedger.seats[seat] + (seat == hand.hero ? " · 你" : "")
    }
    public var distribution: [String] {
        guard let result = hand.result else { return [] }
        var lines = [String]()
        for i in result.pots.indices {
            let who = zip(result.winners[i], result.shares[i]).map { seat, share in
                label(seat) + " +" + Self.amount(share)
            }.joined(separator: "，")
            let pool = i == 0 ? (result.pots.count == 1 ? "底池" : "主池") : "边池 \(i)"
            lines.append("\(pool) \(Self.amount(result.pots[i]))　\(who)")
        }
        for seat in result.refunds.indices where result.refunds[seat] > 0 {
            lines.append("退回 \(label(seat)) \(Self.amount(result.refunds[seat]))")
        }
        return lines
    }

    /// Reuse the editable, auditable personal hand format. The record has
    /// no RNG state or hidden mucked cards, even after a folded hero wins no pot.
    public func record() -> HandHistory? {
        guard let result = hand.result else { return nil }
        let shown = hand.visibleHands
        var record = HandHistory()
        record.fromSixMax = true
        record.sixMaxProfiles = profiles
        record.id = id
        record.date = started
        record.position = ActionLedger.seats[hand.hero]
        record.hero = Cards.show(shown[hand.hero] ?? [])
        record.title = "六人桌 · 第 \(number) 手　" + record.hero
        record.stack = Self.amount(hand.startingStacks[hand.hero])
        record.startingBB = Dictionary(uniqueKeysWithValues: zip(ActionLedger.seats, hand.startingStacks.map(Self.amount)))
        record.board = Cards.show(hand.board)
        record.actions = hand.actions
        let opponents = shown.keys.sorted().filter { $0 != hand.hero }
        if !hand.folded.contains(hand.hero), opponents.count == 1, let seat = opponents.first {
            record.opponent = Cards.show(shown[seat] ?? [])
        }
        let revealed = opponents.map { label($0) + " " + Cards.show(shown[$0] ?? []) }
        record.history = ([result.showdown ? "摊牌　" + revealed.joined(separator: "　") : "未摊牌"] + distribution).joined(separator: "\n")
        record.notes = "离线六人桌 · 盲注 0.5/1 BB · 本手净额 " + signed(Double(delta) / 100)
        return record
    }

    public static func amount(_ units: Int) -> String { fmt(Double(units) / 100) }
}

public extension SixMaxSession {
    func reviewInput() throws -> SixMaxReviewInput {
        guard hand.result != nil, let hole = hand.visibleHands[hand.hero] else {
            throw LabError("结束这一手后才能查看点评")
        }
        return try SixMaxReviewInput(hero:hand.hero,hole:hole,board:hand.board,
                                     startingStacks:hand.startingStacks,actions:hand.actions,profiles:profiles)
    }
}

public extension HandHistory {
    var hasSixMaxSource: Bool {
        fromSixMax ?? (title.hasPrefix("六人桌 · 第 ") && notes.hasPrefix("离线六人桌 · 盲注"))
    }

    /// Rebuild from the saved public ledger on demand. Neither edits to notes
    /// nor the recorded opponent hand can feed the decision model.
    func reviewInput() throws -> SixMaxReviewInput {
        guard hasSixMaxSource, let actions, let heroSeat = ActionLedger.seats.firstIndex(of:position) else {
            throw LabError("逐步点评需要六人桌的完整行动记录")
        }
        let stacks = try ActionLedger.seats.map { name -> Int in
            guard let n = Double(startingBB?[name] ?? ""), (1...100_000).contains(n),
                  abs((n*100).rounded()-n*100) < 1e-6 else { throw LabError("请核对 \(name) 的起始筹码") }
            return Int((n*100).rounded())
        }
        return try SixMaxReviewInput(hero:heroSeat,hole:Cards.parse(hero),board:Cards.parse(board),startingStacks:stacks,actions:actions,
                                     profiles:sixMaxProfiles ?? SixMaxProfile.defaults)
    }
}
