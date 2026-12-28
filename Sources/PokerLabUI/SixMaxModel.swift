import SwiftUI
import PokerCore
import Training

@MainActor final class SixMaxModel: ObservableObject {
    @Published private(set) var session: SixMaxSession?
    @Published private(set) var paused = false
    @Published private(set) var quick = false
    @Published private(set) var skipping = false
    @Published private(set) var failure: String?
    enum Panel: Equatable {
        case style(Int), custom(Int), allIn, callAllIn, restart
    }
    @Published private(set) var panel: Panel? {
        didSet { if (oldValue == nil) != (panel == nil) { schedule() } }
    }
    @Published private(set) var preferences: TablePreferences
    private let defaults: UserDefaults?

    init(defaults:UserDefaults? = .standard) {
        self.defaults = defaults
        preferences = TablePreferences.load(defaults)
    }

    var canAdjustNow: Bool { session?.hand.actions.isEmpty == true && session?.hand.result == nil }

    func openPanel(_ requested:Panel) {
        guard reportRequest == nil, session != nil else { return }
        switch requested {
        case .style(let player),.custom(let player):
            guard (1...5).contains(player), replayStep == nil else { return }
        case .allIn:
            guard isRunning, let turn = decision, turn.available.contains(.allIn),
                  turn.cost < turn.stacks[turn.seat] else { return }
        case .callAllIn:
            guard isRunning, let turn = decision, turn.cost == turn.stacks[turn.seat] else { return }
        case .restart: break
        }
        panel = requested
    }

    func closePanel() { panel = nil }

    func confirmPanel() {
        switch panel {
        case .restart: start()
        case .allIn,.callAllIn:
            let action = SixMaxMove(panel == .callAllIn ? .call : .allIn)
            closePanel()
            play(action)
        default: break
        }
    }

    func setStyle(_ profile:SixMaxProfile, player:Int) {
        guard panel == .style(player) || panel == .custom(player), (1...5).contains(player),
              var game = session, replayStep == nil else { return }
        var next = preferences
        next.assign(profile,to:player)
        if canAdjustNow {
            do { try game.setProfilesBeforeAction(next.profiles) }
            catch { failure = error.localizedDescription; closePanel(); return }
            liveReview?.cancelPreparation()
            session = game
            frames = [game]
        }
        preferences = next
        next.save(defaults)
        closePanel()
    }
    // The replay cursor only reads this hand's value snapshots. It never
    // rewinds the live engine or re-runs a computer decision.
    private var frames = [SixMaxSession]()
    @Published private(set) var replayStep: Int?
    // A single reviewer follows the hand from precomputation to settlement.
    private var reviewer: SixMaxReviewModel?
    var analysis: SixMaxReviewModel? { session?.hand.result != nil ? reviewer : nil }
    var liveReview: SixMaxReviewModel? { session?.hand.result == nil ? reviewer : nil }
    @Published var reportRequest: SixMaxReportRequest? {
        didSet { if (oldValue == nil) != (reportRequest == nil) { schedule() } }
    }

    func openReport(_ index: Int? = nil) {
        guard let ready = reviewer, ready.report != nil || ready.issue != nil else { return }
        reportRequest = SixMaxReportRequest(model:ready,index:index)
    }

    /// Locate the frame *before* the player's action, including deals between
    /// streets. Two decisions on one street must lead to different frames.
    func revisit(_ spot: SixMaxSpot) {
        guard let index = frames.firstIndex(where: {
            $0.hand.events.count == spot.index && $0.hand.board == spot.turn.board &&
            $0.hand.turn?.seat == spot.hero
        }) else { return }
        reportRequest = nil
        review(index)
    }

    private func reviewIfSettled() {
        guard let session, session.hand.result != nil else { return }
        skipping = false
        // All accepted hero actions already have an instant row and a job.
        // Rebuild only missing decisions or a no-action summary.
        let hand = session.hand
        if reviewer?.report?.decisions.count != hand.events.filter({ $0.seat == hand.hero }).count {
            reviewer?.settle(session.reviewInput)
        }
    }

    var lastStep: Int { max(0,frames.count-1) }
    var shown: SixMaxSession? {
        if let i = replayStep, frames.indices.contains(i) { return frames[i] }
        return session
    }

    func review(_ index: Int?) {
        guard let index else { replayStep = nil; return }
        guard session?.hand.result != nil, frames.indices.contains(index) else { return }
        replayStep = index
    }
    private func beginHand(_ game: SixMaxSession) {
        session = game
        frames = [game]
        reviewer = SixMaxReviewModel(id:game.id,title:"第 \(game.number) 手")
        reportRequest = nil
        replayStep = nil
        skipping = false
    }

