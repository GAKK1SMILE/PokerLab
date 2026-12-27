import Content
import PokerCore
import Foundation

public struct Diagnostic: Sendable {
    public let options: [String], correct: String
    public init(route: String) {
        let choices: [String]
        switch route {
        case "R01": choices = ["只计一次，未知牌分母减少两张","按两个牌型计两次，分母不变","重叠牌不计，分母减一"]
        case "R02": choices = ["盲注留在底池，跟注补差，超出匹配额的部分退回","跟注时再交一次盲注","超出匹配的投入进入主池"]
        case "R03": choices = ["权重是合法组合数乘参与率","每一格都代表同样多的手牌","半频率只能按整格估计"]
        case "R04": choices = ["盲位提高待匹配额会让原跟注者重新作决定","任一盲位跟注都重开加注权","所有盲位都弃牌会重新轮到跟注者"]
        case "R05": choices = ["还需位置、各尺度的响应与后续支付","平均权益高的一方一定下大注","强牌多的一方一定全范围下注"]
        case "R06": choices = ["前一街行动对各个组合的筛选不同","转牌相同就共用一份范围","前一街过牌完全不携带信息"]
        case "R07": choices = ["还需匹配节点和所有合法动作的 EV","5% 等价于损失 95% 底池","选高频动作就不会损失收益"]
        case "R08": choices = ["全部下注、价值权重、空气候选总量","所有发到的牌、所有下注、价值权重","三个比例都除以价值手数"]
        case "R09": choices = ["频率相同，5 次机会的区间更宽","比例相同，判断信心应相同","越少样本越能代表稳定策略"]
        default: choices = ["先复原可见历史，只比较同口径动作，标出缺口","先看最后输赢再选关键街道","按结果推断对手当时的完整范围"]
        }
        var random = DealRandom(UInt32(route.utf8.reduce(11) { $0*7+Int($1) }))
        correct = choices[0]; options = random.shuffle(choices)
    }
}

public extension Generator {
    static func capstone(_ route: Route, catalog: Catalog, seed: UInt32, variant: Bool = false) throws -> Exercise {
        let targets = ["R01":"A103","R02":"F107","R03":"B103","R04":"B306","R05":"C104","R06":"C305","R07":"D307","R08":"D206","R09":"E108","R10":"F207"]
        guard let l = catalog.level(targets[route.id] ?? "") else { throw LabError("未识别的路线") }
        var w = Workshop(l,catalog:catalog,seed:seed,transfer:true,variant:variant)
        w.q.routeID = route.id
        w.q.title = route.title+" · 迁移"
        w.q.task = route.exitTask
        w.q.street = "跨街"
        w.q.basis = "跨技能综合题 · 只按当前数据和列出的条件模型核对，开放笔记不自动评分。"
        try w.routeCase(route.id)
        try w.q.finish()
        w.q.key = route.id+"|"+w.q.key
        return w.q
    }
}

