import Foundation
import Content
import PokerCore
import Training
import Storage

/// Repeatable release-mode timings. Samples use only bundled examples and
/// an isolated, in-memory learner. Measurements are medians, never thresholds.
@MainActor enum Performance {
    static func run(_ catalog: Catalog) throws {
        var checksum = 0
        func measure(_ key: String, repeats: Int = 9, loops: Int = 1, _ operation: () throws -> Int) rethrows {
            checksum &+= try operation()
            var samples = [Double]()
            for _ in 0..<repeats {
                let start = DispatchTime.now().uptimeNanoseconds
                for _ in 0..<loops { checksum &+= try operation() }
                samples.append(Double(DispatchTime.now().uptimeNanoseconds-start)/Double(loops)/1e6)
            }
            samples.sort()
            print(key,String(format:"%.4f",samples[repeats/2]),"ms")
            fflush(stdout)
        }
        let focus = Set(CommandLine.arguments.dropFirst(2))
        if focus.isEmpty || focus.contains("engine") {
            for (key,mode,n,loops) in [("preflop.any",Opponent.any,0,1),("preflop.range",.range,0,1),("preflop.known",.known,0,1),("flop.any",.any,3,1),("flop.range",.range,3,15),("turn.any",.any,4,12),("river.any",.any,5,120)] {
                let input = Deal(seed:3270699,mode:mode,stage:n).signature
                try measure(key,loops:loops) {
                    let odds = try Odds.calculate(input)
                    return Int(odds.counts.win+odds.counts.tie*3+odds.counts.loss*5+odds.nextTotal)
                }
            }
        }
        if focus.isEmpty || focus.contains("library") {
            let queries = ["JTs","权益","MDF","翻牌","3-bet","A103","跟注保本权益","As Kh","qxyz"]
            var number = 0
            measure("library.search",loops:queries.count) {
                let q = queries[number%queries.count]; number += 1
                return catalog.searchLevels(q).count+catalog.searchConcepts(q).count
            }
            measure("library.lookup-all",loops:10) {
                catalog.levels.reduce(0) { $0+($1.conceptIds.compactMap(catalog.concept).count) } +
                catalog.concepts.reduce(0) { $0+(catalog.level($1.levelId) == nil ? 0:1) }
            }
            measure("display.fmt100",loops:5) {
                (0..<100).reduce(0) { $0+fmt(Double($1)*0.132458,2).utf8.count }
            }
            measure("lesson.prepare-432",repeats:5) {
                catalog.levels.reduce(0) { $0+(LessonDemo(level:$1)?.steps.count ?? 0) } +
                catalog.concepts.reduce(0) { $0+(LessonDemo(concept:$1)?.steps.count ?? 0) }
            }
        }
        if focus.isEmpty || focus.contains("history") {
            let db = try LocalStore(memory:true)
            var user = try db.load(catalog:catalog)
            guard let level = catalog.level("A204") else { throw LabError("缺少性能测试题") }
            let ex = try Generator.make(level,catalog:catalog,seed:82)
            for i in 0..<200 {
                let s = Session(Array(repeating:ex,count:5),mode:.challenge,seed:UInt32(i),immediate:false,id:"probe-\(i)")
                try user.add(s)
                for j in 0..<5 {
                    user.sessions[s.id]?.draft.answers = ex.solution
                    user.sessions[s.id]?.draft.reason = ex.reason
                    let token = user.sessions[s.id]!.submissionID
                    try user.submit(s.id,expected:token,catalog:catalog,at:Date(timeIntervalSinceReferenceDate:Double(i*5+j)))
                }
            }
            try db.save(user)
            try measure("history.unchanged-1000",loops:4) { try db.save(user); return user.attempts.count }
            var serial = 1
            try measure("history.change-note-1000",loops:4) {
                serial += 1
                user.notes["A204"] = String(serial)
                try db.save(user)
                return user.attempts.count
            }
            measure("history.by-level-1000",loops:4) { user.at("A204").count }
        }
        print("checksum",checksum)
    }
}
