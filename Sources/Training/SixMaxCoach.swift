import Foundation
import PokerCore

public struct SixMaxReport: Sendable {
    public let decisions: [SixMaxComment]
    public let walk: Bool
    public init(decisions:[SixMaxComment],walk:Bool = false) {
        self.decisions = decisions
        self.walk = walk
    }
    public var complete: Bool { decisions.allSatisfy { $0.outlook != nil } }
    public var focus: Int? {
        decisions.indices.max { a,b in
            let lhs = decisions[a], rhs = decisions[b]
            if lhs.grade != rhs.grade { return lhs.grade.rawValue < rhs.grade.rawValue }
            if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
            return a > b
        }
    }
    public var overview: String {
        guard let i = focus else {
            return walk ? "全桌弃到大盲，你直接收池，没有主动决策。" : "盲注已用完后手，本手没有主动决策。"
        }
        let item = decisions[i]
        return Cards.street(item.spot.street) + " · " + item.summary
    }

    /// Limit work to two simultaneous decisions. Cancellation propagates into
    /// range construction, the paired rollouts and the equity enumerator.
    public static func analyze(_ input:SixMaxReviewInput, samples:Int? = nil) async throws -> SixMaxReport {
        try Task.checkCancellation()
        let steps = try await withThrowingTaskGroup(of:SixMaxComment.self) { group in
            let cache = SixMaxRangeCache()
            var pending = input.decisions.makeIterator()
            func schedule(_ spot:SixMaxSpot) {
                group.addTask {
                    let forecast = try spot.prepare(samples:samples ?? spot.analysisSamples,cache:cache)
                    return try SixMaxComment(spot:spot,outlook:forecast.outlook(for:spot.move))
                }
            }
            for _ in 0..<2 { if let next = pending.next() { schedule(next) } }
            var completed = [SixMaxComment]()
            for try await item in group {
                try Task.checkCancellation()
                completed.append(item)
                if let next = pending.next() { schedule(next) }
            }
            return completed.sorted { $0.id < $1.id }
        }
        return SixMaxReport(decisions:steps,walk:input.walk)
    }
}

public struct SixMaxComment: Identifiable, Sendable {
    public enum Grade: Int, Sendable {
        case initial = -1, reasonable, close, adjust
        public var label: String {
            switch self {
            case .initial: "速览"
            case .reasonable: "合理"
            case .close: "可斟酌"
            case .adjust: "建议调整"
            }
        }
    }
    public var id: Int { spot.index }
    public let spot: SixMaxSpot
    public let outlook: SixMaxOutlook?
    public let grade: Grade
    public let preferred: SixMaxMove
    public let strength: String
    public let reason: String
    public let advice: String
    public let calculation: String?
    let priority: Double
    public var guidance: String {
        if grade == .initial { return "先看这一步" }
        if grade == .reasonable { return "可以保留这个打法" }
        if preferred == spot.move { return "关键看对手是否经常弃牌" }
        return (grade == .adjust ? "优先" : "也可考虑") + option
    }

    public var comparisonNote: String {
        guard let outlook, let pick = outlook.alternatives.first(where:{ $0.move == preferred }),
              let best = outlook.alternatives.max(by:{ $0.value < $1.value }) else { return "" }
        if best.move != preferred && best.value > pick.value + 0.01 {
            let baseline = spot.openingBand == nil ? "两者估值接近，没必要只追求最高点估计。" : "这里也参考了位置和常规开池尺度。"
            return "单看本桌模拟，\(spot.label(best.move))估值较高。" + baseline
        }
        if preferred == spot.move {
            if pick.freeOnly { return "这一步之后，不再主动投入的模拟方案收益较高。" }
            if grade == .close { return "此处估值对对手的弃牌频率敏感。" }
            return "在列出的选项里，你的打法估值最高或并列最高。"
        }
        if pick.difference <= pick.margin { return "差距仍在抽样波动内，两种打法都值得比较。" }
        let tail = pick.freeOnly ? "该方案后续只过牌或弃牌。" : ""
        return "改为\(option)，模型估计平均可多留 \(bb(pick.difference))。" + tail
    }
    public var actual: String { spot.label(spot.move) }
    public var option: String { spot.label(preferred) }
    public var summary: String {
        switch grade {
        case .initial: return actual + " · " + advice
        case .reasonable: return actual + " · 合理"
        case .close: return preferred == spot.move ? actual + " · 依赖弃牌" : actual + "，也可考虑" + option
        case .adjust: return actual + "，优先" + option
        }
    }