extension Workshop {
    mutating func routeCase(_ route: String) throws {
        switch route {
        case "R01":
            try drawUnion(frozen:true)
            q.fields = []; q.dead = []
            let visible = q.hero+q.board
            let hand = cards(3,excluding:visible)
            q.other = [hand[0],hand[v ? 2 : 1]]
            let hidden = try Rank.outs(visible), known = try Rank.outs(visible,dead:q.other)
            let first = hidden.straight.union(hidden.flush), second = known.straight.union(known.flush)
            let o = try Odds.calculate(.init(hero:q.hero,board:q.board,range:[Combo(q.other[0],q.other[1])]))
            q.variation = "只替换一张已亮出的对手底牌"
            q.condition = "先假定对手暗牌，只求下一张成顺或成花的概率。再按亮出的两张底牌重算，并比较两张发完后的底池权益。"
            q.lines = ["明牌后程序枚举得到胜 \(fmt(o.counts.win))、平 \(fmt(o.counts.tie))、负 \(fmt(o.counts.loss))。"]
            q.percent("未见对手时命中率",Double(first.count)/47)
            q.percent("亮牌后命中率",Double(second.count)/45); q.percent("明牌发完的权益",o.equity)
            q.explain("下一张达标与最终获池份额是不同的事件","所有成牌都锁定胜利","转河同时发出时重叠补牌要算两遍",[
                "未知视角 \(first.count)/47，已知视角 \(second.count)/45。亮出的牌同时影响候选集合和分母。",
                "990 种合法转河按胜 1 平 0.5 计，得到 \(pct(o.equity,5))。没有补成时也可能赢，补成时也可能被反超。"
            ])
        case "R02":
            let short = amount(12...33), middle = short+amount(7...19), tall = middle+amount(8...28)
            let cost = amount(4...Int(middle-2)), q1 = rate(2...9), q2 = rate(4...14), rake = v ? 0.05 : 0.03
            let pool = try MathModel.sidePots([short,middle,tall])
            let main = pool.pots[0].amount, side = pool.pots[1].amount
            let gross = q1*main+q2*side-cost
            let net = q1*(main-MathModel.rake(main,rate:rake,cap:3))+q2*(side-MathModel.rake(side,rate:rake,cap:3))-cost
            q.variation = "只改每池抽水比例"
            q.condition = "甲已全下 \(bb(short))、丙推出 \(bb(tall))。你是乙，已投 \(bb(middle-cost))，最多投到 \(bb(middle))。若跟注打光，主池权益 \(pct(q1))，边池权益 \(pct(q2))。"
            q.lines = ["对照模型各池单独抽 \(pct(rake))，每池封顶 3 BB，向下取整至 0.01 BB。"]
            q.number("主池",main); q.number("边池",side); q.number("丙应退",pool.refund[2])
            q.pick("争夺边池的玩家",["甲","乙","丙"],["乙","丙"])
            q.number("无抽水时跟注 EV",gross); q.number("分池抽水后跟注 EV",net)
            q.action("扣费后的选择",["跟注","弃牌"],[net,0],model:"分池抽水")
            q.explain("分池权益分别乘可获净池，再扣一次新增成本","主池和边池使用同一权益","把丙全部投入都分入边池",[
                "主池 3 × \(fmt(short))，边池 2 × \(fmt(middle-short))，剩余退回丙。乙只需再投入 \(bb(cost))。",
                "无抽水跟注净额 \(signed(gross))，扣除逐池费用后 \(signed(net))。"
            ])
        case "R03":
            let left = ChartBook.opening("CO"), right = ChartBook.opening("BTN")
            let choices = candidates(8,upper:55,including:[20...28,32...39,41...51])
            try compareCharts(left,right,choices,open:true)
            q.variation = "只改变跛入位置，重新匹配隔离表"
            let limper = v ? "UTG" : "HJ"
            q.lines.append("下一局仅 "+limper+" 跛入，轮到 BTN。可选表是 BTN 首入、BTN 对 UTG 跛入、BTN 对 HJ 跛入。")
            q.choose("选可用节点表",["BTN 首入","对 UTG 跛入","对 HJ 跛入"],"对 "+limper+" 跛入")
            q.pick("原首入表不能直接回答哪些动作",["隔离加注","跟着跛入","无人入池时加到 2.5 BB"],["隔离加注","跟着跛入"])
            q.steps.append("有人已跛入后，不能用首入频率回答跟入或隔离问题。此处需选择对 \(limper) 跛入的表。")
        case "R04":
            let open = amount(4...8)/2, squeeze = 4*open+amount(1...4)
            let short = open+(v ? open-1 : 0.5)
            q.variation = "只让短码全下的增量达到上次完整加注幅度"
            q.condition = "CO 开到 \(bb(open))，BTN 冷跟，SB 弃，BB 挤压至 \(bb(squeeze))。其余人已弃。按表取主动作。随后改为 BB 仅能全下至 \(bb(short))。"
            q.columns = ["本地响应表 · 深筹码","弃牌","跟注","再加"]
            q.rows = [["CO 面对挤压","80%","20%","0%"],["BTN 面对挤压且 CO 弃","30%","60%","10%"]]
            q.pick("深筹码行动顺序",["BTN","BB","CO"],["CO","BTN","BB"],kind:.ordered,empty:false)
            q.choose("深筹码 CO 主动作",["弃牌","跟注","再加"],"弃牌")
            q.choose("深筹码 BTN 后续主动作",["弃牌","跟注","再加"],"跟注")
            q.number("短码全下后 CO 再跟的金额",short-open)
            q.choose("面对短码，CO 能否再加",["可以","不够完整增量"],short-open >= open-1 ? "可以" : "不够完整增量")
            q.choose("CO 只跟后本街是否结束",["结束","还需 BTN 响应"],"还需 BTN 响应")
            q.explain("按历史先后核对待匹配额与上次完整增量","全下总能重开加注权","开池者一跟其他玩家自动跟入",[
                "普通挤压后先问 CO，再问 BTN。题表对应主动作为弃、跟。",
                "短码相对开池多投 \(bb(short-open))。比较原增量 \(bb(open-1))，未完整也要补差或者弃牌。"
            ])
        case "R05": try routeFlop()
        case "R06": try routeRunouts()
        case "R07":
            try simplifyTree()
            let game = try crossingGame(), x = rate(), y = rate()
            let gains = game.deviations(x,y)
            q.variation = "把固定对手换为可按尺度最佳回应的对手"
            q.lines += ["另核验零和博弈。行方上、下两行的净收益分别为 \(game.top)、\(game.bottom) BB。当前取上 \(pct(x))、取左 \(pct(y))。",
                        "独立报告匹配检查。目标是 100 BB、同一翻牌和同一范围，允许半池及满池。甲只含半池，乙范围不同，丙全匹配。"]
            q.number("行方偏离增益",gains.row); q.number("列方偏离增益",gains.column)
            q.pick("找出不能直接对比的报告",["甲","乙","丙"],["甲","乙"])
            q.steps += ["固定另一方，行方取最大行值、列方取最小列值。偏离增益为 \(bb(gains.row)) 和 \(bb(gains.column))。","甲缺满池动作，乙范围不匹配。"]
        case "R08":
            let p = amount(4...20)*4, b = p/2, n = amount(4...13)
            let first = Polar(pot:p,bet:b,value:n,air:n)
            let second = Polar(pot:p,bet:p*1.5,value:n,air:n*(v ? 0.75 : 0.25))
            q.condition = "单挑极化河牌，底池 \(bb(p))。\(fmt(n)) 份价值固定下注且必赢，\(fmt(n)) 份空气过牌 0、被跟必输，守方只跟弃。基准下注 \(bb(b))。"
            q.variation = "只调整第二种尺度下的可诈唬权重"
            q.lines = ["再将下注改为 \(bb(second.bet))，可用空气只有 \(fmt(second.air)) 份。"]
            q.percent("基准空气下注率",first.optimalRate); q.percent("基准跟注率",first.callRate)
            q.number("大注所需空气权重",second.required,"份")
            q.choose("大注是否仍有内部解",["有","没有"],second.feasible ? "有" : "没有")
            q.percent("大注下最优空气下注率",second.optimalRate); q.percent("大注下最优跟注率",second.callRate)
            q.explain("每次先检查所需权重能否实现，再求最佳回应","只改尺度不会影响诈唬权重","无论候选多少都用同一防守频率",[
                "目标空气量为 VB/(P+B)。基准 \(fmt(first.required,5)) 份，跟注率 \(pct(first.callRate))。",
                "大注需 \(fmt(second.required)) 份。"+(second.feasible ? "可行，防守方的跟注率要让空气无差异。" : "供给不足，全部空气下注仍不足以支持跟注。防守全弃时空气必下。")
            ])
        case "R09": routeSample()
        case "R10": try routeReview()
        default: throw LabError("未知路线")
        }
    }
}

