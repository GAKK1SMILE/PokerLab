import Foundation

public extension Learner {
    func reviewable(_ record: Attempt) -> Bool {
        guard let s = sessions[record.sessionID] else { return false }
        return s.immediate || !s.isActive
    }
    var visible: [Attempt] { ordered.filter(reviewable) }
    func priority(_ s: Session) -> [Attempt] {
        let rows = records(s)
        let highLoss = Set(lossLeaders(rows).map(\.id))
        func order(_ a: Attempt) -> Int {
            a.draft.flagged ? 0 : a.issue == "高信心错题" ? 1 : highLoss.contains(a.id) ? 2 : a.needsReview ? 3 : 4
        }
        return rows.enumerated().sorted { (order($0.element), $0.offset) < (order($1.element), $1.offset) }.map(\.element)
    }
    func lossLeaders(_ items: [Attempt]) -> [Attempt] {
        let candidates = items.filter { !$0.skipped && $0.problem.evModel != nil && $0.evaluation.loss != nil }
        return Dictionary(grouping:candidates, by:{ $0.problem.evModel ?? "" }).values.compactMap { rows in
            guard rows.count > 1, let highest = rows.max(by:{ ($0.evaluation.loss ?? 0) < ($1.evaluation.loss ?? 0) }),
                  (highest.evaluation.loss ?? 0) > 0 else { return nil }
            return highest
        }
    }
}