    /// Synchronous feedback is factual and does not assign an EV or final
    /// verdict until all alternatives have been evaluated.
    public init(instant spot:SixMaxSpot) throws {
        self.spot = spot
        outlook = nil
        grade = .initial
        preferred = spot.move
        strength = try spot.strengthLabel()
        priority = Double(spot.risk(spot.move))
        reason = try spot.context(strength:strength)
        advice = spot.immediate
        calculation = nil
    }

    public init(spot:SixMaxSpot,outlook:SixMaxOutlook) throws {
        self.spot = spot
        self.outlook = outlook
        let plan = spot.recommendation(outlook)
        grade = plan.grade
        preferred = plan.move
        let gap = outlook.alternatives.first { $0.move == plan.move }
        priority = max(0,(gap?.difference ?? 0)-(gap?.margin ?? 0)) + Double(spot.risk(spot.move))*0.0001
        strength = try spot.strengthLabel()
        reason = try spot.context(strength:strength)
        advice = spot.suggestion(plan:plan,outlook:outlook)
        calculation = spot.mathNote(outlook:outlook)
    }
}

private struct Plan {
    let grade: SixMaxComment.Grade
    let move: SixMaxMove
    init(_ grade:SixMaxComment.Grade,_ move:SixMaxMove) { self.grade = grade; self.move = move }
}

public extension SixMaxSpot {
    func label(_ action:SixMaxMove) -> String {
        let amount = SixMaxSession.amount
        switch action.kind {
        case .call: return (turn.cost == turn.stacks[hero] ? "全下跟注 " : "跟注 ") + amount(turn.cost) + " BB"
        case .allIn: return "全下到 " + amount(turn.maxRaiseTo) + " BB"
        case .bet,.raise: return action.kind.rawValue + " " + amount(total(action)) + " BB"
        default: return action.kind.rawValue
        }
    }
}

private extension SixMaxSpot {
    var immediate: String {
        if let band = openingBand {
            switch band {
            case .outside: return move.kind == .fold ? "\(handClass) 在 \(position) 通常可以弃牌" : "\(handClass) 在 \(position) 入池偏松"
            case .fringe: return "\(handClass) 接近 \(position) 的开池边界"
            case .core:
                if aggressive(move) && total(move) <= 450 { return "\(handClass) 适合主动开池" }
                return "\(handClass) 可先考虑开到 \(hero == 4 ? "3" : "2.5") BB"
            }
        }
        if riverStrength == .boardLocked { return "公共牌锁定平分，别放弃分池资格" }
        if riverStrength == .unbeatable { return "没有更强组合，可争取价值" }
        if aggressive(move) {
            let size = Double(min(total(move),effective)-turn.high)/Double(turn.pot+turn.cost)
            if total(move) > effective { return "最多再投入 \(SixMaxSession.amount(risk(move))) BB，其余无人能跟" }
            return turn.high == 0 ? "下注占底池 \(pct(size,1))" : "加注增量占跟后底池 \(pct(size,1))"
        }
        if let price {
            if closingCall && rivals.count == 1 { return "跟注保本权益 \(pct(price,1))" }
            return "跟注占可争底池 \(pct(price,1))，还要考虑后续行动"
        }
        if ledger.queue.count == 1 { return street == 5 ? "可以免费摊牌" : "能免费看下一张" }
        return "保留筹码，后面还有 \(ledger.queue.count-1) 人行动"
    }

    /// A large bluff which works against a specific bot pool may stop
    /// working after a small change in calling frequency. Mark that reliance.
    func recommendation(_ outlook:SixMaxOutlook) -> Plan {
        let base = plan(outlook)
        guard let picked = outlook.alternatives.first(where:{ $0.move == base.move }),
              let best = outlook.alternatives.max(by:{ $0.value < $1.value }) else { return base }
        var result = base
        if picked.difference < -0.01 || (base.grade == .adjust && best.value-picked.value > max(0.15,best.margin+picked.margin)) {
            if best.difference < 0.025 { result = Plan(.reasonable,move) }
            else { result = Plan(best.difference > max(0.15,best.margin*1.25) ? .adjust : .close,best.move) }
        }
        if let candidate = outlook.alternatives.first(where:{ $0.move == result.move }),
           foldDependent(candidate,outlook:outlook) { return Plan(.close,result.move) }
        return result
    }

