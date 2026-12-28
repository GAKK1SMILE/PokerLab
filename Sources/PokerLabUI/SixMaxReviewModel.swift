import SwiftUI
import Training
import PokerCore

/// One hand owns its tasks and range cache. Before the click only prices
/// and samples are prepared. No evaluation of an unplayed action is shown.
@MainActor final class SixMaxReviewModel: ObservableObject, Identifiable {
    let id: String
    let title: String
    @Published private(set) var report: SixMaxReport?
    @Published private(set) var issue: String?
    private let cache = SixMaxRangeCache()
    private typealias Preparation = Task<SixMaxSpot.Forecast,Error>
    private var pending: (spot:SixMaxSpot,task:Preparation)?
    private var work = [Int:Task<Void,Never>]()
    private var queue = [SixMaxSpot]()

    init(id:String,title:String) {
        self.id = id
        self.title = title
    }

    convenience init(id:String,title:String,input:() throws -> SixMaxReviewInput) {
        self.init(id:id,title:title)
        settle(input)
    }

    deinit {
        pending?.task.cancel()
        for job in work.values { job.cancel() }
    }

    func anticipate(_ turn:SixMaxTurn, starting:[Int],profiles:[SixMaxProfile]) {
        guard pending?.spot.index != turn.actions.count else { return }
        cancelPreparation()
        guard let spot = try? SixMaxSpot.pending(turn,startingStacks:starting,profiles:profiles) else { return }
        let cache = self.cache
        let task = Task.detached(priority:.utility) {
            try spot.prepare(samples:spot.analysisSamples,cache:cache,warmPresets:true)
        }
        pending = (spot,task)
    }

    func cancelPreparation() {
        pending?.task.cancel()
        pending = nil
    }

    /// Only called once the ledger accepted the player's move. The first
    /// local explanation is available before the next screen redraw.
    func played(_ action:SixMaxMove,turn:SixMaxTurn,starting:[Int],profiles:[SixMaxProfile]) {
        do {
            let reserved = pending
            pending = nil
            let spot: SixMaxSpot
            if let reserved, reserved.spot.index == turn.actions.count { spot = reserved.spot }
            else {
                reserved?.task.cancel()
                spot = try SixMaxSpot.pending(turn,startingStacks:starting,profiles:profiles)
            }
            let observed = try spot.choosing(action)
            put(try SixMaxComment(instant:observed))
            calculate(observed,using:reserved?.spot.index == observed.index ? reserved?.task : nil)
        } catch { issue = error.localizedDescription }
    }

    /// Never repeat work completed during the hand. A saved ledger has no
    /// warm state, so publish all factual rows first, then fill in two at a time.
    func settle(_ input:() throws -> SixMaxReviewInput) {
        cancelPreparation()
        do {
            let full = try input()
            var summaries = [SixMaxComment]()
            for spot in full.decisions {
                if let existing = report?.decisions.first(where:{ $0.id == spot.index }) {
                    summaries.append(existing)
                } else {
                    summaries.append(try SixMaxComment(instant:spot))
                    queue.append(spot)
                }
            }
            report = SixMaxReport(decisions:summaries,walk:full.walk)
            schedule()
        } catch { issue = error.localizedDescription }
    }

    private func put(_ item:SixMaxComment) {
        var rows = report?.decisions ?? []
        if let i = rows.firstIndex(where:{ $0.id == item.id }) { rows[i] = item }
        else { rows.append(item) }
        report = SixMaxReport(decisions:rows)
    }

    private func schedule() {
        while work.count < 2 && !queue.isEmpty { calculate(queue.removeFirst(),using:nil) }
    }

    private func calculate(_ spot:SixMaxSpot,using preparation:Preparation?) {
        let cache = self.cache
        work[spot.index] = Task { [weak self] in
            do {
                let result = try await Self.complete(spot,cache:cache,preparation:preparation)
                try Task.checkCancellation()
                self?.put(result)
            } catch is CancellationError { return }
            catch { self?.issue = error.localizedDescription }
            self?.work[spot.index] = nil
            self?.schedule()
        }
    }

    private nonisolated static func complete(_ spot:SixMaxSpot,cache:SixMaxRangeCache,
                                             preparation:Preparation?) async throws -> SixMaxComment {
        let forecast: SixMaxSpot.Forecast
        if let preparation {
            forecast = try await withTaskCancellationHandler {
                try await preparation.value
            } onCancel: { preparation.cancel() }
        } else {
            forecast = try spot.prepare(samples:spot.analysisSamples,cache:cache)
        }
        try Task.checkCancellation()
        return try SixMaxComment(spot:spot,outlook:forecast.outlook(for:spot.move))
    }
}

struct SixMaxReportRequest: Identifiable {
    let id = UUID()
    let model: SixMaxReviewModel
    let index: Int?
}
