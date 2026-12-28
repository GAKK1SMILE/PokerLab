import PokerCore

extension Workshop {
    mutating func pureBluff() {
        let p = amount()*2, b = p*r.pick(t ? [0.75,1.25,1.5] : [0.25,0.5,1])
        let floor = b/(p+b)
        let f = change((floor*100).rounded()/100+Double(r.int(-12...12))/100,by:0.15)
        let ev = MathModel.bluff(p,b,f)
        q.condition = "河牌底池 \(bb(p))，你准备下注 \(bb(b))。已知对手以 \(pct(f)) 弃牌，否则跟注。你摊牌必输，过牌收益为 0。"
        q.number("下注净收益",ev)
        q.action("选择收益较高的行动",["下注","过牌"],[ev,0],model:"河牌纯诈唬")
        q.explain("按弃牌赢原池、被跟输下注分支加权","被跟后损失整个最终底池","用抓诈跟注门槛当弃牌率",[
            "弃牌分支贡献 \(signed(f*p))，跟注分支贡献 \(signed(-(1-f)*b))。",
            "EV = \(pct(f)) × \(fmt(p)) − \(pct(1-f)) × \(fmt(b)) = \(signed(ev))。保本弃牌率为 \(pct(floor))。"
        ])
    }

    mutating func exploitRiver() throws {
        if id == "E303" { return pureBluff() }
        if id == "E306" { return try riverSkills() }
        let p = amount(6...28)*2, b = p*r.pick([0.25,0.5,0.75,1,1.25])
        switch id {
        case "E301":
            q.board = cards(4)
            let f = rate(1...14)+(v ? 0.25 : 0), global = rate(1...19)
            let full = abs(global-f) < 0.0001 || abs(global-(f+(v ? -0.25 : 0.25))) < 0.0001 ? 0.465 : global
            let conditional = MathModel.bluff(p,b,f)
            q.condition = "BTN 翻牌下注获跟，现在转牌底池 \(bb(p))，若再下 \(bb(b))，被继续必输，放弃得 0。"
            q.lines = ["全部转牌节点的平均弃牌率 \(pct(full))。当前牌面且已跟过翻牌的响应模型给出弃牌率 \(pct(f))。"]
            q.number("照搬全局率算出的收益",MathModel.bluff(p,b,full))
            q.number("按这条线路的收益",conditional)
            q.action("当前决策",["第二枪","放弃"],[conditional,0],model:"转牌纯诈唬")
            q.explain("用给定到达历史下的条件弃牌率","全局率可替代任何子组","把全局和条件弃牌率相乘",[
                "全局假设 \(signed(MathModel.bluff(p,b,full)))。当前线路 \(pct(f)) × \(fmt(p)) − \(pct(1-f)) × \(fmt(b)) = \(signed(conditional))。",
                "相同下注尺度，若面对的到达范围不同，调整也可能反转。"
            ])
        case "E302":
            let suits = r.shuffle([0,1,2,3]), low = r.sample(Array(0...9),6)
            q.hero = [low[0]+suits[0]*13,low[1]+suits[0]*13]
            q.board = [low[2]+suits[0]*13,low[3]+suits[0]*13,low[4]+suits[1]*13,low[5]+suits[2]*13]
            let strong = Combo(12+suits[0]*13,11+suits[0]*13)
            let initial = [strong]+weightRange(4,excluding:q.hero+q.board+strong.cards)
            var calls = initial.map { _ in rate(3...16) }
            calls[0] = v ? 1 : 0.2
            q.condition = "转牌同花听牌，底池 \(bb(p))。可过牌或下 \(bb(b))，对手只跟弃。无论过牌或被跟，河牌都过牌。"
            let tree = try response(p,b,initial,calls)
            q.percent("被跟后的权益",tree.calledEquity!)
            q.number("下注 EV",tree.bet)
            q.action("比较下注和过牌",["下注","过牌"],[tree.bet,tree.check],model:"转牌半诈唬")
            q.explain("对手继续范围要乘跟注率，过牌按原范围计价","过牌就失去所有河牌权益","成花时一定获胜",treeSteps(tree))
        case "E304":
            let value = amount(4...18), needed = value*b/(p+b)
            let mult = r.pick([0.5,1,1.5,2.0])+(v ? 0.25 : 0)
            let bluff = needed*mult, price = Price(pot:p,bet:b,equity:bluff/(bluff+value))
            q.condition = "极化河牌，底池 \(bb(p))，下注 \(bb(b))。纯抓诈牌只赢诈唬，价值权重 \(fmt(value))，诈唬权重 \(fmt(bluff,9))。按误差 0.000001 BB 内等值。"
            q.percent("抓诈权益",price.equity); q.number("跟注 EV",price.ev); q.call(price)
            q.explain("诈唬份额的分母是诈唬与价值之和","用诈唬与价值的比值直接作权益","只有对方一半以上为诈唬才可跟",reach(price))
        case "E305": try blockerCall(p,b)
        case "E307":
            let chance = rate(2...14)+(v ? 0.2 : 0)
            let ft = rate(), p2 = p+2*b, rb = p2*r.pick([0.5,0.75,1])
            let folds = [rate(2...10),rate(8...18)]
            let gain = folds.map { MathModel.bluff(p2,rb,$0) }
            let future = chance*max(0,gain[0])+(1-chance)*max(0,gain[1])
            let ev = ft*p+(1-ft)*(future-b)
            q.condition = "被跟必输的双街诈唬。河牌可放弃（0）或下注，转牌被跟后仅到达以下两种互斥牌类。"
            q.frames = [Frame("转牌","底池 \(bb(p))，下注 \(bb(b))，对手弃 \(pct(ft))。"),Frame("河牌条件","若转牌被跟，甲类概率 \(pct(chance))，乙类 \(pct(1-chance))。河牌下注 \(bb(rb))，各类弃牌率 \(pct(folds[0]))、\(pct(folds[1]))。")]
            for j in 0...1 {
                let names = ["下注","停止"]
                q.oneOf(j == 0 ? "甲类" : "乙类",names,abs(gain[j]) < 1e-9 ? names : [names[gain[j] > 0 ? 0 : 1]])
            }
            q.number("最优河牌计划下的转牌下注 EV",ev)
            q.explain("先在各河牌类别中取较优净额，再按到达条件回推","不管河牌类别都按平均频率开火","每到河牌重新扣两次转牌成本",[
                "河牌池 \(bb(p2))，两类下注分别 \(signed(gain[0])) 和 \(signed(gain[1]))。各与 0 比较后加权得到 \(bb(future))。",
                "回到转牌　\(pct(ft)) × \(fmt(p)) + \(pct(1-ft)) × (\(fmt(future)) − \(fmt(b))) = \(signed(ev))。"
            ])
        case "E308":
            let cut = r.int(10...60)+(v ? 8 : 0)
            let threshold = b/(p+b)
            let first = max(0.02,threshold-rate(1...4)), second = min(0.98,threshold+rate(1...6))
            let f0 = t ? first : second, f1 = t ? second : first
            let old = MathModel.bluff(p,b,f0), new = MathModel.bluff(p,b,f1)
            let keep = old > 0 ? new : 0
            let start = max(0,old)*Double(cut)
            let adjusted = start+Double(80-cut)*max(0,new)
            let same = start+Double(80-cut)*keep
            q.condition = "相同价格的 80 次纯诈唬机会，原池 \(bb(p))，下注 \(bb(b))，过牌收益 0，被跟必输。前 \(cut) 次对手弃 \(pct(f0,6))，其后改为 \(pct(f1,6))。两套响应已知。"
            q.lines = ["前段已采用最佳回应。比较后段沿用旧策略与立即按新参数重算，按理论期望结算。"]
            q.number("80 次都维持原打法的总额",same)
            q.number("随切换点调整的总额",adjusted); q.number("不调整的机会成本",adjusted-same)
            q.action("策略切换后本手怎么选",["诈唬","过牌"],[new,0],model:"河牌纯诈唬")
            q.explain("分段按各自真实模型比较，切换后重新取最佳回应","以一手摊牌结果决定何时调整","切换后仍用旧对手的弃牌率估值",[
                "前后每次诈唬净额分别 \(signed(old))、\(signed(new))。首段贡献 \(signed(start))。",
                "后段 \(80-cut) 次，维持时单次 \(bb(keep))，调整后单次 \(bb(max(0,new)))。总差 \(bb(adjusted-same))。"
            ])
        default: throw LabError(id)
        }
    }
    mutating func blockerCall(_ p: Double,_ b: Double) throws {
        for _ in 0..<120 {
            let d = unpaired(6), board = Array(d.prefix(5)), top = board.max { $0%13 < $1%13 }!
            let h0 = [(top+13)%52,d[5]], h1 = [h0[0],(d[5]+13)%52]
            let score = try Rank.evaluate(h0+board)
            guard score/1_000_000 == 1, try Rank.evaluate(h1+board) == score else { continue }
            let all = Cards.pairs(Cards.remaining(board+[h0[0]]))
            let legal = all.filter { !$0.conflicts(h0+h1) }
            let wins = try legal.filter { try Rank.evaluate($0.cards+board) < score }
            let losses = try legal.filter { try Rank.evaluate($0.cards+board) > score }
            let blocked = try all.filter { c in
                guard c.conflicts([h1[1]]), !c.conflicts(h0) else { return false }
                let other = try Rank.evaluate(c.cards+board)
                return t ? other > score : other < score
            }
            guard wins.count >= 4, losses.count >= 8, blocked.count >= 3 else { continue }
            let threshold = b/(p+2*b)
            let n = r.int(1...4), m = r.int(3...8)
            let range = r.shuffle(r.sample(wins,n)+r.sample(losses,m)+r.sample(blocked,3))
            q.hero = v ? h1 : h0; q.board = board
            let live = range.filter { !$0.conflicts(q.hero) }
            let o = try Odds.calculate(.init(hero:q.hero,board:board,range:range)), price = o.price(pot:p,bet:b)
            q.condition = "河牌底池 \(bb(p))，对手下 \(bb(b))。给定等权候选，先根据手牌重新过滤。"
            q.lines = ["原始候选　"+range.map(\.text).joined(separator:"、")]
            q.pick("与手牌冲突，应移除",range.map(\.text),range.filter { $0.conflicts(q.hero) }.map(\.text))
            q.number("抓诈跟注 EV",price.ev); q.call(price)
            q.explain("先移除冲突再重算分母，比较实际权益和价格","同点数不同花色时结论永远相同","阻断任何一手牌都能提升抓诈收益",[
                "余 \(live.count) 组，胜 \(fmt(o.counts.win))，负 \(fmt(o.counts.loss))。门槛 \(pct(threshold))。"
            ]+reach(price))
            return
        }
        throw LabError("没有生成同点数的合法阻断对照")
    }
}
