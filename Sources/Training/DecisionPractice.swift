import PokerCore
import Content

public extension Planner {
    /// Separate decision drills from long calculations. All of the original
    /// inputs and reasoning survive in the snapshot for post-session review.
    static let decisionTemplates: Set<String> = [
        "A204","A208","A308","B104","B107","B205","B304","B306","B308",
        "C107","C205","C206","C306","C401","C402","C404","C405","C406","C407","C408",
        "D103","D208","D308","E201","E202","E203","E205","E206","E208","E301","E302",
        "E303","E304","E305","E306","E308","F104","F105","F202","F203","F205"
    ]
    static func quickOrder(_ c: Catalog, rng: inout DealRandom) throws -> [String] {
        let levels = c.levels.filter { decisionTemplates.contains($0.template) }
        var chosen = [String]()
        for area in c.areas {
            let ids = levels.filter { $0.areaId == area.id }.map(\.id)
            if !ids.isEmpty { chosen.append(rng.pick(ids)) }
        }
        let remaining = levels.map(\.id).filter { !chosen.contains($0) }
        guard remaining.count + chosen.count >= 10 else { throw LabError("可用决策题不足十手") }
        chosen += rng.sample(remaining,10-chosen.count)
        return rng.shuffle(chosen)
    }
}
public extension Exercise {
    func decisionOnly() throws -> Exercise {
        guard let index = evIndex ?? fields.lastIndex(where:{ $0.kind == .single }),
              fields.indices.contains(index), fields[index].kind == .single else {
            throw LabError("\(levelID) 需完整作答")
        }
        var q = self
        q.fields = [fields[index]]
        q.evIndex = evIndex == nil ? nil : 0
        q.transfer = false
        q.contrast = nil
        try q.validate()
        return q
    }
}
