import Testing
import PokerCore
import Training
import Content

@Test func lessonDemoCoverage() throws {
    let catalog = try Catalog.load()
    let levels = catalog.levels.map { ($0.id,LessonDemo(level:$0)) }
    let concepts = catalog.concepts.map { ($0.id,LessonDemo(concept:$0)) }
    #expect(levels.count == 144)
    #expect(concepts.count == 288)
    var seen = Set<String>(), steps = 0
    for (id,demo) in levels+concepts {
        guard let demo else { Issue.record("缺少图解 \(id)"); continue }
        #expect((2...12).contains(demo.steps.count), "过长或过短的演示 \(id)")
        steps += demo.steps.count
        for step in demo.steps {
            #expect(!step.title.isEmpty && !step.note.isEmpty, "缺少分步说明 \(id)")
            switch step.art {
            case .cards(let cards):
                seen.insert("cards")
                try Cards.validate(cards.dealt)
                #expect([0,2].contains(cards.hero.count))
                #expect([0,3,4,5].contains(cards.board.count))
                #expect(cards.featured.isSubset(of:Set(cards.dealt)), "错误高亮 \(id)")
                #expect((0...cards.dealt.count).contains(cards.conceal))
            case .combos(let hands,let gone,_):
                seen.insert("combos")
                try Combo.validate(hands)
                try Cards.validate(gone)
                #expect((1...12).contains(hands.count))
            case .outs(let s,let f,let phase):
                seen.insert("outs")
                try Cards.validate(s)
                try Cards.validate(f)
                #expect(!(s+f).isEmpty && (0...2).contains(phase))
            case .seats(let table):
                seen.insert("seats")
                #expect(ActionLedger.seats.contains(table.position))
                #expect(table.active.isSubset(of:Set(ActionLedger.seats)))
                #expect(table.paid.count == 6)
                #expect(abs(table.pot-table.paid.reduce(0,+)) < 1e-9)
            case .range(let table):
                seen.insert("range")
                #expect(Cards.grid.contains(table.focused))
                #expect(table.names.allSatisfy { Cards.grid.contains($0.key) && (0...1).contains($0.value) })
            case .stacks(let columns,let active,_):
                seen.insert("stacks")
                #expect(columns.indices.contains(active))
                #expect(columns.allSatisfy { $0.value >= 0 && $0.value.isFinite })
            case .tiles(let tiles):
                seen.insert("tiles")
                #expect((2...3).contains(tiles.groups.count))
                #expect(tiles.groups.map(\.value).reduce(0,+) > 0)
                #expect(tiles.groups.allSatisfy { $0.value >= 0 && $0.value.isFinite })
                if let x = tiles.marker { #expect((0..<1).contains(x)) }
            case .bars(let columns,let active,_,_):
                seen.insert("bars")
                #expect(active == -1 || columns.indices.contains(active))
                #expect(columns.allSatisfy { $0.value.isFinite && !$0.label.isEmpty })
            case .threshold(let x,let y,_,_):
                seen.insert("threshold")
                #expect((0...1).contains(x) && (0...1).contains(y))
            case .interval(let k,let n,let bounds,_):
                seen.insert("interval")
                #expect(bounds == MathModel.wilson(k,n))
            case .branches(_,let children,let active):
                seen.insert("branches")
                #expect((2...3).contains(children.count))
                #expect(active == -1 || children.indices.contains(active))
            case .game(let a,let b,let i,let j,_):
                seen.insert("game")
                #expect(a.count == 2 && b.count == 2)
                #expect((-1...1).contains(i) && (-1...1).contains(j))
            case .series(let series,let n,let v):
                seen.insert("series")
                #expect((1...series.count).contains(n) && v.isFinite)
                #expect(series.allSatisfy { $0.isFinite })
            case .split(let i):
                seen.insert("split")
                #expect((0...3).contains(i))
            }
        }
    }
    #expect(seen.count == 14)
    print("LESSON CHECK",levels.count,concepts.count,steps,seen.count)
}

@Test func lessonDemoDealsAndBlocking() throws {
    let catalog = try Catalog.load()
    for (index,id) in ["K002","K003","K004","K005","K006","K007","K008","K009","K010"].enumerated() {
        let term = try #require(catalog.concept(id))
        let demo = try #require(LessonDemo(concept:term))
        guard case .cards(let final) = demo.steps.last?.art else { Issue.record("缺少最终牌型"); continue }
        let score = try Rank.evaluate(final.dealt)
        #expect(score/1_000_000 == index)
        #expect(final.featured.count == 5)
        #expect(try Rank.evaluate(Array(final.featured)) == score)
    }
    let level = try #require(catalog.level("A103"))
    let union = try #require(LessonDemo(level:level))
    guard case .outs(let s,let f,2) = union.steps.last?.art else { Issue.record("缺少合并补牌"); return }
    #expect(s.count == 8 && f.count == 9)
    #expect(Set(s).intersection(f) == Set(try Cards.parse("4s 9s")))
    #expect(Set(s+f).count == 15)
    let example = try #require(catalog.level("E305"))
    let blocking = try #require(LessonDemo(level:example))
    let counts = blocking.steps.compactMap { step -> Int? in
        guard case .combos(let combos,let dead,_) = step.art else { return nil }
        return combos.filter { !$0.conflicts(dead) }.count
    }
    #expect(counts == [3,1])
    #expect(blocking.steps[1].note.contains("+10 BB"))
    #expect(blocking.steps[3].note.contains("-12.86 BB"))
}

@Test func lessonDemoLedgerAndEvidence() throws {
    let catalog = try Catalog.load()
    let expected = ["B303":17.5,"B308":201.0,"C207":27.5,"C408":37.5,"F108":10.5]
    for (id,pot) in expected {
        let level = try #require(catalog.level(id))
        let demo = try #require(LessonDemo(level:level))
        guard case .seats(let last) = demo.steps.last?.art else { Issue.record("缺少牌桌 \(id)"); continue }
        #expect(last.pot == pot,"底池有误 \(id)")
    }
    let level = try #require(catalog.level("E103"))
    let sample = try #require(LessonDemo(level:level))
    var width = 1.0
    for step in sample.steps {
        guard case .interval(let k,let n,let interval,_) = step.art else { Issue.record("缺少区间"); continue }
        #expect(Double(k)/Double(n) == 0.8)
        #expect(interval.upperBound-interval.lowerBound < width)
        width = interval.upperBound-interval.lowerBound
    }
    let split = try #require(catalog.level("F107"))
    let pots = try #require(LessonDemo(level:split))
    #expect(pots.steps.compactMap { step -> Int? in if case .split(let n) = step.art { return n }; return nil } == [0,1,2,3])
}
