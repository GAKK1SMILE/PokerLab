import Foundation
import Content
import PokerCore

/// Authored, deterministic illustrations used only in the teaching UI. No
/// generated exercise, personal hand or hidden opponent enters an illustration.
public struct LessonDemo: Sendable {
    public struct Step: Sendable {
        public let title: String
        public let note: String
        public let art: Art
        init(_ title: String, _ note: String, _ art: Art) {
            self.title = title; self.note = note; self.art = art
        }
    }

    public struct Measure: Sendable {
        public let label: String, value: Double, display: String
        init(_ label: String,_ value: Double,_ display: String? = nil) {
            self.label = label; self.value = value; self.display = display ?? fmt(value)
        }
    }

    public struct CardsOnTable: Sendable {
        public let hero: [Int], board: [Int], featured: Set<Int>
        public let conceal: Int, legend: String
        init(_ hero:[Int],_ board:[Int],_ featured:[Int],_ legend:String,conceal:Int = 0) {
            self.hero = hero; self.board = board; self.featured = Set(featured)
            self.legend = legend; self.conceal = conceal
        }
        public var dealt: [Int] { hero + board }
    }

    public struct SeatMap: Sendable {
        public let position: String
        public let moves: [String:String]
        public let active: Set<String>
        public let paid: [Double]
        public let pot: Double
        public let street: String
    }

    public struct Matrix: Sendable {
        public let names: [String:Double]
        public let focused: String
        public let label: String
    }

    public struct Tiles: Sendable {
        public let groups: [Measure]
        public let marker: Double?
        public let axis: String
    }

    public enum Art: Sendable {
        case cards(CardsOnTable)
        case outs(straight:[Int], flush:[Int], phase:Int)
        case combos(hands:[Combo],blocked:[Int],focus:String)
        case stacks(columns:[Measure],active:Int,caption:String)
        case seats(SeatMap)
        case range(Matrix)
        case tiles(Tiles)
        case bars(columns:[Measure],focus:Int,limit:Double?,label:String)
        case branches(root:String,leaves:[Measure],selected:Int)
        case threshold(actual:Double, hurdle:Double, label:String, outcome:String)
        case interval(Int,Int,ClosedRange<Double>,Double?)
        case game(top:[Double],bottom:[Double],row:Int,column:Int,note:String)
        case series(values:[Double],count:Int,baseline:Double)
        case split(stage:Int)
    }

    public let id: String
    public let steps: [Step]
    public init?(level:Level) { self.init(levelID:level.template,conceptID:nil) }
    public init?(concept:Concept) { self.init(levelID:concept.levelId,conceptID:concept.id) }
    private init?(levelID:String,conceptID:String?) {
        let source = DemoSource(level:levelID,concept:conceptID ?? "")
        guard let frames = try? source.build(), frames.count >= 2 else { return nil }
        id = conceptID ?? levelID
        steps = frames
    }
}

typealias Beat = LessonDemo.Step
typealias Measure = LessonDemo.Measure
typealias Diagram = LessonDemo.Art

struct DemoSource {
    let level: String
    let concept: String
    func build() throws -> [Beat] {
        if let steps = try handConcept() { return steps }
        if let steps = try specializedConcept() { return steps }
        switch level.first {
        case "A": return try mathematics()
        case "B": return try preflop()
        case "C": return try postflop()
        case "D": return try games()
        case "E": return try evidence()
        case "F": return try complexPots()
        default: throw LabError("未提供独立示例")
        }
    }
    func holding(_ h:String,_ b:String,_ marked:String,_ label:String,hidden:Int = 0) throws -> Diagram {
        let hero = try Cards.parse(h), board = try Cards.parse(b)
        try Cards.validate(hero+board)
        return .cards(.init(hero,board,try Cards.parse(marked),label,conceal:hidden))
    }
    func chips(_ title:String,_ note:String,_ amounts:[(String,Double)],_ i:Int,_ caption:String) -> Beat {
        Beat(title,note,.stacks(columns:amounts.map { Measure($0.0,$0.1,bb($0.1)) },active:i,caption:caption))
    }
    func bars(_ title:String,_ note:String,_ columns:[Measure],_ selected:Int,_ caption:String = "", limit:Double? = nil) -> Beat {
        Beat(title,note,.bars(columns:columns,focus:selected,limit:limit,label:caption))
    }
    func units(_ title:String,_ note:String,_ labels:[(String,Double)],_ axis:String, marker:Double? = nil) -> Beat {
        let values = labels.map { Measure($0.0,$0.1) }
        return Beat(title,note,.tiles(.init(groups:values,marker:marker,axis:axis)))
    }
    func branches(_ title:String,_ note:String,_ root:String,_ entries:[Measure],_ selected:Int) -> Beat {
        Beat(title,note,.branches(root:root,leaves:entries,selected:selected))
    }
    func decision(_ title:String,_ note:String,_ actual:Double,_ hurdle:Double,_ label:String,_ outcome:String) -> Beat {
        Beat(title,note,.threshold(actual:actual,hurdle:hurdle,label:label,outcome:outcome))
    }
    func pay(_ name:String,_ value:Double) -> Measure { Measure(name,value,signed(value)) }
    func percent(_ name:String,_ value:Double) -> Measure { Measure(name,value,pct(value)) }
}
