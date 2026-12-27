import Testing
import Content
import Training
import PokerCore

@Test func firstBatchQuestions() throws {
    let c = try Catalog.load()
    for id in c.buildBatches[0].levelIds {
        let s = try Planner.plan([id],catalog:c,mode:.challenge,seed:54321)
        #expect(s.problems.count == 5)
        #expect(Set(s.problems.map(\.scenario)).count == 5)
        #expect(s.problems.filter(\.transfer).count == 2)
        for q in s.problems {
            var d = Draft()
            d.answers = q.solution; d.reason = q.reason
            #expect(q.result(d).both)
            let variant = try Generator.make(c.level(id)!,catalog:c,seed:q.seed,transfer:q.transfer,variant:true)
            #expect(variant.scenario != q.scenario)
        }
    }
}
