import Foundation
import Testing
import Training
import Content

@Test func routeTransferTasksHaveControlledVariants() throws {
    let catalog = try Catalog.load()
    for route in catalog.routes {
        let quiz = Diagnostic(route:route.id)
        #expect(Set(quiz.options).count == 3 && quiz.options.contains(quiz.correct))
        #if DEBUG
        let count = 3
        #else
        let count = 100
        #endif
        for i in 0..<count {
            let seed = UInt32(i) &* 875243 &+ 13
            let a = try Generator.capstone(route,catalog:catalog,seed:seed)
            let b = try Generator.capstone(route,catalog:catalog,seed:seed,variant:true)
            #expect(a.routeID == route.id && a.scenario != b.scenario)
            try a.validate(); try b.validate()
            var d = Draft()
            d.answers = a.solution; d.reason = a.reason; d.frame = a.maximumFrame
            #expect(a.result(d).both && d.complete(for:a,requireReason:true))
        }
    }
}
