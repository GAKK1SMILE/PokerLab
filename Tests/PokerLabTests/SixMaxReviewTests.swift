import Foundation
import Testing
import PokerCore
import Training

@Suite struct SixMaxReviewTests {
    let starting = [Int](repeating:10_000,count:6)
    func folds(_ seats: [String]) -> [HandAction] { seats.map { HandAction($0,.fold) } }

    func open(_ hand:String,_ action:HandAction) throws -> SixMaxReviewInput {
        let rest = action.kind == .fold ? ["HJ","CO","BTN","SB"] : ["HJ","CO","BTN","SB","BB"]
        return try SixMaxReviewInput(hero:0,hole:Cards.parse(hand),board:[],startingStacks:starting,
                                     actions:[action]+folds(rest))
    }

    func river(_ hand:String,_ board:String,final:HandAction.Kind = .call) throws -> SixMaxReviewInput {
        var line = folds(["UTG","HJ","CO"])
        line += [HandAction("BTN",.raise,"2.5"), HandAction("SB",.fold), HandAction("BB",.call)]
        for street in [3,4] {
            line += ["BB","BTN"].map { HandAction($0,.check,street:street) }
        }
        line += [HandAction("BB",.allIn,street:5),HandAction("BTN",final,street:5)]
        return try SixMaxReviewInput(hero:3,hole:Cards.parse(hand),board:Cards.parse(board),
                                     startingStacks:starting,actions:line)
    }

