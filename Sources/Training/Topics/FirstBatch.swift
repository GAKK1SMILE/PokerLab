import PokerCore

extension Workshop {
    mutating func firstBatch() throws {
        switch id {
        case "A103": try drawUnion()
        case "A204","C402": try riverChoice()
        case "B104": try buttonMix()
        case "C408": try reconstruct()
        case "D203": polarAllocation()
        case "E303": pureBluff()
        case "F207": try diagnoseHistory()
        default: throw LabError("不存在此题型")
        }
    }
}