    func foldDependent(_ item: SixMaxAlternative,outlook:SixMaxOutlook) -> Bool {
        guard openingBand != .core, let rate = item.foldThrough, rate > 0.65, outlook.showdownShare < 0.46 else { return false }
        let pressure = Double(risk(item.move))/Double(max(1,turn.pot))
        return pressure >= 1.5 || (total(item.move) >= effective && pressure >= 0.8)
    }

    /// Small simulated edges do not diagnose a mistake. The opening band is
    /// a separate, explicitly labelled reference for deep, unopened pots.
    func plan(_ outlook:SixMaxOutlook) -> Plan {
        let options = outlook.alternatives
        let keep = Plan(.reasonable,move)
        guard let best = options.max(by:{ $0.value < $1.value }) else { return keep }
        let aggressiveOptions = options.filter { aggressive($0.move) }
        let standard = aggressiveOptions.min { a,b in
            let target = hero == 4 ? 300 : 250
            return abs(total(a.move)-target) < abs(total(b.move)-target)
        }?.move
        let passive = SixMaxMove(turn.cost == 0 ? .check : .call)
        let meaningful = max(0.15,Double(turn.pot)*0.0003)
        let clear = best.difference > max(meaningful,best.margin*1.25)
        if let band = openingBand, let standard,
           let benchmark = options.first(where:{ $0.move == standard }),
           let played = options.first(where:{ $0.move == move }) {
            // A table that folds often can justify deviating from a textbook
            // opening band. Never label a higher estimated return a clear loss.
            let steal = hero >= 2 && aggressive(best.move) && best.value > 0.25 && outlook.samples >= 256
            switch band {
            case .outside:
                if move.kind == .fold { return steal && clear ? Plan(.close,best.move) : keep }
                if steal && (best.move == move || !clear) && played.value > 0 { return keep }
                if steal && clear { return Plan(.adjust,best.move) }
                if played.value > 0 { return keep }
                let clearFold = -played.value > max(meaningful,played.margin)
                return Plan(clearFold || risk(move) > 700 ? .adjust : .close,.init(.fold))
            case .core:
                if move.kind == .fold {
                    if benchmark.value > 0 { return Plan(.adjust,standard) }
                    return clear ? Plan(.adjust,best.move) : Plan(.close,standard)
                }
                if move.kind == .call {
                    return benchmark.difference > -benchmark.margin ? Plan(.close,standard) : keep
                }
                if total(move) > 500 && benchmark.difference > 0 {
                    return Plan(benchmark.difference > max(meaningful,benchmark.margin*1.25) ? .adjust : .close,standard)
                }
                if total(move) <= 400 && !clear { return keep }
            case .fringe:
                if move.kind == .call && benchmark.difference > 0 { return Plan(.close,standard) }
                if move.kind == .fold && !clear { return keep }
            }
        }
        if street == 5 {
            let river = riverStrength
            if (river == .unbeatable || river == .boardLocked) && move.kind == .fold {
                return Plan(.adjust,aggressive(best.move) && river == .unbeatable ? best.move : passive)
            }
            if river == .boardLocked { return keep }
            if river == .unbeatable && best.move.kind == .fold { return keep }
        }
        if best.move == move || best.difference < 0.025 { return keep }
        if let e = outlook.closingEquity, let price,
           !aggressive(move), !aggressive(best.move), abs(e-price) < 0.03 {
            return Plan(.close,best.move)
        }
        if clear { return Plan(.adjust,best.move) }
        if best.difference >= meaningful { return Plan(.close,best.move) }
        return keep
    }

    func strengthLabel() throws -> String {
        if street == 0 { return handClass }
        let category = try Rank.evaluate(turn.hole+turn.board)/1_000_000
        let ranks = turn.board.map { $0%13 }
        let holes = turn.hole.map { $0%13 }
        let paired = Set(ranks).count < ranks.count
        if category == 1 {
            if paired { return "公共牌一对" }
            if holes[0] == holes[1] { return holes[0] > ranks.max()! ? "超对" : "口袋对子" }
            if holes.contains(ranks.max()!) { return "顶对" }
            if holes.contains(ranks.min()!) { return "底对" }
            return "中对"
        }
        if category == 3 && holes[0] == holes[1] { return "暗三条" }
        if category == 2 && paired { return "两对，牌面有对" }
        return Cards.categories[category]
    }