    @Test func onlyFinishedHandsHaveFeedback() throws {
        let session = try SixMaxSession(seed:99)
        #expect(throws:LabError.self) { try session.reviewInput() }
        #expect(throws:LabError.self) {
            try SixMaxReviewInput(hero:3,hole:[0,1],board:[],startingStacks:starting,actions:[])
        }
        #expect(throws:LabError.self) {
            try SixMaxReviewInput(hero:7,hole:[0,1],board:[],startingStacks:starting,actions:[])
        }
    }

    @Test func walkIsNotRatedAsAMistake() async throws {
        let input = try SixMaxReviewInput(hero:5,hole:[0,1],board:[],startingStacks:starting,
                                          actions:folds(["UTG","HJ","CO","BTN","SB"]))
        let report = try await SixMaxReport.analyze(input)
        #expect(report.walk)
        #expect(report.decisions.isEmpty)
        #expect(report.focus == nil)
        #expect(report.overview.contains("大盲"))
    }

    @Test func evaluatesRepeatedDecisionsAtTheirOriginalPrice() throws {
        var game = try SixMaxSession(seed:909)
        try game.act(.init(.raise,to:300))
        for kind in [HandAction.Kind.fold,.call,.call,.fold,.call] { try game.act(.init(kind)) }
        try game.deal()
        try game.act(.init(.check))
        try game.act(.init(.bet,to:625))
        try game.act(.init(.raise,to:1500))
        try game.act(.init(.fold))
        try game.act(.init(.call))
        try game.act(.init(.fold))
        try game.deal()
        try game.act(.init(.bet,to:500))
        try game.act(.init(.fold))
        let input = try game.reviewInput()
        #expect(input.decisions.map(\.index) == [0,7,11])
        let bet = input.decisions[1], second = input.decisions[2]
        #expect(bet.turn.pot == 1250 && bet.turn.cost == 0)
        #expect(bet.risk(bet.move) == 625)
        #expect(!bet.candidates.contains(.init(.fold)))
        #expect(second.turn.pot == 4875 && second.turn.cost == 875)
        #expect(second.turn.stacks[0] == 9075)
        #expect(second.eligibleAfterCall == 5750)
        #expect(second.rivals.count == 2)
        #expect(!second.closingCall)
        #expect(second.aggressor == 2)
        #expect(second.price == 8.75/57.5)
        #expect(second.turn.board == Array(game.hand.board.prefix(3)))
        #expect(second.turn.actions.count == second.index)
    }

    @Test func preflopAdviceUsesPositionAndOnlyLegalAlternatives() async throws {
        let aces = try open("As Ac",.init("UTG",.fold))
        let weak = try open("7s 2c",.init("UTG",.raise,"100"))
        let premium = try await SixMaxReport.analyze(aces,samples:12)
        let loose = try await SixMaxReport.analyze(weak,samples:12)
        #expect(premium.decisions.first?.grade == .adjust)
        #expect(premium.decisions.first?.preferred == .init(.raise,to:250))
        #expect(loose.decisions.first?.grade == .adjust)
        #expect(loose.decisions.first?.preferred == .init(.fold))
        #expect(loose.decisions.first?.spot.move == .init(.allIn))
        let fold = try open("7s 2c",.init("UTG",.fold))
        let safe = try await SixMaxReport.analyze(fold,samples:12)
        #expect(safe.decisions.first?.grade == .reasonable)
        #expect(safe.decisions.first?.preferred == .init(.fold))
    }

    @Test func shortStackExcludesUnwinnableSideMoney() throws {
        var stacks = starting
        stacks[5] = 1000
        let actions = folds(["UTG","HJ","CO"]) + [HandAction("BTN",.raise,"15"),HandAction("SB",.fold),HandAction("BB",.call)]
        let input = try SixMaxReviewInput(hero:5,hole:[1,5],board:[],startingStacks:stacks,actions:actions)
        let spot = try #require(input.decisions.first)
        #expect(spot.eligibleAfterCall == 2050)
        #expect(spot.price == 9/20.5)
        #expect(spot.closingCall)
        #expect(spot.label(spot.move) == "全下跟注 9 BB")
        #expect(spot.candidates == [.init(.fold),.init(.call)])
    }

    @Test func noReraiseWhenActionNotReopened() throws {
        var stacks = starting
        stacks[2] = 300
        let actions = [HandAction("UTG",.raise,"2.5"),HandAction("HJ",.call),HandAction("CO",.allIn)] +
            folds(["BTN","SB","BB","UTG","HJ"])
        let input = try SixMaxReviewInput(hero:0,hole:[1,5],board:[],startingStacks:stacks,actions:actions)
        let second = try #require(input.decisions.last)
        #expect(second.turn.cost == 50 && !second.canReopen && !second.closingCall)
        #expect(second.candidates == [.init(.fold),.init(.call)])
    }

    @Test func noHindsightOrRecordingIdentifiersInEarlierEstimates() throws {
        let one = try river("2c 3d","Ks Js 8s 2s 6s")
        let other = try river("2c 3d","Ks Js 8s Ah 2h",final:.fold)
        for i in [0,1] {
            let a = one.decisions[i], b = other.decisions[i]
            #expect(a.turn.actions == b.turn.actions)
            #expect(a.turn.board == b.turn.board)
            #expect(try a.estimate(samples:12) == b.estimate(samples:12))
        }
        #expect(one.decisions.map(\.street) == [0,3,4,5])
        #expect(one.decisions[3].riverStrength == .playsBoard)
    }

    @Test func lockedBoardUsesSplitEquityAndRecognizesFoldingAsAnError() throws {
        let input = try river("2h 3h","As Ks Qs Js Ts",final:.fold)
        let final = try #require(input.decisions.last)
        #expect(final.riverStrength == .boardLocked)
        let estimate = try final.estimate(samples:2)
        #expect(estimate.exactClosingEquity)
        #expect(estimate.closingEquity == 0.5)
        let call = try #require(estimate.alternatives.first { $0.move.kind == .call })
        #expect(call.value == 2.75)
        #expect(estimate.alternatives.first?.value == 0)
    }

    @Test func straightAndFlushCandidatesCountOnlyOnce() throws {
        let combo = try river("As Ks","Qs Js 4c 7h Tc")
        let draw = try combo.decisions[1].drawCards()
        #expect(draw.straight.count == 4 && draw.flush.count == 9)
        #expect(draw.straight.union(draw.flush).count == 12)
        #expect(combo.decisions[3].riverStrength == .unbeatable)
        let board = try river("2c 3d","As Ks Qs Js 7h")
        let shared = try board.decisions[2].drawCards()
        #expect(shared.flush.isEmpty && shared.straight.isEmpty)
    }

    @Test func savedHandsRecreateThePublicSituationWithoutReadingOtherCards() throws {
        var game = try SixMaxSession(seed:54)
        try game.act(.init(.raise,to:300))
        for _ in 0..<5 { try game.act(.init(.fold)) }
        let source = try game.reviewInput()
        let record = try #require(game.record())
        var saved = try JSONDecoder().decode(HandHistory.self,from:JSONEncoder().encode(record))
        #expect(saved.hasSixMaxSource)
        saved.opponent = "As Ad"
        saved.notes = "手动写入的结果"
        saved.history = "与局面无关"
        let restored = try saved.reviewInput()
        #expect(try restored.decisions[0].estimate(samples:12) == source.decisions[0].estimate(samples:12))
        var legacy = record
        legacy.fromSixMax = nil
        let old = try JSONDecoder().decode(HandHistory.self,from:JSONEncoder().encode(legacy))
        #expect(old.hasSixMaxSource && !HandHistory().hasSixMaxSource)
    }

    @Test func shortRaiseChangesTheNextDecisionButNeverOffersAnIllegalSize() throws {
        var stacks = starting
        stacks[0] = 175
        let input = try SixMaxReviewInput(hero:0,hole:[3,14],board:[],startingStacks:stacks,
           actions:[HandAction("UTG",.allIn)] + folds(["HJ","CO","BTN","SB","BB"]))
        let spot = try #require(input.decisions.first)
        #expect(spot.openingBand == nil)
        #expect(spot.candidates == [.init(.fold),.init(.call),.init(.allIn)])
        #expect(spot.risk(.init(.allIn)) == 175)
    }

    @Test func simulatedAggressionTracksDirectWinsAndDoesNotForceFutureInvestments() throws {
        let input = try open("8d 6c",.init("UTG",.raise,"2.61"))
        let spot = input.decisions[0]
        let result = try spot.estimate(samples:64)
        #expect(result.alternatives.map(\.move).filter { $0 == spot.move }.count == 1)
        #expect((0...1).contains(result.showdownShare))
        for item in result.alternatives {
            #expect(item.value >= -Double(spot.risk(item.move))/100 - 1e-8)
            #expect(item.margin >= 0 && item.margin.isFinite)
            #expect((item.foldThrough != nil) == spot.aggressive(item.move))
            if let rate = item.foldThrough { #expect((0...1).contains(rate)) }
            if item.move == spot.move { #expect(item.difference == 0 && item.margin == 0) }
            if item.move.kind == .fold { #expect(item.value == 0) }
        }
    }

    @Test func estimatesUseOnlyCurrentPublicHistoryEvenWhenLaterActionChanges() throws {
        let a = try open("Ad Js",.init("UTG",.raise,"2.50"))
        let b = try open("Ad Js",.init("UTG",.fold))
        let first = try a.decisions[0].estimate(samples:18)
        let second = try b.decisions[0].estimate(samples:18)
        for left in first.alternatives {
            let right = try #require(second.alternatives.first { $0.move == left.move })
            #expect(left.value == right.value && left.foldThrough == right.foldThrough)
        }
        #expect(first.showdownShare == second.showdownShare)
    }

    @Test func cancelledReviewDoesNotReturnStaleResults() async throws {
        let input = try river("2c 3d","Ks Js 8s 2s 6s")
        let task = Task { try await SixMaxReport.analyze(input) }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("已取消的报告仍然返回结果")
        } catch is CancellationError {}
    }

    @Test func warmAndColdComparisonsAgreeForPresetsCustomSizesAndShoves() throws {
        let source = try open("Ks 9d",.init("UTG",.raise,"2.79"))
        let spot = try #require(source.decisions.first)
        let pending = try SixMaxSpot.pending(spot.turn,startingStacks:starting)
        let prepared = try pending.prepare(samples:24,warmPresets:true)
        for move in [SixMaxMove(.fold),.init(.call),.init(.raise,to:300),.init(.raise,to:279),.init(.allIn)] {
            let chosen = try pending.choosing(move)
            let instant = try SixMaxComment(instant:chosen)
            #expect(instant.grade == .initial)
            #expect(instant.outlook == nil)
            #expect(!instant.advice.isEmpty)
            #expect(try prepared.outlook(for:move) == chosen.estimate(samples:24))
        }
        #expect(throws:LabError.self) { try prepared.outlook(for:.init(.check)) }
        #expect(throws:LabError.self) { try prepared.outlook(for:.init(.raise,to:199)) }
    }

    @Test func cachedRangeWeightsNeverDependOnTheLaterBoardOrActionOrder() throws {
        let first = try river("2c 3d","Ks Js 8s 2s 6s")
        let second = try river("2c 3d","Ks Js 8s Ah 2h",final:.fold)
        let cache = SixMaxRangeCache()
        // Start with a later decision, then jump back and compare divergent
        // runouts. No public card from the first river may leak to the second.
        for spot in [first.decisions[3],first.decisions[1],second.decisions[3]] {
            let pending = try SixMaxSpot.pending(spot.turn,startingStacks:starting)
            let forecast = try pending.prepare(samples:6,cache:cache,warmPresets:true)
            #expect(try forecast.outlook(for:spot.move) == spot.estimate(samples:6))
        }
    }

    @Test func oneActionCannotRevealFuturePublicCardsOrAProvisionalEV() throws {
        let hand = try river("2c 3d","Ks Js 8s Ah 2h")
        let initial = try hand.decisions.map(SixMaxComment.init(instant:))
        let summary = SixMaxReport(decisions:initial)
        #expect(!summary.complete)
        #expect(summary.decisions[1].spot.turn.board.count == 3)
        #expect(summary.decisions[1].spot.turn.actions.last?.position == "BB")
        #expect(summary.decisions.allSatisfy { $0.outlook == nil && $0.grade == .initial })
    }
}
