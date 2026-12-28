import Foundation

public struct HandHistory: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID().uuidString
    public var date = Date()
    public var title = ""
    public var position = "BTN"
    public var hero = "", board = "", opponent = ""
    public var stack = "100", pot = "", bet = "", cost = "", equity = ""
    public var history = "", notes = ""
    public var fromSixMax: Bool?
    public var sixMaxProfiles: [SixMaxProfile]?
    public var actions: [HandAction]?
    public var startingBB: [String:String]?
    public var usesLedger: Bool { actions != nil }
    public var audit: ReplayAudit {
        let stacks = ActionLedger.seats.map { Double(startingBB?[$0] ?? "100") ?? -1 }
        return ReplayAudit(actions:actions ?? [],stacks:stacks)
    }
    public init() {}
    public var issues: [String] { validation.issues }
    private var validation: (issues: [String], point: ActionLedger?) {
        var messages = [String]()
        do {
            let h = try Cards.parse(hero), b = try Cards.parse(board), v = try Cards.parse(opponent)
            try Cards.validate(h+b+v)
            if ![0,2].contains(h.count) || ![0,2].contains(v.count) || !Cards.stages.contains(b.count) {
                messages.append("底牌应为两张，公共牌应为 0、3、4 或 5 张。未知可留空。")
            }
        } catch { messages.append(error.localizedDescription) }
        let replay = usesLedger ? audit : nil
        if let replay {
            if let reason = replay.issue { messages.append(reason) }
        } else {
            for (label,x) in [("后手",stack),("底池",pot),("下注",bet),("待跟",cost)] where !x.isEmpty {
                if let n = Double(x), n.isFinite, n > 0 { continue }
                messages.append("\(label)应为正数")
            }
            if let left = Double(stack), let c = Double(cost), c > left { messages.append("待跟额大于可用筹码") }
            if let b = Double(bet), let c = Double(cost), c > b { messages.append("待跟额超过本街对手累计下注") }
        }
        if !equity.isEmpty, Double(equity).map({ !(0...100).contains($0) }) ?? true { messages.append("权益应在 0 至 100 之间") }
        return (messages,replay?.last)
    }
    public var price: Price? {
        let result = validation
        guard result.issues.isEmpty else { return nil }
        let share = (Double(equity) ?? 0)/100
        if usesLedger {
            guard let point = result.point, point.next == position, point.closesInvestment, let price = point.quote else { return nil }
            return Price(pot:price.pot,bet:price.bet,cost:price.cost,equity:share)
        }
        guard let p = Double(pot), let b = Double(bet), let c = Double(cost) else { return nil }
        return Price(pot:p,bet:b,cost:c,equity:share)
    }
}
