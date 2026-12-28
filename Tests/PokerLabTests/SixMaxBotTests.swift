import Testing
import PokerCore

private func openingTurn(_ hole: [Int], seat: Int = 0) -> SixMaxTurn {
    SixMaxTurn(seat: seat, hole: hole, board: [], stacks: [10_000,10_000,10_000,10_000,9950,9900],
               contributions: [0,0,0,0,50,100], folded: Set(0..<seat), pot: 150, cost: 100,
               minRaiseTo: 200, maxRaiseTo: 10_000, available: [.fold,.call,.raise,.allIn], actions: [])
}

private func defendingBB(_ hole: [Int], against open: Int, stack: Int = 10_000) -> SixMaxTurn {
    let moves: [HandAction.Kind] = stack > open ? [.fold,.call,.raise,.allIn] : [.fold,.call,.allIn]
    return SixMaxTurn(seat: 5, hole: hole, board: [], stacks: [10_000,10_000,10_000,10_000-open,9950,stack-100],
                      contributions: [0,0,0,open,50,100], folded: [0,1,2,4], pot: 150 + open,
                      cost: min(stack, open) - 100, minRaiseTo: open * 2 - 100, maxRaiseTo: stack,
                      available: moves, actions: [HandAction("BTN", .raise, String(Double(open)/100))])
}

private func headsUpTurn(_ hole: String, on board: String, facing bet: Int = 0) throws -> SixMaxTurn {
    let cards = try Cards.parse(board)
    let moves: [HandAction.Kind] = bet == 0 ? [.check,.bet,.allIn] : [.fold,.call,.raise,.allIn]
    let action = HandAction("BB", bet == 0 ? .check : .bet, bet == 0 ? "" : String(Double(bet)/100), street: cards.count)
    return SixMaxTurn(seat: 3, hole: try Cards.parse(hole), board: cards,
                      stacks: [10_000,10_000,10_000,9500,9950,9500-bet], contributions: [0,0,0,0,0,bet],
                      folded: [0,1,2,4], pot: 1050 + bet, cost: bet, minRaiseTo: bet + max(100,bet),
                      maxRaiseTo: 9500, available: moves, actions: [action])
}

@Test func sixMaxStylesHaveDistinctOpeningRangesAndAggression() {
    var enters = [SixMaxStyle: Int](), raises = [SixMaxStyle: Int]()
    for style in SixMaxStyle.allCases {
        for (seed, pair) in Cards.allPairs.enumerated() {
            let move = SixMaxBot.choose(openingTurn(pair.cards), style: style, seed: UInt32(seed))
            if move.kind != .fold { enters[style, default: 0] += 1 }
            if move.kind == .raise { raises[style, default: 0] += 1 }
        }
    }
    #expect(SixMaxStyle.allCases.count == 5)
    #expect(Set(SixMaxStyle.allCases.map(\.summary)).count == 5)
    #expect(enters[.tight, default: 0] < enters[.steady, default: 0])
    #expect(enters[.steady, default: 0] < enters[.tricky, default: 0])
    #expect(enters[.tricky, default: 0] < enters[.loose, default: 0])
    #expect(enters[.loose, default: 0] < enters[.caller, default: 0])
    #expect(raises[.loose, default: 0] > 2 * raises[.caller, default: 0])
}

@Test func sixMaxBotsAdjustForPositionPriceAndStack() throws {
    let fringe = try Cards.parse("Kh 9s")
    #expect(SixMaxBot.choose(openingTurn(fringe), style: .steady, seed: 7).kind == .fold)
    #expect(SixMaxBot.choose(openingTurn(fringe, seat: 3), style: .steady, seed: 7).kind != .fold)
    #expect(SixMaxBot.choose(defendingBB(fringe, against: 250), style: .steady, seed: 7).kind != .fold)
    #expect(SixMaxBot.choose(defendingBB(fringe, against: 2000), style: .steady, seed: 7).kind == .fold)
    let short = defendingBB(fringe, against: 2000, stack: 175)
    #expect(SixMaxBot.choose(short, style: .steady, seed: 7) == SixMaxMove(.call))
    let premium = defendingBB(try Cards.parse("Ah Ac"), against: 10_000)
    for style in SixMaxStyle.allCases {
        #expect(SixMaxBot.choose(premium, style: style, seed: 7) == SixMaxMove(.call))
    }
}

@Test func sixMaxBotsRespectSharedBoardsDrawsAndBetSizes() throws {
    let shared = try headsUpTurn("2s 3h", on: "As Ks Qs Js Ts", facing: 1000)
    let nuts = try headsUpTurn("As Ks", on: "Qs Js Ts 4h 8s", facing: 1000)
    let air = try headsUpTurn("2d 3c", on: "Qs Js Ts 4h 8s", facing: 1000)
    for style in SixMaxStyle.allCases {
        #expect(SixMaxBot.choose(shared, style: style, seed: 9) == SixMaxMove(.call))
        #expect(SixMaxBot.choose(nuts, style: style, seed: 9).kind != .fold)
        #expect(SixMaxBot.choose(air, style: style, seed: 9).kind == .fold)
    }
    let draw = try headsUpTurn("As Ks", on: "Qs Js 4c")
    let missed = try headsUpTurn("2d 7h", on: "Qs Js 4c")
    let cheap = try headsUpTurn("Ah 5d", on: "Ks 9h 3s 4c Qd", facing: 100)
    let costly = try headsUpTurn("Ah 5d", on: "Ks 9h 3s 4c Qd", facing: 1000)
    func frequency(_ turn: SixMaxTurn, of kind: HandAction.Kind) -> Int {
        (0..<48).filter { SixMaxBot.choose(turn, style: .loose, seed: UInt32($0)).kind == kind }.count
    }
    #expect(frequency(draw, of: .bet) > frequency(missed, of: .bet))
    #expect(frequency(cheap, of: .fold) < frequency(costly, of: .fold))
}

@Test func sixMaxBotDecisionsAreLegalAndRepeatableAcrossHands() throws {
    var rng = DealRandom(6327)
    for hand in 0..<48 {
        let stacks = hand.isMultiple(of: 2) ? [100,132,270,403,1000,2000] : Array(repeating: 10_000, count: 6)
        var game = try SixMaxHand(stacks: stacks, hero: hand % 6, seed: UInt64(rng.next()))
        while game.result == nil {
            if game.needsDeal { try game.dealNextStreet(); continue }
            let turn = try #require(game.turn)
            let style = SixMaxStyle.allCases[(turn.seat + hand) % 5]
            let seed = rng.next()
            let move = SixMaxBot.choose(turn, style: style, seed: seed)
            #expect(move == SixMaxBot.choose(turn, style: style, seed: seed))
            #expect(turn.available.contains(move.kind))
            #expect((move.to != nil) == move.kind.usesAmount)
            try game.act(move)
            try #require(game.actions.count < 64)
        }
        #expect(game.stacks.reduce(0,+) == stacks.reduce(0,+))
    }
}
