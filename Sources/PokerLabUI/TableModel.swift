import SwiftUI
import AppKit
import PokerCore
import Training

@MainActor final class TableModel: ObservableObject {
    @Published private(set) var deal: Deal
    @Published private(set) var odds: Odds?
    @Published var lock = -1
    @Published var quiz = false
    @Published var answer: Verdict?
    @Published var reveal = false
    @Published var estimate = ""
    @Published var showdown: Showdown?
    @Published var failure: String?
    @Published var pot = ""
    @Published var bet = ""
    @Published var previous: [Deal] = []
    @Published var priorEquity: Double?
    @Published var expanded = false
    @Published var distribution = false
    @Published var polar: Polar
    @Published private(set) var followsDeal = true
    @Published var solved = false
    var onSave: ((LabRecord)->Void)?
    private var calculation: Task<Void,Never>?
    private var pending: OddsInput?
    /// Cache only complete results. The key includes the actual sample seed,
    /// count, ordered range and weights, never just the visible board.
    private var recent: [(OddsInput,Odds)] = []
    #if DEBUG
    private(set) var computations = 0
    #endif
    private var revision = UUID()
    var concealed: Bool { quiz && !reveal }
    init(_ deal: Deal = Deal()) {
        self.deal = deal
        polar = Self.withDealPrice(.random(),deal)
        pot = fmt(deal.pot); bet = fmt(deal.bet)
        compute()
    }
    // The abstract river game borrows only the committed prices. Its value
    // and air counts, rates and randomization never change the dealt cards.
    private static func withDealPrice(_ g: Polar,_ deal: Deal) -> Polar {
        Polar(pot:deal.pot,bet:deal.bet,value:g.value,air:g.air,
              airRate:g.airRate,foldRate:g.foldRate)
    }
    func useDealPrice(_ enabled: Bool) {
        guard followsDeal != enabled else { return }
        followsDeal = enabled
        if enabled { polar = Self.withDealPrice(polar,deal) }
        else { polar = .random() }
        solved = false
    }
    func shufflePolar() {
        let next = Polar.random()
        polar = followsDeal ? Self.withDealPrice(next,deal) : next
        solved = false
    }
    func newDeal() { set(Deal(mode:deal.mode,stage:lock < 0 ? nil : lock),new:true) }
    func shift(_ op: Change) {
        do { try set(deal.changing(op)) } catch { failure = error.localizedDescription }
    }
    func amounts() {
        guard let p = AnswerNumber.value(pot,unit:"BB"),let b = AnswerNumber.value(bet,unit:"BB") else { failure = "请填写合法的底池和待跟金额"; return }
        if p != deal.pot || b != deal.bet {
            guard abs(p*100-(p*100).rounded()) < 1e-7, abs(b*100-(b*100).rounded()) < 1e-7 else {
                failure = "金额请保留至多两位小数"; return
            }
            shift(.amounts(p,b))
        } else { failure = nil; pot = fmt(p); bet = fmt(b) }
    }
    func undo() {
        if let old = previous.popLast() { set(old,save:false) }
    }
    func restore(_ source: Deal) { set(source,new:true) }
    private func set(_ newDeal: Deal,save: Bool = true,new: Bool = false) {
        let rerun = newDeal.signature != deal.signature
        priorEquity = new || concealed ? nil : odds?.equity
        if save { previous = Array((previous+[deal]).suffix(50)) }
        deal = newDeal; pot = fmt(deal.pot,5); bet = fmt(deal.bet,5)
        if followsDeal && (polar.pot != deal.pot || polar.bet != deal.bet) {
            polar = Self.withDealPrice(polar,deal)
            solved = false
        }
        answer = nil; reveal = false; showdown = nil; failure = nil
        if rerun || new { estimate = "" }
        if rerun || odds == nil { compute() }
    }
    private func compute() {
        let input = deal.signature
        guard pending != input else { return }
        calculation?.cancel()
        let id = UUID()
        revision = id
        failure = nil
        if let index = recent.lastIndex(where:{ $0.0 == input }) {
            let entry = recent.remove(at:index)
            recent.append(entry)
            pending = nil; calculation = nil; odds = entry.1
            return
        }
        pending = input
        odds = nil
        #if DEBUG
        computations += 1
        #endif
        calculation = Task {
            defer {
                if revision == id { pending = nil; calculation = nil }
            }
            guard !Task.isCancelled else { return }
            let task = Task.detached(priority:.userInitiated) { try Odds.calculate(input) }
            do {
                let result = try await withTaskCancellationHandler(operation:{ try await task.value },onCancel:{ task.cancel() })
                guard !Task.isCancelled, revision == id, input == deal.signature else { return }
                recent.append((input,result))
                if recent.count > 12 { recent.removeFirst() }
                odds = result
            } catch {
                if !Task.isCancelled && revision == id { failure = error.localizedDescription }
            }
        }
    }
    var estimateValue: Double? {
        guard let x = AnswerNumber.value(estimate,unit:"%"),(0...100).contains(x) else { return nil }
        return x
    }
    var decisionIssue:String? {
        if !estimate.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && estimateValue == nil {
            return "权益估计请填 0 至 100，或留空。"
        }
        if AnswerNumber.value(pot,unit:"BB") != deal.pot || AnswerNumber.value(bet,unit:"BB") != deal.bet {
            return "金额已编辑，请先应用金额或还原。"
        }
        return nil
    }
    func decide(_ choice: Verdict?) {
        guard let odds, !reveal, decisionIssue == nil else { return }
        failure = nil; answer = choice; reveal = true
        if choice != nil { onSave?(LabRecord(deal:deal,choice:choice,estimate:estimateValue,result:odds,marked:false)) }
    }
    func mark() {
        onSave?(LabRecord(deal:deal,choice:answer,estimate:estimateValue,result:odds,marked:true))
    }
    func draw() {
        do { showdown = try deal.showdown() } catch { failure = error.localizedDescription }
    }
    func copy() {
        guard let code = try? deal.copyCode() else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(code,forType:.string)
    }
}