    var facing: String {
        let remaining = ledger.queue.dropFirst().count
        if let seat = aggressor, turn.cost > 0 {
            let prefix = ActionLedger.seats[seat] + "（" + profile(at:seat).label + "）"
            let amount = SixMaxSession.amount(turn.high) + " BB"
            let last = turn.actions.lastIndex { $0.position == ActionLedger.seats[seat] }
            let situation = turn.stacks[seat] == 0 ? "全下到 " :
                last.map { turn.actions[$0].kind == .bet } == true ? "下注 " : "加到 "
            let callers = turn.actions.dropFirst((last ?? turn.actions.count)+1).filter { $0.kind == .call }.map(\.position)
            let follow = callers.isEmpty ? "" : "，" + callers.joined(separator:"、") + " 已跟注"
            return prefix + situation + amount + follow + "。"
        }
        if remaining == 0 {
            return turn.cost == 0 ? "你过牌就能结束本轮下注。" : "跟注即可结束本轮下注。"
        }
        return "本轮后面还有 \(remaining) 人要行动。"
    }

    func context(strength:String) throws -> String {
        if let band = openingBand {
            let count = ledger.queue.dropFirst().count
            let note = count == 1 ? "只剩大盲尚未行动" : "身后还有 \(count) 人"
            let intro = "轮到 \(position) 时还没人入池，\(note)。"
            switch band {
            case .core: return intro + "\(handClass) 落在这个位置的常规开池范围内，可以主动争夺盲注。"
            case .fringe: return intro + "\(handClass) 在开池边界附近。后位越常再加注，边缘牌越难看到便宜的翻牌。"
            case .outside:
                let weak = handClass.hasSuffix("o") ? "非同花，击中一对后也常遇到更好的踢脚" : "在这个位置偏松，入池后容易面对更强的范围"
                return intro + "\(handClass) \(weak)。"
            }
        }
        if street == 0 {
            let callers = turn.actions.filter { $0.kind == .call }.count
            let table = turn.high <= 100 ? (callers > 0 ? "前面已有 \(callers) 人跟入。" : "前面无人入池。") : facing
            let cost = turn.cost == 0 ? "你已经投了大盲，可以免费过牌看翻牌。" :
                "你在 \(position) 持 \(handClass)，有效筹码为 \(SixMaxSession.amount(effective)) BB。"
            return table + cost
        }
        if street == 5 {
            switch riverStrength {
            case .boardLocked: return "公共牌已经组成所有人都无法超越的五张。留下的玩家只能平分各自有资格争夺的底池。"
            case .unbeatable: return "你的\(strength)在这张河牌上没有更强的对手组合，最多被平分。" + facing
            case .playsBoard: return "你的两张底牌都不能改善公共牌，仍有对手组合能超过牌面。" + facing
            case .ordinary: break
            }
        }
        let mine = strength == "公共牌一对" ? "这一对人人都有，你的底牌只提供踢脚。" : "你现在是\(strength)。"
        let draw = try drawCards()
        let count = draw.flush.union(draw.straight).count
        var note = ""
        if count > 0 {
            let label = draw.flush.isEmpty ? "成顺" : draw.straight.isEmpty ? "成花" : "成顺或成花"
            note = "未知 \(50-street) 张中，有 \(count) 张能让你下一张\(label)，并不保证获胜。"
        } else if rivals.count > 1 && turn.cost > 0 {
            note = "要独赢底池，必须超过其余 \(rivals.count) 人。"
        }
        return facing + mine + note
    }

