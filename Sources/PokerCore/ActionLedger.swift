import Foundation

/// A six-handed, no-ante 0.5/1 BB cash hand. Amounts on aggressive actions
/// are street totals (raise-to); earlier investments are never charged twice.
public struct HandAction: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case fold = "弃牌", check = "过牌", call = "跟注", bet = "下注", raise = "加到", allIn = "全下", unknown = "动作未知"
        public var usesAmount: Bool { self == .bet || self == .raise }
    }
    public var id: String
    public var position: String
    public var street: Int
    public var kind: Kind
    public var amount: String
    public init(_ position: String,_ kind: Kind,_ amount: String = "",street: Int = 0) {
        id = UUID().uuidString; self.position = position; self.kind = kind
        self.amount = amount; self.street = street
    }
    public var text: String {
        let detail = kind.usesAmount ? " "+(amount.isEmpty ? "?" : amount)+" BB" : ""
        return Cards.street(street)+" · "+position+" "+kind.rawValue+detail
    }
}

public struct ActionLedger: Sendable {
    public static let seats = ChartBook.seats
    public private(set) var street = 0
    public private(set) var paid = [0.0,0,0,0,0.5,1.0]
    public private(set) var contributions = [0.0,0,0,0,0.5,1.0]
    public private(set) var folded = Set<Int>()
    public private(set) var previousFullRaise = 1.0
    public private(set) var queue = Array(0...5)
    public private(set) var refunds = [Double](repeating:0,count:6)
    public let stacks: [Double]
    private var acted = Set<Int>()
    private let epsilon = 0.0000001
    public init(stacks: [Double] = Array(repeating:100,count:6)) throws {
        guard stacks.count == 6, stacks.allSatisfy({ $0.isFinite && (1...1_000_000).contains($0) }) else {
            throw LabError("请为六个位置填写至少 1 BB 的起始筹码")
        }
        self.stacks = stacks
        queue = active.filter { left($0) > epsilon }
    }
    public var active: [Int] { (0..<6).filter { !folded.contains($0) } }
    public var next: String? { queue.first.map { Self.seats[$0] } }
    public var finished: Bool { queue.isEmpty }
    public var pot: Double { paid.reduce(0,+) }
    public var high: Double { contributions.max() ?? 0 }
    public var cost: Double {
        guard let i = queue.first else { return 0 }
        return max(0,min(high-contributions[i],left(i)))
    }
    public var minRaiseTo: Double { high+previousFullRaise }
    public var maxRaiseTo: Double {
        guard let i = queue.first else { return 0 }
        return contributions[i]+left(i)
    }
    public var canRaise: Bool {
        guard let i = queue.first, maxRaiseTo > high+epsilon,
              active.contains(where:{ $0 != i && left($0) > epsilon }) else { return false }
        return !acted.contains(i) || high-contributions[i] >= previousFullRaise-epsilon
    }
    public var quote: Price? {
        guard active.count == 2, cost > epsilon, let i = queue.first else { return nil }
        let covered = contributions[i]+cost
        // Ignore the uncalled part of an overbet when the short stack faces a decision.
        return Price(pot:pot-high,bet:covered,cost:cost,equity:0)
    }
    public var closesInvestment: Bool {
        guard let i = queue.first, quote != nil else { return false }
        return street == 5 || left(i)-cost < epsilon || active.filter { left($0) > epsilon }.count <= 1
    }
    public var available: [HandAction.Kind] {
        guard let i = queue.first else { return [] }
        var options: [HandAction.Kind] = cost > epsilon ? [.fold,.call] : [.check]
        if canRaise && maxRaiseTo >= minRaiseTo-epsilon { options.append(high > epsilon ? .raise : .bet) }
        if canRaise || (cost > epsilon && left(i) <= cost+epsilon) { options.append(.allIn) }
        return options
    }
    private func left(_ i: Int) -> Double { max(0,stacks[i]-paid[i]) }
    public mutating func apply(_ a: HandAction) throws {
        guard let i = queue.first else { throw LabError("牌局下注已结束，不能再添加行动") }
        guard a.street == street else { throw LabError("仍应处于\(Cards.street(street))，请检查漏记或多记的行动") }
        guard a.position == Self.seats[i] else { throw LabError("顺序不符，此处应由 \(Self.seats[i]) 行动") }
        guard a.kind != .unknown else { throw LabError("动作未知，保留记录，暂停推算后续金额") }
        let oldHigh = high, old = contributions[i], cap = maxRaiseTo
        var target = old
        switch a.kind {
        case .fold: break
        case .check:
            guard cost < epsilon else { throw LabError("尚有未匹配投入，不能过牌") }
        case .call:
            guard cost > epsilon else { throw LabError("没有跟注差额，可以过牌") }
            target += cost
        case .bet,.raise:
            if a.amount.isEmpty || a.amount == "?" { throw LabError("金额缺失，保留未知，暂停推算后续金额") }
            guard let n = Double(a.amount), n.isFinite, n > 0 else { throw LabError("请填写合法的正数金额") }
            guard (a.kind == .bet) == (oldHigh < epsilon) else { throw LabError(oldHigh > epsilon ? "已有投入，请填写加到的总额" : "本街尚无注，请记录为下注") }
            guard n <= cap+epsilon else { throw LabError("行动超出该玩家的筹码上限") }
            guard n > oldHigh+epsilon else { throw LabError("加到总额必须超过当前最高投入") }
            guard n >= minRaiseTo-epsilon || abs(n-cap)<epsilon else { throw LabError("未达到最小完整加注额，且没有全下") }
            target = n
        case .allIn: target = cap
        case .unknown: return
        }
        let increased = target > oldHigh+epsilon
        if increased && !canRaise { throw LabError("本轮未重开加注权，或没有能响应的玩家") }
        if a.kind == .fold { folded.insert(i) }
        paid[i] += max(0,target-old); contributions[i] = target
        acted.insert(i); queue.removeFirst()
        if increased {
            if target-oldHigh >= previousFullRaise-epsilon { previousFullRaise = target-oldHigh }
            queue = (1..<6).map { (i+$0)%6 }.filter { !folded.contains($0) && left($0)>epsilon }
        }
        let withChips = active.filter { left($0) > epsilon }
        if active.count <= 1 { queue = [] }
        if withChips.count <= 1 { queue = queue.filter { contributions[$0]+epsilon < high } }
        if queue.isEmpty {
            if street == 5 || active.count <= 1 || withChips.count <= 1 {
                // The largest unmatched investment is not a separate pot.
                let sorted = paid.indices.sorted { paid[$0] > paid[$1] }
                let winner = sorted[0], excess = paid[winner]-paid[sorted[1]]
                if excess > epsilon {
                    refunds[winner] += excess; paid[winner] -= excess
                    contributions[winner] = max(0,contributions[winner]-excess)
                }
            } else {
                street = street == 0 ? 3 : street+1
                contributions = Array(repeating:0,count:6); previousFullRaise = 1; acted = []
                queue = [4,5,0,1,2,3].filter { withChips.contains($0) }
            }
        }
    }
}

public struct ReplayAudit: Sendable {
    public let states: [ActionLedger]
    public let issue: String?
    public var last: ActionLedger? { states.last }
    public init(actions: [HandAction],stacks: [Double]) {
        var checkpoints = [ActionLedger](), message: String?
        do {
            var ledger = try ActionLedger(stacks:stacks)
            checkpoints.append(ledger)
            for action in actions { try ledger.apply(action); checkpoints.append(ledger) }
        } catch {
            message = (checkpoints.isEmpty ? "" : "第 \(checkpoints.count) 步 · ")+error.localizedDescription
        }
        states = checkpoints; issue = message
    }
}
