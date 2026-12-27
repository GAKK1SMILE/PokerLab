import Testing
import PokerCore
import Content
import Foundation

private typealias Row = [String:Any]
private func number(_ n: Any?) -> Double {
    if let n = n as? NSNumber { return n.doubleValue }
    let a = (n as! String).split(separator:"/").map { Double($0)! }
    return a.count == 2 ? a[0]/a[1] : a[0]
}
private func same(_ x: Double,_ y: Any?) { #expect(abs(x-number(y)) < 1e-8) }
private func cards(_ x:Any?) throws -> [Int] { try Cards.parse((x as! [String]).joined()) }
private func pairs(_ x:Any?) throws -> [Combo] {
    try (x as! [String]).map { name in let a = try Cards.parse(name); return Combo(a[0],a[1]) }
}
@Test func allTenCatalogFixtures() throws {
    let data = try Data(contentsOf:Catalog.dataURL!)
    let root = try JSONSerialization.jsonObject(with:data) as! Row
    let fixtures = root["testFixtures"] as! [Row]
    #expect(fixtures.count == 10)
    for f in fixtures {
        let id = f["id"] as! String
        let i = f["input"] as? Row ?? f, e = f["expected"] as? Row ?? [:]
        let cases = f["cases"] as? [Row] ?? []
        switch id {
        case "river_equity_control","bluff_blocker":
            let board = try cards(i["board"])
            for item in cases {
                let expected = item["expected"] as! Row
                let h = try cards(item["hero"] ?? i["hero"])
                var range: [Combo]
                if id == "river_equity_control" {
                    var list = i["rangeEqualWeight"] as! [String]
                    if let swap = item["replace"] as? [String] { list[list.firstIndex(of:swap[0])!] = swap[1] }
                    range = try pairs(list)
                } else {
                    range = (i["valueClasses"] as! [String]).flatMap { Cards.combos($0) }
                    range += try pairs(i["bluffs"])
                }
                let r = try Odds.calculate(.init(hero:h,board:board,range:range))
                let p = r.price(pot:number(i["potBB"] ?? i["potBeforeBetBB"]),bet:number(item["betBB"] ?? i["betBB"]))
                same(r.counts.win,expected["wins"]); same(r.counts.tie,expected["ties"]); same(r.counts.loss,expected["losses"])
                same(p.ev,expected["callEVBB"])
                #expect((p.action == .call ? "call" : "fold") == expected["action"] as? String)
            }
        case "range_count":
            let names = i["classes"] as! [String], known = try cards(i["known"])
            same(Double(Cards.allPairs.count),e["allBeforeRemoval"])
            #expect(Cards.grid.count == 169 && Set(Cards.grid).count == 169)
            #expect(names.map { Cards.combos($0).count } == e["before"] as! [Int])
            #expect(names.map { Cards.combos($0,excluding:known).count } == e["after"] as! [Int])
            same(Double(Cards.pairs(Cards.remaining(known)).count),e["allAfterRemoval"])
        case "mixture":
            let rows = i["rows"] as! [String:[Double]], actions = i["actions"] as! [String]
            let table = TeachingTable(node:TeachingTable.button.node,actions:actions,rows:rows)
            try table.validate()
            same(table.weight(0),e["raiseWeightWithinRows"])
            same(table.weight(0)+table.weight(1),e["knownComboCount"])
            for (name,freq) in rows {
                let out = try (i["draws"] as! [NSNumber]).map { actions[try Ranges.execute(freq,draw:$0.doubleValue)] }
                #expect(out == e[name] as! [String])
                #expect(table.loss(hand:name,action:0) == nil)
            }
        case "flop_raise":
            let book = MathModel.raise(number(i["potStartBB"]),number(i["heroBetBB"]),number(i["raiseToBB"]))
            same(book.cost,e["callCostBB"]); same(book.final,e["potAfterCallBB"]); same(book.minTo,e["minReraiseToBB"])
        case "two_streets":
            let plan = MathModel.plan(number(i["potBB"]),number(i["stackBB"]),fraction:number(i["riverTargetPotFraction"]))
            same(plan.turn,e["turnBetBB"]); same(plan.riverPot,e["riverPotBB"]); same(plan.behind,e["remainingBB"])
        case "polar":
            let game = Polar(pot:number(i["potBB"]),bet:number(i["betBB"]),value:number(i["valueCombos"]),air:number(i["airCandidates"]))
            same(game.required,e["balancedAirWeight"]); same(game.optimalRate,e["betRateAmongAir"])
            same(game.solution.share,e["airShareOfBets"]); same(game.callRate,e["callFrequency"])
            same(game.solution.attacker,e["attackerGuaranteedEVBB"])
            for dev in f["deviations"] as! [Row] {
                if let fold = dev["opponentFoldRate"] { same(MathModel.bluff(game.pot,game.bet,number(fold)),dev["bluffEVBB"]) }
                else { same(Price(pot:game.pot,bet:game.bet,equity:number(dev["airShareOfBets"])).ev,dev["catchEVBB"]) }
            }
        case "steal":
            for item in cases {
                let p = number(item["potBB"]), b = number(item["riskBB"]), expected = item["expected"] as! Row
                if let f = item["foldRate"] { same(MathModel.bluff(p,b,number(f)),expected["evBB"]) }
                else { same(b/(p+b),expected["breakEvenFold"]) }
            }
        case "side_pots":
            let paid = i["totalInvestedBB"] as! [Double]
            let (pots,refund) = try MathModel.sidePots(paid)
            same(pots[0].amount,e["mainPotBB"]); same(pots[1].amount,e["sidePotBB"])
            #expect(refund == e["refundedBB"] as! [Double])
            #expect(pots[0].eligible.map { ["A","B","C"][$0] } == e["eligibleMain"] as! [String])
            #expect(pots[1].eligible.map { ["A","B","C"][$0] } == e["eligibleSide"] as! [String])
            let conserved = refund.reduce(0.0,+) + pots.map(\.amount).reduce(0.0,+)
            let total = paid.reduce(0.0,+)
            #expect(conserved == total)
        case "geometric":
            let plan = MathModel.geometric(number(i["potBB"]),number(i["effectiveBehindBB"]),streets:i["streets"] as! Int)
            same(plan.fraction,e["potFraction"]); same(plan.final,e["finalPotBB"])
            #expect(plan.bets == e["betsBB"] as! [Double])
        default: Issue.record("缺少基准 \(id)")
        }
    }
}
