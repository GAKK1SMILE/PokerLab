import Testing
import PokerCore
import Content
import Training
import Storage

@Test func sixSeatPreflopAndFlopRaise() throws {
    var l = try ActionLedger()
    for seat in ["UTG","HJ","CO"] { try l.apply(HandAction(seat,.fold)) }
    try l.apply(.init("BTN",.raise,"2.5"))
    try l.apply(.init("SB",.fold))
    #expect(l.next == "BB" && l.cost == 1.5)
    try l.apply(.init("BB",.call))
    #expect(l.street == 3 && l.next == "BB" && l.pot == 5.5)
    try l.apply(.init("BB",.check,street:3))
    try l.apply(.init("BTN",.bet,"2",street:3))
    try l.apply(.init("BB",.raise,"8",street:3))
    #expect(l.cost == 6 && l.minRaiseTo == 14 && l.pot == 15.5)
    #expect(!l.closesInvestment)
    try l.apply(.init("BTN",.call,street:3))
    #expect(l.street == 4 && l.pot == 21.5)
    for seat in ["BB","BTN"] { try l.apply(.init(seat,.check,street:4)) }
    try l.apply(.init("BB",.bet,"13",street:5))
    #expect(l.closesInvestment)
    #expect(l.quote?.final == 47.5)
    try l.apply(.init("BTN",.fold,street:5))
    #expect(l.finished && l.pot == 21.5 && l.refunds[5] == 13)
}
@Test func shortAllInDoesNotReopen() throws {
    var l = try ActionLedger(stacks:[100,100,3,100,100,100])
    try l.apply(.init("UTG",.raise,"2.5"))
    try l.apply(.init("HJ",.call))
    try l.apply(.init("CO",.allIn))
    #expect(l.next == "BTN" && l.canRaise)
    for seat in ["BTN","SB","BB"] { try l.apply(.init(seat,.fold)) }
    #expect(!l.canRaise && l.cost == 0.5)
    #expect(throws:LabError.self) { try l.apply(.init("UTG",.raise,"8")) }
    #expect(l.next == "UTG")
    try l.apply(.init("UTG",.call)); try l.apply(.init("HJ",.call))
    #expect(l.street == 3 && l.pot == 10.5 && l.next == "UTG")
}
@Test func handWithUnknownPreservesInput() throws {
    var h = HandHistory()
    h.actions = [.init("UTG",.raise,"?"),.init("HJ",.call)]
    #expect(h.audit.issue?.contains("未知") == true)
    #expect(h.audit.states.count == 1 && h.price == nil)
    h.actions?[0].amount = "2.5"
    #expect(h.audit.issue == nil && h.audit.last?.pot == 6.5)
    h.actions?.append(.init("SB",.check))
    #expect(h.audit.issue?.contains("CO") == true)
    h.actions = [.init("UTG",.fold),.init("HJ",.fold),.init("CO",.fold),.init("BTN",.fold),.init("SB",.allIn)]
    h.position = "BB"
    h.startingBB = ["BB":"30"]
    #expect(h.price?.final == 60 && h.price?.cost == 29)
    h.actions?.append(.init("BB",.call))
    #expect(h.audit.last?.refunds[4] == 70 && h.audit.last?.pot == 60)
    h.hero = "Ks Qd"; h.board = "Ks 3d 7h"
    #expect(!h.issues.isEmpty)
    let c = try Catalog.load()
    var u = Learner(); u.hands[h.id] = h
    let restored = try Archive.preview(Archive(u,catalog:c).data(),catalog:c)
    #expect(restored.learner.hands[h.id] == h)
}