    func suggestion(plan:Plan,outlook:SixMaxOutlook) -> String {
        let pick = plan.move
        if street == 5 && riverStrength == .boardLocked {
            if move.kind == .fold { return "跟注保留分池资格，弃牌会放弃已经可以分到的筹码。" }
            return "保留分池资格就好。加注不能让你在摊牌时独赢。"
        }
        let share = outlook.showdownShare
        let candidate = outlook.alternatives.first { $0.move == pick }
        let through = candidate?.foldThrough.map { pct($0,0) } ?? ""
        if let candidate, foldDependent(candidate,outlook:outlook) {
            return "模拟中约 \(through) 的对局会直接收池，收益很依赖对手弃牌。换成经常跟注的对手，先缩小尺度或放弃这次诈唬。"
        }
        if let band = openingBand {
            if pick.kind == .call {
                return "这桌模拟中，跟入能留住更多较弱的牌。面对频繁加注的盲位，仍可用常规开池尺度争取主动。"
            }
            if pick.kind == .fold {
                if hero == 4 { return "小盲已投入，别为了保住这半个盲注继续补钱。面对大盲加注时，这手牌很难继续。" }
                if hero >= 2 { return "位置靠后有利，但这手牌被跟注后较难打。等盲位有明显的过度弃牌倾向，再尝试偷盲。" }
                return "把这类边缘牌留到更靠后的位置再评估，前位少用它跟入或开池。"
            }
            if band == .outside && aggressive(pick) {
                return "这手牌超出常规开池范围，但模拟中约 \(through) 的对局能直接收盲。若盲位开始频繁跟注，就收紧范围。"
            }
            if move.kind == .call {
                return "主动开池能直接收盲，也能让入池者先付出代价。可试试\(label(pick))。"
            }
            if total(move) > 500 && pick != move {
                return "这次为争夺盲注投入较多。改为\(label(pick))，保留后续调整的空间。"
            }
            if band == .fringe { return "先观察两位盲注玩家的反应。若他们频繁再加注，就少用这类牌开池。" }
            return "模拟中约 \(through) 的对局能直接收盲。被跟注也有牌力支撑，提前规划对手再加注时怎么应对。"
        }
        if pick.kind == .fold {
            if let equity = outlook.closingEquity, let price {
                return "估计权益比保本线低 \(fmt(max(0,price-equity)*100,1)) 个百分点。只有对手也常拿更弱的牌这样下注，才值得重新考虑跟注。"
            }
            if street > 0 && rivals.count > 1 && share < 0.25 {
                return "按当前对手范围，一起看到摊牌时你平均只占 \(pct(share,1))。不要只盯着最初下注的人，其他玩家也在争池。"
            }
            if let a = aggressor, profile(at:a).width <= 85 {
                return "这位对手通常用较强的牌入池。不要把已经投入的筹码当成继续跟注的理由。"
            }
            if street == 5 { return "河牌没有改善机会。先数对手可能用来诈唬的组合，数量不够就弃牌。" }
            return "现在弃牌无需再投入。若要跟注，先确定哪些后续牌值得继续，避免只为看下一张而付费。"
        }
        if pick.kind == .check {
            if street == 0 { return "大盲可以直接看翻牌。只有能从更弱的牌取值或让足够多人弃牌时，才考虑加注。" }
            if street == 5 && riverStrength == .playsBoard {
                return "你的底牌没改善公共牌。下注若只留下能超过牌面的对手，就失去了争取平分的机会。"
            }
            if street == 5 && ledger.queue.count == 1 { return "过牌即可摊牌。下注前先找出能跟注的更弱手牌，找不到就保留摊牌价值。" }
            if rivals.count > 1 { return "先过牌控制底池。多人底池里，一次下注很难让所有更强的牌都弃掉。" }
            return ledger.queue.count == 1 ? "过牌可以免费看下一张。把筹码留给更有利的牌面。" :
                "先过牌看对手反应。面对小注和大注分开判断，别提前承诺跟到底。"
        }
        if pick.kind == .call {
            if street == 5 && riverStrength == .unbeatable { return "至少应跟注保留摊牌机会。若对手仍有后手，再考虑更弱的牌是否愿意跟加注。" }
            if !canReopen && turn.maxRaiseTo > turn.high && rivals.contains(where:{ turn.stacks[$0] > 0 }) {
                return "这次加注不足额，未重新开放加注权。只需比较跟注和弃牌。"
            }
            if let equity = outlook.closingEquity, let price {
                let edge = equity-price
                if abs(edge) < 0.03 { return "估计权益接近保本线。只要对手的下注范围稍有变化，跟注和弃牌的次序就可能互换。" }
                return "估计权益比保本线高 \(fmt(max(0,edge)*100,1)) 个百分点，跟完即可摊牌，不必再为下一轮预留筹码。"
            }
            if closingCall { return "跟完不再追加投入。多人全下时按主池和边池的获奖资格分别比较。" }
            if ledger.queue.count > 1 { return "跟注可以保留较弱的对手。身后仍有人能行动，若再被加注，需要重新算价格。" }
            return "跟注能把底池控制在当前价格，避免加注只让更强的组合继续。"
        }
        if street == 0 {
            if total(pick) >= effective {
                return "此处已经打到有效筹码上限。模拟直接收池的概率约为 \(through)，其余情况主要看摊牌时能分回多少。"
            }
            if aggressive(move) && pick == move {
                return "若对手没有弃牌，先看后手相对底池还有多深，再决定是否愿意面对下一次加注。"
            }
            return "这个尺度在模拟中能以约 \(through) 的概率直接收池。对手再加注时，重新比较剩余筹码和跟注价格。"
        }
        if street == 5 && riverStrength == .unbeatable {
            return "这是价值下注的机会。可以试试\(label(pick))，目标是让次强的成牌愿意付钱。"
        }
        if let rate = candidate?.foldThrough {
            if share < 0.42 {
                let need = Double(risk(pick))/Double(turn.pot+risk(pick))
                if rivals.contains(where:{ turn.stacks[$0] == 0 }) {
                    return "有人已经全下，下注只能对还持有筹码的对手施压，主池仍要比牌。"
                }
                if rate > need {
                    return "这个尺度在模拟里让所有对手直接弃牌的概率约为 \(through)，高于纯诈唬所需的 \(pct(need,1))。对手跟得更宽时要减少诈唬。"
                }
                return "这个尺度约有 \(through) 能直接收池，仍需靠被跟后的牌力补足收益。别把每次施压都延续到河牌。"
            }
            if share > 0.62 {
                if aggressive(move) && total(move) > total(pick) {
                    return "对当前范围有牌力优势。把金额降下来，给更弱的牌留下跟注空间。"
                }
                return "对当前范围有牌力优势。这个尺度约有 \(pct(1-rate,0)) 会遇到跟注或加注，重点是让更弱的牌付钱。"
            }
        }
        return street == 5 ? "河牌不用防听牌。先确认是否还有更弱的牌愿意跟，或有更强的牌会弃。" :
            "这个尺度兼顾取值和保护。被跟注后，留意哪些新牌会使对手的顺子或同花听牌完成。"
    }