extension Workshop {
    mutating func routeFlop() throws {
        q.board = unpaired(3)
        let deck = cards(12,excluding:q.board)
        let pairs = (0..<6).map { Combo(deck[2*$0],deck[2*$0+1]) }
        q.condition = "同一翻牌，100 BB。甲为有位置进攻者，乙是无位置跟注者。单加注线路 BTN 开到 2.5、BB 跟。再加注线路 CO 开到 2.5、BTN 加到 8、CO 跟，双盲弃。各给一份局部到达范围。强牌定义为两对或更强。"
        q.variation = "只改小注下的弃牌概率"
        q.columns = ["线路","甲","乙","联合权重","甲权益"]
        var steps = [String]()
        for i in 0...1 {
            let left = Array(pairs[i...(i+1)])
            let right = Array(pairs[(i+3)...(i+4)])
            var total = 0.0, a = 0.0, b = 0.0, equity = 0.0
            let title = i == 0 ? "单加注" : "再加注"
            for h in left { for c in right where !h.conflicts(c.cards) {
                let w = amount(1...4)
                let o = try Odds.calculate(.init(hero:h.cards,board:q.board,range:[c]))
                q.rows.append([title,h.text,c.text,fmt(w),pct(o.equity,6)])
                total += w; equity += w*o.equity
                if try Rank.evaluate(h.cards+q.board)/1_000_000 >= 2 { a += w }
                if try Rank.evaluate(c.cards+q.board)/1_000_000 >= 2 { b += w }
            }}
            if total == 0 { throw LabError("学生用例没有相容的牌对") }
            q.percent(title+" · 甲平均权益",equity/total)
            q.percent(title+" · 甲强牌占比",a/total); q.percent(title+" · 乙强牌占比",b/total)
            steps.append(title+" 的分母 \(fmt(total))。甲平均权益 \(pct(equity/total,5))，乙为补数。双方强牌占比 \(pct(a/total))、\(pct(b/total))。")
        }
        let p = 17.5, f = rate(1...12)+(v ? 0.25 : 0)
        let raw = rate(), small = rate(), large = rate()
        q.lines = ["只在再加注池中，另给定一手候选。过牌权益 \(pct(raw))，随后过牌到底。下半池时乙弃 \(pct(f))，满池时乙弃 40%。被跟后的权益分别 \(pct(small)) 与 \(pct(large))。无加注。"]
        q.action("候选牌的最优路线",["过牌","半池","满池"],[p*raw,MathModel.bet(p,p/2,fold:f,called:small),MathModel.bet(p,p,fold:0.4,called:large)],model:"路线翻牌树")
        q.pick("加入第三家后必须重新核对",["相容范围和权益","顺序与响应树","当前投入与底池","牌型高低规则"],["相容范围和权益","顺序与响应树","当前投入与底池"])
        q.explain("平均权益、强牌密度和行动价值需分开计算","强牌多就一定应该满池下注","增加第三方只需将权益除以二",steps+["再加注后底池 8 × 2 + 1.5 = 17.5 BB。各档按弃牌与跟注净额加权。"])
    }

