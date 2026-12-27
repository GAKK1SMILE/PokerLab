import Testing
import PokerCore
import Content
import Training
import Storage
import Foundation

private let project = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

@Test func courseAdditionAndRangeExample() throws {
    let samples = project.appendingPathComponent("docs/examples")
    let addition = try Data(contentsOf:samples.appendingPathComponent("level.json"))
    let l = try JSONDecoder().decode(Level.self,from:addition)
    let c = try Catalog.load()
    let example = try Generator.make(l,catalog:c,seed:77)
    let same = try Generator.make(c.level("A202")!,catalog:c,seed:77)
    #expect(example.levelID == "A209" && example.fields == same.fields)
    #expect(c.guide(for:l)?.intuition == c.guide(for:c.level("A202")!)?.intuition)
    let data = try Data(contentsOf:samples.appendingPathComponent("range.json"))
    let table = try JSONDecoder().decode(TeachingTable.self,from:data)
    try table.validate(matching:TeachingTable.button.node)
    #expect(table.weight(0) == 9)
    #expect(table.loss(hand:"AA",action:0) == nil)
}

@Test func checkRestoredArchiveBeforeCommit() throws {
    let c = try Catalog.load()
    var user = Learner()
    var session = try Planner.plan(["A204"],catalog:c,mode:.practice,seed:811)
    session.draft.answers = session.current.solution
    session.draft.reason = session.current.reason
    try user.add(session)
    try user.submit(session.id,expected:session.submissionID,catalog:c)
    let file = try Archive(user,catalog:c).data()
    let text = String(decoding:file,as:UTF8.self)
    let corrupt = text.replacingOccurrences(of:"\"index\":0",with:"\"index\":100000")
    #expect(corrupt != text)
    #expect(throws:(any Error).self) { try Archive.preview(Data(corrupt.utf8),catalog:c) }
    let migrated = try Archive.preview(file,catalog:c)
    #expect(migrated.learner.attempts == user.attempts)
}

@Test func sameDecisionAsDisplayedInCalculationPanel() throws {
    let s = Deal(seed:1434985350)
    #expect(s.pot == 10 && s.bet == 22)
    let o = try Odds.calculate(s.signature)
    #expect(o.counts.values == [496,1,493])
    let p = o.price(pot:s.pot,bet:s.bet)
    #expect(p.final == 54)
    #expect(pct(o.equity) == "50.15%")
    #expect(pct(p.threshold) == "40.74%")
    #expect(signed(p.ev) == "+5.08 BB")
    #expect(p.breakBet == nil)
}
