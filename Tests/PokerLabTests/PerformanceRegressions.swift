import Foundation
import Testing
import PokerCore
import Training
import Storage
import Content

/// The explicit range traverses opponent pairs first. The faster all-hands
/// path traverses unordered sets of unknown cards first. Every field,
/// including the 52 conditional distributions, must agree.
@Test func unionEnumerationMatchesFullRange() throws {
    for seed in [UInt32(451),1109,57432,3270699] {
        for street in [3,4,5] {
            let d = Deal(seed:seed,mode:.any,stage:street)
            var range = d.signature
            range.range = d.legal
            #expect(d.legalCount == d.legal.count)
            let result = try Odds.calculate(d.signature)
            let independent = try Odds.calculate(range)
            #expect(result == independent)
            var polls = 0
            #expect(throws:CancellationError.self) {
                try Odds.calculate(d.signature,cancelled:{ polls += 1; return polls >= 3 })
            }
        }
    }
}

/// Original one-at-a-time rejection sampler, deliberately independent of
/// the batched bit-mask path. Verify weighted and uniform random streams.
@Test func unchangedSimulationStream() throws {
    for seed in [UInt32(0),91,0xffff_ffff] {
        for weighted in [true,false] {
            let hero = try Cards.parse("As Kh")
            let range = [Combo(0,4,1),Combo(18,23,weighted ? 1.25:1),Combo(9,34,weighted ? 3.5:1)]
            let sampled = try Odds.calculate(.init(hero:hero,board:[],range:range,seed:seed,samples:2500))
            var rng = DealRandom(seed), counts = [0.0,0,0], categories = [Double](repeating:0,count:9)
            for _ in 0..<2500 {
                let i = weighted ? rng.weighted(range.map(\.weight)):rng.index(range.count)
                let villain = range[i].cards
                var board = [Int]()
                while board.count < 5 {
                    let card = rng.index(52)
                    if !hero.contains(card) && !villain.contains(card) && !board.contains(card) { board.append(card) }
                }
                let h = try Rank.evaluate(hero+board), v = try Rank.evaluate(villain+board)
                counts[h > v ? 0:h == v ? 1:2] += 1
                categories[h/1_000_000] += 1
            }
            #expect(counts == sampled.counts.values)
            #expect(categories == sampled.categories)
        }
    }
}

@Test func formattingAndSearchRemainStable() async throws {
    let locale = Locale(identifier:"en_US_POSIX")
    for x in [0.0,0.005,2.345,-4.155,10.03,0.1/3,9.999,-0.0001,1.0e-12,12345.67891] {
        for d in 0...6 {
            let raw = String(format:"%.*f",locale:locale,d,abs(x)<1e-8 ? 0:x)
            let expected = raw.contains(".") ? raw.replacingOccurrences(of:"\\.?0+$",with:"",options:.regularExpression) : raw
            #expect(fmt(x,d) == expected)
        }
    }
    let catalog = try Catalog.load()
    await withTaskGroup(of:Bool.self) { group in
        for _ in 0..<8 {
            group.addTask {
                let terms = catalog.searchConcepts("3-Bet").map(\.id)
                let levels = catalog.searchLevels("A103").map(\.id)
                return terms.contains("K068") && levels.first == "A103"
            }
        }
        for await ok in group { #expect(ok) }
    }
    #expect(catalog.searchConcepts("MDF").first?.id == "K165")
    #expect(catalog.searchLevels("JTs").map(\.id) == catalog.searchLevels("Js Ts").map(\.id))
    #expect(catalog.searchConcepts("  ").count == 288)
    #expect(catalog.level("ZZZZ") == nil && catalog.concept("ZZZZ") == nil)
}

@Test @MainActor func metadataChangesPreserveSessions() throws {
    let c = try Catalog.load(), store = try LocalStore(memory:true)
    var user = try store.load(catalog:c)
    try store.save(user)
    let game = try Planner.plan(["A204"],catalog:c,mode:.practice,seed:12)
    try user.add(game)
    try store.save(user)
    user.notes["A204"] = "保留当前局面"
    user.imported = TeachingTable.button
    try store.save(user)
    try store.save(user)
    let withNotes = try store.load(catalog:c)
    #expect(withNotes == user)
    user.sessions[game.id]?.draft.note = "第二次保存"
    try store.save(user)
    let withDraft = try store.load(catalog:c)
    #expect(withDraft == user)
    try store.save(Learner())
    #expect(try store.load(catalog:c) == Learner())
}
