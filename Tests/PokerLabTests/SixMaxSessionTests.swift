import PokerCore
import Testing
@testable import Training

private func checkedSixMaxRecord(_ session: SixMaxSession) throws -> HandHistory {
    let hand = session.hand
    let record = try #require(session.record())
    #expect(record.id == session.record()?.id)
    #expect(record.id == session.id)
    #expect(record.issues.isEmpty)
    #expect(record.position == ActionLedger.seats[hand.hero])
    let hole = try Cards.parse(record.hero)
    let board = try Cards.parse(record.board)
    #expect(hole == hand.visibleHands[hand.hero])
    #expect(board == hand.board)
    #expect(record.startingBB?.count == 6)
    #expect(record.actions == hand.actions)
    let audit = record.audit
    let last = try #require(audit.last)
    #expect(audit.states.count == hand.actions.count + 1)
    #expect(last.finished)
    #expect(last.stacks.map { Int(($0 * 100).rounded()) } == hand.startingStacks)
    #expect(last.paid.map { Int(($0 * 100).rounded()) } == hand.paid)
    #expect(last.folded == hand.folded)
    return record
}

@Test func sixMaxRotationCarriesPlayersAndExcludesRefillsFromNet() throws {
    var session = try SixMaxSession(seed: 90)
    var stacks = Array(repeating: 10_000, count: 6)
    var net = 0
    var ids = Set<String>()
    let profiles = (0..<6).map { session.profile(at: $0) }
    let deltas = [-9_950, 50, -50, 0, 0, 0, 0, 50]
    for i in deltas.indices {
        if i > 0 { try session.next(seed: UInt64(90 + i)) }
        #expect(session.number == i + 1)
        #expect(session.net == net)
        #expect(session.delta == 0)
        let reloaded: Set<Int> = i == 1 ? [5] : []
        #expect(session.reloaded == reloaded)
        #expect(session.hand.startingStacks == stacks)
        #expect(session.hand.hero == (6 - i % 6) % 6)
        for player in 0..<6 {
            let position = (player + 6 - i % 6) % 6
            #expect(session.seat(for: player) == position)
            #expect(session.player(at: position) == player)
            #expect(session.profile(at: position) == profiles[player])
        }
        #expect(session.record() == nil)
        if i == 0 {
            // Fold to a short shove, leaving the human 0.5 BB for the next buy-in.
            try session.act(.init(.raise, to: 9_950))
            #expect(throws: LabError.self) { try session.next(seed: 100) }
            #expect(session.hand.turn?.seat == 1)
            try session.act(.init(.allIn))
            stacks = [50, 20_100, 10_000, 10_000, 9_950, 9_900]
        } else {
            // A walk transfers the small blind, even though the big blind never acts.
            stacks[4] -= 50
            stacks[5] += 50
        }
        for _ in 0..<5 {
            #expect(session.net == net)
            try session.act(.init(.fold))
        }
        net += deltas[i]
        #expect(session.delta == deltas[i])
        #expect(session.net == net)
        #expect(session.hand.stacks == stacks)
        let record = try checkedSixMaxRecord(session)
        #expect(record.opponent.isEmpty)
        #expect(!ids.contains(record.id))
        ids.insert(record.id)
        let oldUTG = stacks.removeFirst()
        stacks.append(oldUTG)
        if i == 0 { stacks[5] = 10_000 }
    }
}

@Test func sixMaxOneBlindIsNotRebought() throws {
    var session = try SixMaxSession(seed: 18)
    try session.act(.init(.raise, to: 9_900))
    try session.act(.init(.allIn))
    for _ in 0..<5 { try session.act(.init(.fold)) }
    try session.next(seed: 19)
    #expect(session.reloaded.isEmpty)
    #expect(session.hand.startingStacks[5] == 100)
    #expect(session.hand.stacks[5] == 0)
    #expect(session.net == -9_900)
    for _ in 0..<5 { try session.act(.init(.fold)) }
    #expect(session.net == -9_850)
    _ = try checkedSixMaxRecord(session)
}

@Test func sixMaxAllInWaitsForTheRiverBeforeSettling() throws {
    var session = try SixMaxSession(seed: 73)
    try session.act(.init(.allIn))
    for _ in 0..<5 { try session.act(.init(.call)) }
    for count in [3, 4, 5] {
        #expect(session.net == 0)
        #expect(session.record() == nil)
        #expect(throws: LabError.self) { try session.next(seed: 74) }
        try session.deal()
        #expect(session.hand.board.count == count)
    }
    let final = session.hand.stacks
    #expect(final.reduce(0, +) == 60_000)
    #expect(session.net == final[0] - 10_000)
    let record = try checkedSixMaxRecord(session)
    #expect(record.opponent.isEmpty)
    try session.next(seed: 74)
    #expect(session.net == final[0] - 10_000)
    for player in 0..<6 {
        let rebought = final[player] == 0 ? 10_000 : final[player]
        #expect(session.hand.startingStacks[session.seat(for: player)] == rebought)
    }
}

@Test func sixMaxOnlyRecordsAnOpponentAtTheHumansHeadsUpShowdown() throws {
    for folded in [false, true] {
        var session = try SixMaxSession(seed: 42)
        if folded { try session.act(.init(.fold)) }
        try session.act(.init(.call))
        for _ in 0..<(folded ? 3 : 4) { try session.act(.init(.fold)) }
        try session.act(.init(.check))
        for bet in [125, 0, 275] {
            try session.deal()
            try session.act(bet == 0 ? .init(.check) : .init(.bet, to: bet))
            try session.act(bet == 0 ? .init(.check) : .init(.call))
        }
        let record = try checkedSixMaxRecord(session)
        let opponent = try Cards.parse(record.opponent)
        if folded { #expect(opponent.isEmpty) }
        else { #expect(opponent == session.hand.visibleHands[5]) }
    }
}

@Test func fullSeedAndAutomaticSettlement() throws {
    let low = try SixMaxSession(seed:7)
    let high = try SixMaxSession(seed:7 + (1 << 56))
    let repeatHigh = try SixMaxSession(seed:7 + (1 << 56))
    #expect(low.hand.visibleHands != high.hand.visibleHands)
    #expect(high.hand.visibleHands == repeatHigh.hand.visibleHands)
    var stacks = [Int](repeating:10_000,count:6)
    stacks[5] = SixMaxHand.stackLimit
    let first = try SixMaxHand(stacks:stacks,hero:5,seed:UInt64.max)
    var game = try SixMaxSession(hand:first,profiles:SixMaxProfile.defaults)
    for _ in 0..<5 { try game.act(.init(.fold)) }
    #expect(game.net == 50)
    try game.next(seed:0)
    #expect(game.hand.hero == 4 && game.banked[0] == 50)
    #expect(game.transferred[4] == 50 && game.net == 50)
    #expect(game.hand.startingStacks[4] == SixMaxHand.stackLimit)
    for _ in 0..<5 { try game.act(.init(.fold)) }
    try game.next(seed:1)
    #expect(game.net == 0 && game.banked[0] == 50)
    #expect(game.transferred.allSatisfy { $0 == 0 })
}
