import Testing
import Foundation
import PokerCore
import Content
import Training

@Test func nutsDoNotDuplicateWeightedCandidates() throws {
    let c = try Catalog.load()
    for flag in [true,false] {
        let q = try Generator.make(c.level("C102")!,catalog:c,seed:169508885,variant:flag)
        let hands = q.fields.last!.options
        #expect(Set(hands).count == hands.count)
    }
}
@Test func independentGameSolutions() throws {
    let pennies = try ZeroSum([1,-1],[-1,1])
    #expect(pennies.optimum.value == 0)
    #expect(pennies.optimum.x == 0.5)
    #expect(pennies.minimizer == 0.5)
    let shifted = pennies.deviations(0.75,0.25)
    #expect(shifted.ev == -0.25 && shifted.row == 0.75 && shifted.column == 0.25)
    let lower = try ZeroSum([1,-1,-2],[-1,1,-2])
    #expect(lower.optimum.value == -2)
    let repeated = try ZeroSum([1,1],[1,1])
    #expect(repeated.regret(history:[0,1,0]).next == 0.5)
    #expect(repeated.indifferent == .every)
    #expect(try ZeroSum([2,2],[1,1]).indifferent == .none)
    let scarce = Polar(pot:20,bet:20,value:10,air:2)
    #expect(!scarce.feasible)
    #expect(scarce.solution.airRate == 1 && scarce.solution.foldRate == 1)
    #expect(scarce.solution.attacker == 20)
    #expect(scarce.solution.catchEV < 0)
    #expect(abs((MathModel.wilson(4,5)?.lowerBound ?? 0)-0.37553) < 0.0001)
    #expect(MathModel.wilson(0,0) == nil)
}
@Test func payoutsAndReopening() throws {
    let split = try Payout(invested:[5,12,15],scores:[8,8,6],first:1)
    #expect(split.awards == [7,22,3])
    #expect(split.returned == [0,0,3])
    let folded = try Payout(invested:[5,12,12],folded:[1],scores:[8,12,6])
    #expect(folded.awards == [15,0,14])
    #expect(!MathModel.reopened(lastFull:10,matchedAt:15,current:22,acted:true))
    #expect(MathModel.reopened(lastFull:10,matchedAt:15,current:25,acted:true))
    #expect(MathModel.reopened(lastFull:10,matchedAt:0,current:22,acted:false))
    #expect(MathModel.rake(59.95,rate:0.05,cap:3) == 2.99)
}
@Test func blockerChangesCanReverseOrPreserveDecision() throws {
    let c = try Catalog.load(), l = c.level("E305")!
    var reversal = false, same = false
    for seed in 1...40 {
        let a = try Generator.make(l,catalog:c,seed:UInt32(seed))
        let b = try Generator.make(l,catalog:c,seed:UInt32(seed),variant:true)
        #expect(a.hero[1]%13 == b.hero[1]%13 && a.hero[1] != b.hero[1])
        #expect(a.board == b.board && a.lines == b.lines)
        if a.fields.last?.acceptable == b.fields.last?.acceptable { same = true } else { reversal = true }
        if reversal && same { break }
    }
    #expect(reversal && same)
}

@Test func unchangedInputsSurviveCounterfactuals() throws {
    let c = try Catalog.load()
    for id in ["A103","A204","C402","C408","C307","C206","E207","E305","F203"] {
        let l = c.level(id)!
        for seed: UInt32 in 0..<20 {
            let a = try Generator.make(l,catalog:c,seed:seed)
            let b = try Generator.make(l,catalog:c,seed:seed,variant:true)
            switch id {
            case "A103":
                #expect(a.hero == b.hero && a.dead == b.dead)
                #expect(a.board.map { $0%13 } == b.board.map { $0%13 })
                #expect(Set(a.board).subtracting(b.board).count == 1)
            case "A204":
                #expect(a.condition == b.condition && a.hero == b.hero && a.board == b.board)
                #expect(zip(a.rows,b.rows).filter { $0 != $1 }.count == 1)
            case "C402":
                #expect(a.rows == b.rows && a.board == b.board && a.hero == b.hero)
                #expect(a.condition != b.condition)
            case "C408":
                #expect(a.rows == b.rows && a.frames.dropLast() == b.frames.dropLast())
                #expect(a.frames.last?.board.prefix(4) == b.frames.last?.board.prefix(4))
            case "C206","E207": #expect(a.frames == b.frames && a.hero == b.hero)
            case "C307": #expect(a.frames.map(\.board) == b.frames.map(\.board))
            case "E305": #expect(a.lines == b.lines && a.board == b.board)
            case "F203":
                #expect(a.scenario == b.scenario && a.fields == b.fields)
                #expect(a.showdown != b.showdown)
            default: break
            }
        }
    }
}

@Test func fixedAndObservedAreDifferentQuestions() throws {
    let game = Polar(pot:60,bet:30,value:6,air:6,airRate:1,foldRate:0.6)
    #expect(game.bluffEV > 0)
    #expect(FoldStudy(n:5,folds:3,pot:60,bet:30)?.evidence == .insufficient)
    #expect(FoldStudy(n:500,folds:300,pot:60,bet:30)?.evidence == .profitable)
    #expect(game.history(n:50,seed:42)?.folds == game.history(n:50,seed:42)?.folds)
    #expect(game.counter.foldRate == 0)
    #expect(game.counter.attacker < game.attacker)
}
