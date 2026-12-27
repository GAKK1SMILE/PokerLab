import SwiftUI
import PokerCore
import Training

@MainActor final class SixMaxModel: ObservableObject {
    @Published private(set) var session: SixMaxSession?
    @Published private(set) var paused = false
    @Published private(set) var quick = false
    @Published private(set) var skipping = false
    @Published private(set) var failure: String?
    @Published var confirmingCall = false
    @Published var confirmingRestart = false { didSet { schedule() } }
    // The replay cursor only reads this hand's value snapshots. It never
    // rewinds the live engine or re-runs a computer decision.
    private var frames = [SixMaxSession]()
    @Published private(set) var replayStep: Int?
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
    private func beginHand() {
        replayStep = nil
        frames = session.map { [$0] } ?? []
        skipping = false
    }

    private var visible = false
    private var pending: Task<Void,Never>?

    var isRunning: Bool { visible && !paused && !confirmingRestart && failure == nil }
    var decision: SixMaxTurn? {
        guard let hand = session?.hand, let turn = hand.turn, turn.seat == hand.hero else { return nil }
        return turn
    }
    var canSkip: Bool {
        guard let hand = session?.hand, hand.result == nil else { return false }
        return hand.folded.contains(hand.hero) || hand.stacks[hand.hero] == 0 ||
            (hand.needsDeal && hand.stacks.indices.filter { hand.stacks[$0] > 0 && !hand.folded.contains($0) }.count <= 1)
    }

    func display(_ shown: Bool) {
        visible = shown
        if !shown { confirmingCall = false }
        if shown && session == nil { start() }
        else { schedule() }
    }

    func start(seed: UInt32 = .random(in: .min ... .max)) {
        do {
            session = try SixMaxSession(seed: seed)
            failure = nil
            confirmingCall = false
            paused = false
            beginHand()
        } catch { failure = error.localizedDescription }
        schedule()
    }

    #if DEBUG
    func preview(_ game: SixMaxSession) {
        if session?.id != game.id { frames = [] }
        frames.append(game)
        session = game
        schedule()
    }
    #endif

    func next() {
        guard isRunning, replayStep == nil, session?.hand.result != nil else { return }
        do {
            try session?.next()
            beginHand()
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
        guard isRunning, !confirmingCall, let turn = decision, turn.available.contains(move.kind) else { return }
        apply(move)
    }

    func match() {
        guard isRunning, let turn = decision else { return }
        if turn.cost == turn.stacks[turn.seat] { confirmingCall = true }
        else { play(SixMaxMove(turn.cost == 0 ? .check : .call)) }
    }

    func callAllIn() {
        confirmingCall = false
        guard let turn = decision, turn.cost == turn.stacks[turn.seat] else { return }
        play(.init(.call))
    }

    // A single queued step owns the next action or board reveal. Leaving
    // the view or replacing the table cancels it, including late bot replies.
    private func schedule() {
        pending?.cancel()
        pending = nil
        guard isRunning, let game = session, game.hand.result == nil, decision == nil else { return }
        let delay = skipping ? 35 : game.hand.needsDeal ? (quick ? 270 : 720) : (quick ? 155 : 570)
        let turn = game.hand.turn
        let style = turn.flatMap { game.style(at: $0.seat) }
        pending = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(delay))
                let move: SixMaxMove?
                if let turn, let style {
                    let seed = UInt32.random(in: .min ... .max)
                    move = await Task.detached(priority: .userInitiated) {
                        SixMaxBot.choose(turn, style: style, seed: seed)
                    }.value
                } else { move = nil }
                try Task.checkCancellation()
                self?.apply(move)
            } catch { /* cancelled during navigation or a change of pace */ }
        }
    }

    private func apply(_ move: SixMaxMove?) {
        do {
            if let move { try session?.act(move) }
            else { try session?.deal() }
            if let session { frames.append(session) }
            if session?.hand.result != nil { skipping = false }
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