    private var visible = false
    private var pending: Task<Void,Never>?

    var isRunning: Bool { visible && !paused && panel == nil && reportRequest == nil && failure == nil }
    var decision: SixMaxTurn? {
        guard let hand = session?.hand, let turn = hand.turn, turn.seat == hand.hero else { return nil }
        return turn
    }
    var canSkip: Bool {
        guard let hand = session?.hand, hand.result == nil else { return false }
        let stacks = hand.stacks
        return hand.folded.contains(hand.hero) || stacks[hand.hero] == 0 ||
            (hand.needsDeal && !stacks.indices.contains { $0 != hand.hero && stacks[$0] > 0 && !hand.folded.contains($0) })
    }

    func display(_ shown: Bool) {
        visible = shown
        if !shown && panel != nil { closePanel() }
        else if shown && session == nil { start() }
        else { schedule() }
    }

    func start(seed: UInt32 = .random(in: .min ... .max)) {
        do {
            try beginHand(SixMaxSession(seed:seed,profiles:preferences.profiles))
            failure = nil
            panel = nil
            paused = false
        } catch { failure = error.localizedDescription }
        schedule()
    }

    #if DEBUG
    func preview(_ game: SixMaxSession) {
        if session?.id != game.id { beginHand(game) }
        else {
            session = game
            frames.append(game)
        }
        reviewIfSettled()
        schedule()
    }
    #endif

    func next() {
        guard isRunning, replayStep == nil, var game = session, game.hand.result != nil else { return }
        do {
            try game.next(profiles:preferences.profiles)
            beginHand(game)
        } catch { failure = error.localizedDescription }
        schedule()
    }

    func togglePause() {
        guard session?.hand.result == nil else { return }
        paused.toggle()
        schedule()
    }

    func toggleSpeed() { quick.toggle(); schedule() }

    func skip() {
        guard canSkip, isRunning else { return }
        skipping = true
        schedule()
    }

    func play(_ move: SixMaxMove) {
        guard isRunning, let turn = decision, turn.available.contains(move.kind) else { return }
        apply(move,heroTurn:turn)
    }

    func match() {
        guard isRunning, let turn = decision else { return }
        if turn.cost == turn.stacks[turn.seat] { openPanel(.callAllIn) }
        else { play(SixMaxMove(turn.cost == 0 ? .check : .call)) }
    }

    // A single queued step owns the next action or board reveal. Leaving
    // the view or replacing the table cancels it, including late bot replies.
    private func schedule() {
        pending?.cancel()
        pending = nil
        guard isRunning, let game = session, game.hand.result == nil else {
            if !visible { liveReview?.cancelPreparation() }
            return
        }
        let turn = game.hand.turn
        if let turn, turn.seat == game.hand.hero {
            reviewer?.anticipate(turn,starting:game.hand.startingStacks,profiles:game.profiles)
            return
        }
        let delay = skipping ? 35 : game.hand.needsDeal ? (quick ? 270 : 720) : (quick ? 155 : 570)
        let profile = turn.flatMap { game.profile(at:$0.seat) }
        pending = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(delay))
                let move: SixMaxMove?
                if let turn, let profile {
                    let seed = UInt32.random(in: .min ... .max)
                    move = await Task.detached(priority: .userInitiated) {
                        SixMaxBot.choose(turn,profile:profile,seed:seed)
                    }.value
                } else { move = nil }
                try Task.checkCancellation()
                self?.apply(move)
            } catch { /* cancelled during navigation or a change of pace */ }
        }
    }

    private func apply(_ move: SixMaxMove?,heroTurn:SixMaxTurn? = nil) {
        do {
            if let move {
                try session?.act(move)
                if let heroTurn, let session {
                    reviewer?.played(move,turn:heroTurn,starting:session.hand.startingStacks,profiles:session.profiles)
                }
            } else { try session?.deal() }
            if let session { frames.append(session) }
            reviewIfSettled()
        } catch { failure = error.localizedDescription }
        schedule()
    }
}

extension Workspace {
    func saveTableHand() {
        guard let record = sixMax.session?.record() else { toast("结算后可存入个人牌谱"); return }
        guard user.hands[record.id] == nil else { toast("这手牌已经保存"); return }
        if let issue = record.issues.first { error = issue; return }
        user.hands[record.id] = record
        persist()
        if error == nil { toast("已存入复盘 · 个人牌谱") }
    }
}
