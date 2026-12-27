import Foundation
import Testing
import PokerCore
import Training
import Content

@Test func chartImportAndMetadata() throws {
    let reference = TeachingTable.button
    let data = try JSONEncoder().encode(reference)
    let imported = try JSONDecoder().decode(TeachingTable.self,from:data)
    try imported.validate(matching:reference.node)
    var node = reference.node
    node.stack = 80
    #expect(throws:LabError.self) { try imported.validate(matching:node) }
    var invalid = reference
    invalid.rows["JTs"] = [0.2,0.3]
    #expect(throws:LabError.self) { try invalid.validate() }
    #expect(imported.rows["82s"] == nil)
    #expect(imported.loss(hand:"JTs",action:1) == nil)
    #expect(try Ranges.execute([0,0.5,0.5],draw:0) == 1)
    #expect(try Ranges.execute([0,0.5,0.5],draw:0.5) == 2)
    #expect(throws:LabError.self) { try Ranges.execute([0.5,0.5],draw:1.0) }
    #expect(Cards.grid[1] == "AKs" && Cards.grid[13] == "AKo" && Cards.grid[168] == "22")
    for pos in ["UTG","HJ","CO","BTN"] { try ChartBook.opening(pos).validate() }
}
@Test func responseTreeIndependently() throws {
    // Pot 20. A stronger hand has 3/4 of the weight, always calls.
    // The weaker hand folds 80%, raises 20%, and hero folds to the raise.
    let tree = try ResponseTree(pot:20,size:10,equity:[0,1],weights:[3,1],calls:[1,0],raises:[0,0.2])
    #expect(tree.check == 5)
    #expect(abs(tree.bet - (-7.5+4-0.5)) < 1e-10)
    #expect(tree.calledEquity == 0)
    #expect(throws:LabError.self) { try ResponseTree(pot:20,size:5,equity:[0.8],weights:[1],calls:[0.9],raises:[0.2]) }
    let unreachable = try ResponseTree(pot:10,size:5,equity:[0.8],weights:[1],calls:[0])
    #expect(unreachable.calledEquity == nil)
}

@Test func halfOpenMixedStrategyEdges() throws {
    #expect(try Ranges.execute([0.5,0.5],draw:0.5.nextDown) == 0)
    #expect(try Ranges.execute([0.5,0.5],draw:0.5) == 1)
    #expect(try Ranges.execute([0.1,0.2,0.7],draw:0.3) == 2)
    #expect(try Ranges.execute([0.1,0.2,0.7],draw:0.3.nextDown) == 1)
}
