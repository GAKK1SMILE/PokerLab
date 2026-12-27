import Training
import Testing
import PokerCore

@Test func matrixHoverPinAndRelease() throws {
    var inspector = StartingHandSelection(seed:172)
    let start = inspector.draw
    #expect(start.name == "43s")
    #expect(start.displayCards == (try Cards.parse("4s 3s")))
    inspector.hover("T3s")
    #expect(inspector.hand.name == "T3s" && !inspector.isPinned)
    #expect(inspector.hand.displayCards == (try Cards.parse("Ts 3s")))
    inspector.hover(nil)
    #expect(inspector.hand == start)
    inspector.toggle("T3s")
    inspector.hover("KK")
    inspector.hover(nil)
    #expect(inspector.hand.name == "T3s" && inspector.isPinned)
    inspector.toggle("AKo")
    #expect(inspector.isPinned && inspector.hand.name == "AKo")
    inspector.toggle("AKo")
    #expect(!inspector.isPinned && inspector.hand.name == "AKo")
    inspector.hover("55")
    #expect(inspector.hand.name == "55")
    inspector.hover(nil)
    #expect(inspector.hand == start)
    inspector.hover("43s")
    #expect(inspector.hand == start)
    inspector.hover("unknown")
    #expect(inspector.display == .drawn)
}

@Test func matrixAllClassesAndSuits() throws {
    var inspector = StartingHandSelection(seed:172)
    var seen = Set<Int>()
    for name in Cards.grid {
        inspector.hover(name)
        let preview = inspector.hand
        #expect(preview.name == name)
        let cards = preview.displayCards
        #expect(cards[0]%13 >= cards[1]%13)
        #expect(Cards.handClass(cards[0],cards[1]) == name)
        inspector.toggle(name)
        #expect(inspector.hand == preview && inspector.isPinned)
        let pairs = Cards.combos(name)
        #expect(pairs.count == (name.count == 2 ? 6:name.hasSuffix("s") ? 4:12))
        for combo in pairs {
            inspector.pin(combo)
            inspector.hover("AA")
            #expect(inspector.hand == combo)
            #expect(inspector.hand.name == name)
            #expect(inspector.hand.displayCards[0]%13 >= inspector.hand.displayCards[1]%13)
            seen.insert(inspector.hand.key)
        }
        inspector.toggle(name)
        #expect(!inspector.isPinned)
        inspector.reset()
        #expect(inspector.hand == inspector.draw)
    }
    #expect(seen.count == 1326)
}

@Test func matrixKeepsTheSuitsOfAnExistingDeal() {
    for seed in 0..<128 {
        var inspector = StartingHandSelection(seed:UInt32(seed))
        let actual = inspector.draw
        inspector.hover("KJs")
        inspector.hover(actual.name)
        #expect(inspector.hand == actual)
        inspector.toggle(actual.name)
        inspector.hover(nil)
        #expect(inspector.hand == actual && inspector.isPinned)
        inspector.toggle("invalid")
        #expect(inspector.hand == actual && inspector.isPinned)
        inspector = StartingHandSelection(seed:UInt32(seed+1))
        #expect(inspector.display == .drawn && inspector.hand == inspector.draw)
    }
}