    mutating func routeRunouts() throws {
        var picked = [Int]()
        for _ in 0..<45 {
            let board = unpaired(4)
            let old = try Rank.nuts(board:board).hands
            var blank: Int?, changed: Int?
            for card in r.shuffle(Cards.remaining(board)) {
                let oldLive = Set(old.filter { !$0.conflicts([card]) }.map(\.key))
                let next = try Rank.nuts(board:board+[card])
                if oldLive == Set(next.hands.map(\.key)) { blank = card }
                else if oldLive.isDisjoint(with:next.hands.map(\.key)) { changed = card }
                if let blank, let changed { picked = board+[blank,changed]; break }
            }
            if !picked.isEmpty { break }
        }
        guard !picked.isEmpty else { throw LabError("未找到一组可比较的河牌") }
        q.board = Array(picked.prefix(4)); q.hero = cards(2,excluding:picked)
        let common = weightRange(3,excluding:picked+q.hero)
        let blocker = cards(1,excluding:picked+q.hero)[0]
        let range = common+[Combo(picked[5],blocker,2)]
        let p = amount(7...17)*2, target = v ? 0.5 : 1
        let stack = p+3*amount(4...16)
        let plan = MathModel.plan(p,stack,fraction:target)
        q.variation = "只改变河牌目标全下比例"
        q.condition = "转牌底池 \(bb(p))，有效后手 \(bb(stack))。假设跟注，目标河牌可推 \(pct(target)) 底池，允许连续筹码。河牌前对手范围 "+rangeLine(range)+"。"
        q.number("理论转牌下注",plan.turn)
        q.columns = ["河牌","组合","权重","跟推率","你的权益"]
        var details = ["转牌额 (S−fP)/(1+2f) = \(bb(plan.turn))，河牌池 \(bb(plan.riverPot))，余 \(bb(plan.behind))。"]
        for i in 4...5 {
            let river = picked[i], visible = q.board+[river]
            let live = range.filter { !$0.conflicts(visible) }
            let calls = live.map { _ in rate() }
            let equities = try live.map { try Odds.calculate(.init(hero:q.hero,board:visible,range:[$0])).equity }
            let tree = try ResponseTree(pot:plan.riverPot,size:plan.behind,equity:equities,weights:live.map(\.weight),calls:calls)
            for j in live.indices { q.rows.append([Cards.label(river),live[j].text,fmt(live[j].weight),pct(calls[j]),pct(equities[j])]) }
            let options = ["过牌","推注"]
            q.oneOf(Cards.label(river)+" 河牌选择",options,abs(tree.check-tree.bet)<1e-8 ? options : [tree.check > tree.bet ? "过牌" : "推注"])
            details.append(Cards.label(river)+(i == 4 ? " 未改变原坚果集合" : " 形成新的坚果组合")+"。相容 \(live.count) 组，过牌 \(bb(tree.check))，推注 \(bb(tree.bet))。")
        }
        q.lines = ["两个互斥的河牌分支，表中已移除冲突组合。对手面对推注只跟或弃，你过牌即摊牌。"]
        q.explain("先解筹码增长，再按不同河牌各自的合法范围算 EV","对所有河牌套用同一转牌权益","河牌池只增加一份转牌下注",details)
    }
    mutating func routeSample() {
        let p = amount(8...23)*2, b1 = p/2, b2 = p
        let n = r.int(5...19), x = r.int(1...n), m = r.int(9...37), y = r.int(0...m)
        let plus = v ? 4 : 0
        let a = Double(x+plus)/Double(n+plus), b = Double(y)/Double(m)
        let interval = MathModel.wilson(x+plus,n+plus)!
        let ev1 = MathModel.bluff(p,b1,a), ev2 = MathModel.bluff(p,b2,b)
        q.variation = "只在目标线路增添四次成功记录"
        q.condition = "同一玩家、同一牌面族。只研究 BB 对 BTN 在单加注池的翻牌弃牌。底池 \(bb(p))，纯诈唬被跟即输，备选是放弃。"
        q.columns = ["发起方 / 防守方","尺度","弃牌","机会"]
        q.rows = [["BTN / BB","半池",String(x+plus),String(n+plus)],["CO / BB","半池","6","7"],["BTN / SB","满池","3","4"],["BTN / BB","满池",String(y),String(m)]]
        q.lines = ["半池 95% Wilson 下界 = [p̂+z²/(2n)−z√(p̂(1−p̂)/n+z²/(4n²))]/(1+z²/n)，z=1.96。严格超过保本才认可稳健优势。"]
        q.percent("半池样本弃牌率",a); q.percent("半池 Wilson 下界",interval.lowerBound)
        q.number("用点估计固定模型算半池 EV",ev1); q.number("满池 EV",ev2)
        q.choose("半池是否全区间支持严格盈利",["支持","证据不足"],interval.lowerBound > b1/(p+b1) ? "支持" : "证据不足")
        q.explain("用相同位置和尺度的机会作分母，并单列抽样区间","位置不同也可直接并入分母","收益点估计为正就证明对手稳定过弃",[
            "半池 \(x+plus)/\(n+plus)，Wilson 区间 \(pct(interval.lowerBound,4)) 至 \(pct(interval.upperBound,4))。门槛 \(pct(b1/(p+b1)))。",
            "按点估计，半池 \(signed(ev1))，满池 \(signed(ev2))。区间仍触及保本线时应保留基准并收集同口径数据。"
        ])
    }
    mutating func routeReview() throws {
        let d = cards(9), flop = Array(d[2...4]), turn = flop+[d[5]], end = turn+[d[6]]
        q.hero = Array(d.prefix(2))
        let open = amount(4...8)/2, lead = amount(2...6), second = amount(5...11), bet = amount(7...29)
        let p = 2*(open+lead+second)+0.5, f = v ? 0.10 : 0.60
        q.variation = "只更改河牌固定弃牌率"
        q.condition = "隐藏结局。BTN 是你，100 BB，无抽水，未行动座位均弃。盲评原记录，只评可核算的金额和假设。"
        q.frames = [Frame("翻前","BTN 开到 \(bb(open))，SB 弃，BB 跟入。"),
                    Frame("翻牌","BB 过，BTN 下注 \(bb(lead))，BB 跟。",flop),
                    Frame("转牌","BB 过，BTN 下注 \(bb(second))，BB 跟。",turn),
                    Frame("河牌","BB 过。基准方案假定过牌摊牌净收益为零。另按零权益诈唬模型比较下注 \(bb(bet))，对手弃 \(pct(f))。",end)]
        q.lines = ["这里只评给定的简化模型，未提供真实范围。请在笔记里按街写下实际调整还需要的证据。"]
        q.number("翻牌底池",open*2+0.5); q.number("河牌下注前底池",p)
        q.pick("从行动记录无法确定",["翻牌跟注额","BB 暗牌","真实跟注范围","河牌下注前底池"],["BB 暗牌","真实跟注范围"])
        q.action("零权益模型的河牌回应",["下注","过牌"],[MathModel.bluff(p,bet,f),0],model:"河牌纯诈唬")
        q.percent("弃牌率低于多少时应撤回诈唬",bet/(p+bet))
        q.explain("保留原始历史，条件收益和实际发牌结果分开看","后来看见底牌就能重判之前的选择","由跟注额确定对手全部手牌",[
            "翻牌池 \(bb(2*open+0.5))，之后每街分别增加两份下注，得到 \(bb(p))。",
            "风险 \(bb(bet))，要求弃牌率超过 \(pct(bet/(p+bet),5))。没有可靠的真实响应时不能把此模型外推为实战最优。"
        ])
        let opponent = Array(d.suffix(2))
        let a = try Rank.evaluate(q.hero+end), z = try Rank.evaluate(opponent+end)
        q.showdown = "回到原记录，BTN 过牌。BB 亮出 \(Cards.show(opponent))。"+(a == z ? "平分。" : a > z ? "你赢。" : "对手赢。")+"保留原决策时的信息集。"
    }
}