    func mathNote(outlook:SixMaxOutlook) -> String? {
        let amount = SixMaxSession.amount
        if aggressive(move) {
            let extra = risk(move)
            let cap = total(move) > effective ? "超过有效筹码的部分无人能跟。" : ""
            if rivals.contains(where:{ turn.stacks[$0] == 0 }) {
                return "最多再投入 \(amount(extra)) BB。有人已全下，无法靠其他人弃牌直接赢下主池。"
            }
            let size = Double(min(total(move),effective)-turn.high)/Double(turn.pot+turn.cost)
            let label = turn.high == 0 ? "下注占底池" : "加注增量占跟后底池"
            guard let item = outlook.alternatives.first(where:{ $0.move == move }), let rate = item.foldThrough else { return nil }
            if extra > turn.pot*2 || total(move) > effective {
                let contested = (item.value-rate*ledger.pot)/max(1e-8,1-rate)
                let note = Double(outlook.samples)*(1-rate) >= 25 ? "有对手继续时，平均净收益 \(signed(contested))。" : "对手继续时的样本较少。"
                return "最多再投入 \(amount(extra)) BB。模拟直接收池 \(pct(rate,1))。" + note + cap
            }
            let target = Double(extra)/Double(turn.pot+extra)
            if outlook.showdownShare < 0.42 && openingBand == nil {
                return "若这笔 \(amount(extra)) BB 的投入只靠对手弃牌回本，需 \(pct(target,1)) 的直接收池率。模拟约为 \(pct(rate,1))。"
            }
            return "\(label) \(pct(size,0))。本次最多再投入 \(amount(extra)) BB。" + cap
        }
        if let price {
            let pool = amount(eligibleAfterCall)
            let cost = amount(turn.cost)
            let excluded = turn.pot + turn.cost - eligibleAfterCall
            let excess = excluded > 0 ? "另有 \(amount(excluded)) BB 超过可争上限。" : ""
            let math = "\(cost) ÷ \(pool) = \(pct(price,1))。"
            if let equity = outlook.closingEquity {
                let share = equity > 0 && equity < 0.0005 ? "不足 0.1%" : "约为 " + pct(equity,1)
                return "跟注保本权益 \(math)对估计范围的权益\(share)。" + excess
            }
            if openingBand != nil { return "本次跟入需 \(cost) BB。开池参考范围按位置划分，实际表现还取决于身后玩家。" }
            let caveat = closingCall ? "多人分池按各层资格计算。" : "后续仍可能投入，这个比例只反映当前价格。"
            return "跟注占可争底池的比例为 \(math)" + excess + caveat
        }
        if street == 0 { return nil }
        return "假设目前的对手都留到摊牌，平局按人数分摊，估计权益约为 \(pct(outlook.showdownShare,1))。"
    }
}
