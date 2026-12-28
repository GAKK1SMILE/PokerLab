import PokerCore
import Testing

struct SixMaxHandTests {
    private let full = Array(repeating: 10_000, count: 6)

    @Test func blindsAndInvalidActions() throws {
        for stacks in [[100], [99, 100, 100, 100, 100, 100], [100, 100, 100, 100, 100, Int.max]] {
            #expect(throws: LabError.self) { try SixMaxHand(stacks: stacks, hero: 0, seed: 1) }
        }
        #expect(throws: LabError.self) { try SixMaxHand(stacks: full, hero: 6, seed: 1) }
        var hand = try SixMaxHand(stacks: full, hero: 2, seed: 1)
        let turn = try #require(hand.turn)
        #expect(turn.seat == 0 && turn.cost == 100 && turn.pot == 150)
        #expect(turn.minRaiseTo == 200 && turn.maxRaiseTo == 10_000)
        #expect(turn.contributions == [0, 0, 0, 0, 50, 100])
        #expect(turn.stacks == [10_000, 10_000, 10_000, 10_000, 9950, 9900])
        #expect(throws: LabError.self) { try hand.dealNextStreet() }
        let invalid: [SixMaxMove] = [.init(.unknown), .init(.check), .init(.call, to: 100), .init(.allIn, to: 999),
                                     .init(.bet, to: 200), .init(.raise), .init(.raise, to: 199), .init(.raise, to: Int.max)]
        for move in invalid { #expect(throws: LabError.self) { try hand.act(move) } }
        #expect(hand.actions.isEmpty && hand.events.isEmpty && hand.board.isEmpty)
        #expect(hand.turn?.seat == 0 && hand.pot == 150)
        try hand.act(.init(.raise, to: 251))
        #expect(hand.actions.first?.amount == "2.51")
        #expect(hand.turn?.cost == 251 && hand.turn?.minRaiseTo == 402)
    }

    @Test func streetOrderAndPrivateCards() throws {
        var hand = try SixMaxHand(stacks: full, hero: 3, seed: 12)
        var holes = [Int: [Int]]()
        for seat in 0..<6 {
            let turn = try #require(hand.turn)
            #expect(turn.seat == seat && turn.board.isEmpty && turn.hole.count == 2)
            #expect(turn.actions.count == seat && hand.visibleHands.keys.sorted() == [3])
            holes[seat] = turn.hole
            if seat == 5 { #expect(throws: LabError.self) { try hand.act(.init(.fold)) } }
            try hand.act(.init(seat == 5 ? .check : .call))
        }
        #expect(hand.events.map(\.added) == [100, 100, 100, 100, 50, 0])
        #expect(hand.contributions == Array(repeating: 100, count: 6))
        #expect(hand.visibleHands[3] == holes[3])
        for street in [3, 4, 5] {
            #expect(hand.needsDeal && hand.turn == nil && hand.result == nil)
            #expect(throws: LabError.self) { try hand.act(.init(.check)) }
            try hand.dealNextStreet()
            #expect(hand.street == street && !hand.needsDeal)
            #expect(hand.contributions.allSatisfy { $0 == 0 })
            #expect(throws: LabError.self) { try hand.dealNextStreet() }
            for seat in [4, 5, 0, 1, 2, 3] {
                let turn = try #require(hand.turn)
                #expect(turn.seat == seat && turn.hole == holes[seat] && turn.board == hand.board)
                #expect(hand.visibleHands.count == 1 && turn.pot == 600)
                try hand.act(.init(.check))
            }
        }
        #expect(hand.visibleHands == holes && hand.result?.showdown == true)
        try Cards.validate(hand.board + holes.values.flatMap { $0 })
        #expect(hand.stacks.reduce(0, +) == 60_000)
        #expect(hand.pot == 600 && hand.paid.reduce(0, +) == 600)
        let audit = ReplayAudit(actions: hand.actions, stacks: full.map { Double($0) / 100 })
        #expect(audit.issue == nil && audit.last?.finished == true)

        // A different hero and betting line cannot alter the seeded deal.
        var repeatDeal = try SixMaxHand(stacks: full, hero: 1, seed: 12)
        for _ in 0..<6 { try repeatDeal.act(.init(.allIn)) }
        for _ in 0..<3 { try repeatDeal.dealNextStreet() }
        #expect(repeatDeal.board == hand.board && repeatDeal.visibleHands == holes)
    }

    @Test func walkAndUncalledRaise() throws {
        var walk = try SixMaxHand(stacks: full, hero: 0, seed: 1)
        for _ in 0..<5 { try walk.act(.init(.fold)) }
        #expect(walk.stacks == [10_000, 10_000, 10_000, 10_000, 9950, 10_050])
        #expect(walk.pot == 100 && walk.result?.refunds[5] == 50)
        #expect(walk.result?.showdown == false && walk.visibleHands.keys.sorted() == [0])

        var hand = try SixMaxHand(stacks: full, hero: 5, seed: 1)
        try hand.act(.init(.raise, to: 333))
        for _ in 0..<5 { try hand.act(.init(.fold)) }
        let result = try #require(hand.result)
        #expect(!result.showdown && hand.board.isEmpty && hand.visibleHands.count == 1)
        #expect(result.refunds[0] == 233 && result.awards[0] == 250)
        #expect(hand.events.first?.total == 333 && hand.events.last?.pot == 250)
        #expect(hand.paid == [100, 0, 0, 0, 50, 100] && hand.stacks[0] == 10_150)
        #expect(!hand.needsDeal && hand.turn == nil)
        #expect(throws: LabError.self) { try hand.dealNextStreet() }
        #expect(throws: LabError.self) { try hand.act(.init(.call)) }
        #expect(hand.stacks.reduce(0, +) == 60_000 && hand.actions.count == 6)
    }

    @Test func shortRaiseAndReopening() throws {
        var hand = try SixMaxHand(stacks: [900, 900, 300, 900, 900, 900], hero: 2, seed: 5)
        try hand.act(.init(.raise, to: 250))
        try hand.act(.init(.call))
        try hand.act(.init(.allIn))
        #expect(hand.turn?.available.contains(.raise) == true)
        for _ in 0..<3 { try hand.act(.init(.fold)) }
        #expect(hand.turn?.cost == 50 && hand.turn?.available == [.fold, .call])
        #expect(throws: LabError.self) { try hand.act(.init(.allIn)) }
        try hand.act(.init(.call))
        try hand.act(.init(.call))
        try hand.dealNextStreet()
        #expect(hand.turn?.seat == 0 && hand.turn?.available.contains(.bet) == true)
        try hand.act(.init(.bet, to: 175))
        try hand.act(.init(.raise, to: 358))
        try hand.act(.init(.call))
        #expect(hand.events.last?.added == 183 && hand.events.last?.total == 358)
        #expect(hand.pot == 1766 && hand.needsDeal)
    }

    @Test func allInRunoutAndSidePots() throws {
        let stacks = [1000, 499, 401, 300, 200, 100]
        var hand = try SixMaxHand(stacks: stacks, hero: 3, seed: 26)
        for seat in 0..<5 {
            #expect(hand.turn?.seat == seat)
            try hand.act(.init(.allIn))
        }
        #expect(hand.events.map(\.added) == [1000, 499, 401, 300, 150])
        #expect(hand.paid == [499, 499, 401, 300, 200, 100] && hand.stacks[0] == 501)
        for street in [3, 4, 5] {
            #expect(hand.needsDeal && hand.turn == nil && hand.visibleHands.count == 1)
            try hand.dealNextStreet()
            #expect(hand.street == street && hand.turn == nil)
            #expect(hand.contributions.allSatisfy { $0 == 0 })
        }
        let result = try #require(hand.result)
        #expect(result.showdown && !hand.needsDeal && hand.visibleHands.count == 6)
        #expect(result.pots == [600, 500, 400, 303, 196])
        #expect(result.winners == [[3], [3], [3], [0], [0]])
        #expect(result.refunds == [501, 0, 0, 0, 0, 0])
        #expect(result.awards == [499, 0, 0, 1500, 0, 0])
        #expect(result.awards.reduce(0, +) == hand.pot)
        #expect(hand.stacks.reduce(0, +) == stacks.reduce(0, +))
    }

    @Test func foldedMoneyAndSplitPot() throws {
        // Seed 100 ties BTN and BB. Folded money does not create side pots,
        // and an odd unit goes to BB as the first winner left of the button.
        for (co, btn, shares) in [(704, 1005, [1684, 1684]), (705, 1007, [1687, 1686])] {
            var hand = try SixMaxHand(stacks: full, hero: 0, seed: 100)
            for to in [201, 403, co, btn] { try hand.act(.init(.raise, to: to)) }
            try hand.act(.init(.fold))
            try hand.act(.init(.call))
            for _ in 0..<3 { try hand.act(.init(.fold)) }
            for _ in 0..<3 {
                try hand.dealNextStreet()
                try hand.act(.init(.check))
                try hand.act(.init(.check))
            }
            let result = try #require(hand.result)
            #expect(hand.visibleHands.keys.sorted() == [0, 3, 5])
            #expect(result.pots == [hand.pot] && result.winners == [[5, 3]])
            #expect(result.shares == [shares] && result.awards[0] == 0)
            #expect(hand.stacks.reduce(0, +) == full.reduce(0, +))
        }
    }
}
