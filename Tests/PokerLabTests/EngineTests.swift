import Foundation
import Testing
import PokerCore
import Content

// Intentionally independent of bit masks and of Rank.bestFive.
private func referenceFive(_ h: [Int]) -> Int {
    var counts = [Int](repeating:0,count:13)
    for card in h { counts[card%13] += 1 }
    let flush = h.allSatisfy { $0/13 == h[0]/13 }
    let order = counts.indices.filter { counts[$0] > 0 }.sorted { (counts[$0],$0) > (counts[$1],$1) }
    let wheel = order == [12,3,2,1,0]
    let straight = order.count == 5 && (wheel || order[0]-order[4] == 4)
    let d = counts[order[0]], s = counts[order[1]]
    let category: Int
    if flush && straight { category = 8 }
    else if d == 4 { category = 7 }
    else if d == 3 && s == 2 { category = 6 }
    else if flush { category = 5 }
    else if straight { category = 4 }
    else if d == 3 { category = 3 }
    else if d == 2 && s == 2 { category = 2 }
    else if d == 2 { category = 1 }
    else { category = 0 }
    let rest = straight ? (wheel ? 3 : order[0]) : order.reduce(0) { $0*13+$1 }
    return category*1_000_000+rest
}
@Test func rankVersusAll21FiveCardHands() throws {
    var r = DealRandom(0x37892)
    let ids = Cards.selections(Array(0..<7),5)
    #if DEBUG
    let count = 2000
    #else
    let count = 100000
    #endif
    for _ in 0..<count {
        let cards = r.sample(Cards.deck,7)
        let expected = ids.map { group in referenceFive(group.map { cards[$0] }) }.max()!
        let actual = try Rank.evaluate(cards)
        if actual != expected {
            Issue.record("牌力不符 \(cards) \(actual) \(expected)")
            break
        }
        if try Rank.evaluate(cards.map { ($0+13)%52 }) != actual { Issue.record("花色置换改变牌力"); break }
    }
}
@Test func rankAndOddsBounds() throws {
    let five = try Rank.evaluate(Cards.parse("As 2c 3d 4s 5c Jd Td"))
    let six = try Rank.evaluate(Cards.parse("As 2c 3d 4s 5c 6d Td"))
    #expect(five == 4_000_003 && six == 4_000_004)
    let full = try Rank.evaluate(Cards.parse("As Ac Ah Kd Kh Ks 2c"))
    #expect(full == 6_000_000+13*12+11)
    let o = try Odds.calculate(.init(hero:[34,42],board:[8,9,10,11,12]))
    #expect(o.counts.values == [0,990,0])
    #expect(o.equity == 0.5)
    #expect(o.price(pot:40,bet:33).ev == 20)
    #expect(throws:LabError.self) { try Rank.evaluate([1,1,5,7,9]) }
    #expect(throws:LabError.self) { try Odds.calculate(.init(hero:[1,2],board:[5,6,7],range:[Combo(4,5)])) }
    #expect(throws:LabError.self) { try Combo.validate([Combo(1,2),Combo(2,1)]) }
    #expect(throws:LabError.self) { try Deal().changing(.amounts(-5,6)) }
    #expect(throws:LabError.self) { try Ranges.update([Combo(2,3)],blocking:[],frequencies:[0]) }
    #expect(throws:CancellationError.self) { try Odds.calculate(.init(hero:[0,1],board:[]),cancelled:{true}) }
    let outs = try Rank.outs(Cards.parse("8s 7s 6s 5s Kd"))
    #expect(outs.straight.count == 8)
    #expect(outs.flush.count == 9)
    #expect(outs.straight.union(outs.flush).count == 15)
    #expect(abs(1-Double(Cards.choose(48,3))/Double(Cards.choose(50,3))-0.11755102) < 1e-7)
}
@Test func pricesAndTieShares() {
    for (b,ev) in [(20.0,4.0),(40,-4),(30,0)] {
        let price = Price(pot:40,bet:b,equity:0.3)
        #expect(abs(price.ev-ev) < 1e-10)
    }
    #expect(Price(pot:40,bet:30,equity:0.30).action == .equal)
    #expect(Price(pot:40,bet:30,equity:0.30,margin:0.01,exact:false).action == .uncertain)
    for (q,ev) in [(0.30,10.0),(0.2,-10),(0.25,0),(0.2+0.1/2,0)] {
        let price = Price(pot:100,bet:50,equity:q)
        #expect(price.threshold == 0.25)
        #expect(abs(price.ev-ev) < 1e-10)
    }
    #expect(abs(MathModel.bluff(60,30,1.0/3)) < 1e-10)
}
@Test func prototypeSameSeedAndConditionalRunouts() throws {
    // Independent snapshot from verify.cjs seed 3270699 and draws=1280000, win/tie/loss before normalization.
    let results: [[Double]] = [
        [544667,58952,676381],[738606,31507,300077],[30177,2724,12639],[942,41,7],
        [579425,44598,655977],[15986,0,844],[646,0,14],[14,0,0],
        [685945,16781,1009578],[86,0,904],[2,0,42],[0,0,1]
    ]
    for (mi,m) in Opponent.allCases.enumerated() {
        for (i,n) in Cards.stages.enumerated() {
            let d = Deal(seed:3270699,mode:m,stage:n)
            let r = try Odds.calculate(d.signature)
            #expect(r.exact == (n > 0 || m == .known))
            #expect(r.counts.values == results[4*mi+i])
            #expect(r.categories.reduce(0,+) == Double(r.trials))
            #expect(r.trials == (n == 0 ? m == .known ? 1_712_304 : 1_280_000 : r.opponents * [3:990,4:44,5:1][n]!))
            if !r.exact { #expect(r.margin > 0 && r.margin < 0.003) }
            if n == 3 || n == 4 {
                var weighted = 0.0
                #expect(r.nextTotal == Double(5-n)*Double(r.trials))
                for (c,x) in r.next.enumerated() where x.total > 0 {
                    let sub = try Odds.calculate(d.changing(.next(c)).signature)
                    #expect(sub.counts == x)
                    weighted += x.total*sub.equity/r.nextTotal
                }
                #expect(abs(r.equity-weighted) < 1e-10)
            }
            let priceChange = try d.changing(.prices)
            #expect(priceChange.signature == d.signature)
            #expect(try Deal.restore(priceChange.copyCode()) == priceChange)
        }
    }
}
@Test func weightedConditioning() throws {
    let range = [Combo(10,20,3),Combo(11,20,1),Combo(21,22,0.25)]
    let state = OddsInput(hero:[1,2],board:[3,4,5],range:range)
    let r = try Odds.calculate(state)
    #expect(r.next[10].total < r.next[11].total)
    var avg = 0.0
    for (card,x) in r.next.enumerated() where x.total > 0 {
        var sub = state; sub.board.append(card)
        let counts = try Odds.calculate(sub).counts
        #expect(counts == x)
        avg += x.equity*x.total/r.nextTotal
    }
    #expect(abs(r.equity-avg) < 1e-10)
}
@Test func shuffleDistributionAndConditionalChanges() throws {
    var stages = [Int:Int](), pocket = 0, unique = Set<Int>()
    var restored = false
    #if DEBUG
    let runs = 400
    #else
    let runs = 3200
    #endif
    for i in 0..<runs {
        let mode = Opponent.allCases[i%3]
        let d = Deal(seed:UInt32(i),mode:mode)
        #expect(d == Deal(seed:UInt32(i),mode:mode))
        stages[d.board.count,default:0] += 1
        if d.hero[0]%13 == d.hero[1]%13 { pocket += 1 }
        unique.insert(Combo(d.hero[0],d.hero[1]).key)
        let end = try d.changing(.stage(5)), reroll = try end.changing(.river)
        #expect(reroll.hero == d.hero && reroll.board.prefix(4) == end.board.prefix(4))
        #expect(reroll.board.last != end.board.last && reroll.base == end.base)
        if mode == .range && reroll.legal.contains(where:{ !end.legal.contains($0) }) { restored = true }
        if i%10 == 0 {
            let hand = try d.changing(.hero)
            #expect(hand.board == d.board)
            let showdown = try hand.showdown(seed:UInt32(i))
            #expect(Set(showdown.board+showdown.opponent+hand.hero).count == 9)
            if mode == .known { #expect(showdown.opponent == hand.known) }
        }
    }
    #expect(stages.count == 4 && stages.values.allSatisfy { abs(Double($0)/Double(runs)-0.25) < 0.07 })
    #expect(abs(Double(pocket)/Double(runs)-1.0/17) < 0.033)
    #expect(unique.count > runs/3)
    #expect(restored)
}

@Test func defaultSimulationUses1280000DrawsAndLegacyDealReplays() throws {
    for mode in [Opponent.any,Opponent.range] {
        let d = Deal(seed:3270699,mode:mode,stage:0)
        #expect(d.samples == 1_280_000)
        #expect(d.signature.samples == 1_280_000)
        #expect(try d.changing(.prices).signature == d.signature)
        #expect(try d.changing(.stage(3)).changing(.stage(0)).samples == 1_280_000)
        let oldData = try JSONEncoder().encode(d)
        var old = try JSONSerialization.jsonObject(with:oldData) as! [String:Any]
        old["samples"] = 160_000
        old["version"] = 1
        let code = "PL1."+(try JSONSerialization.data(withJSONObject:old)).base64EncodedString()
        let restored = try Deal.restore(code)
        #expect(restored.samples == 160_000 && restored.version == 1)
        let oldCounts = try Odds.calculate(restored.signature).counts.values
        #expect(oldCounts == (mode == .any ? [68298,7435,84267] : [72417,5584,81999]))
    }
    #expect(OddsInput(hero:[0,1],board:[]).samples == 1_280_000)
}
