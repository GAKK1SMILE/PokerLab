import Testing
import Content
import PokerCore

@Test func loadCatalog() throws {
    let c = try Catalog.load()
    #expect(c.levels.count == 144)
    #expect(c.guides?.count == 144)
    #expect(c.levels.allSatisfy { c.guide(for:$0) != nil })
    #expect(c.concepts.count == 288)
    #expect(c.routes.count == 10)
    #expect(c.buildBatches.count == 8)
    #expect(c.searchConcepts("3bet") == c.searchConcepts("3-bet"))
}

@Test func namesAliasesAndAllStartingHands() throws {
    let c = try Catalog.load()
    for term in ["MDF","GTO","跟注保本权益","3bet","3-bet","4bet","Cbet","A♠ K♥","JTs","72o","66"] {
        #expect(!c.searchLevels(term).isEmpty)
        #expect(!c.searchConcepts(term).isEmpty)
    }
    #expect(c.searchLevels("3bet") == c.searchLevels("3-bet"))
    #expect(Catalog.handName("As Kh") == "AKo")
    #expect(Catalog.handName("10s 9s") == "T9s")
    for hand in Cards.grid { #expect(Catalog.handName(hand) == hand) }
}
