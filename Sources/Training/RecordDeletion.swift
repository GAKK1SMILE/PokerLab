import PokerCore

public extension Session {
    // A practice hand at its last feedback screen has no unanswered questions.
    var mayDeleteRecords: Bool { !isActive || (feedback && recordIDs.count == problems.count) }
}

public extension Learner {
    /// A round owns the indexed attempts and its challenge score. Removing
    /// arbitrary IDs from the middle would invalidate replay and backup data.
    mutating func deleteRounds(_ ids:Set<String>) throws {
        guard ids.allSatisfy({ sessions[$0]?.mayDeleteRecords == true }) else {
            throw LabError("请先结束未完成的练习，再删除该轮记录。")
        }
        for id in ids {
            guard let round = sessions.removeValue(forKey:id) else { continue }
            for key in round.recordIDs {
                attempts[key] = nil
                review[key] = nil
            }
        }
    }
}
