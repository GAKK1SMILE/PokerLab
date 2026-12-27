import PokerCore

extension Workshop {
    /// Stratification is restricted to lesson problems, never applied to the free calculator.
    mutating func riverInput(requireTie: Bool = false) throws -> [Combo] {
        for _ in 0..<100 {
            let dealt = cards(7)
            q.hero = Array(dealt.prefix(2)); q.board = Array(dealt.suffix(5))
            let mine = try Rank.evaluate(dealt)
            var win = [Combo](), tie = [Combo](), lose = [Combo]()
            let pool = Cards.pairs(Cards.remaining(dealt))
            let start = r.index(pool.count)
            for j in 0..<pool.count {
                let c = pool[(start+j) % pool.count]
                let score = try Rank.evaluate(c.cards+q.board)
                if mine > score { win.append(c) }
                else if mine == score { tie.append(c) }
                else { lose.append(c) }
                if win.count >= 10 && lose.count >= 10 && (!requireTie || tie.count >= 1) && j > 60 { break }
            }
            if win.count < 3 || lose.count < 4 || (requireTie && tie.isEmpty) { continue }
            var picks = r.sample(win,r.int(1...min(4,win.count))) + r.sample(lose,r.int(2...min(6,lose.count)))
            if requireTie || (!tie.isEmpty && r.index(3) == 0) { picks.append(r.pick(tie)) }
            let weighted = t || r.index(3) > 0
            return r.shuffle(picks).map { Combo($0.a,$0.b,weighted ? amount(1...4) : 1) }
        }
        throw LabError("无法生成符合分组要求的河牌，请换一个种子")
    }
    mutating func riverChoice() throws {
        var range = try riverInput(requireTie:t && id == "C402")
        let original = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
        let p = 2*amount(4...27), cap = 100-p/2
        var b = min(cap,p*r.pick([0.25,0.5,0.75,1,1.25]))
        if let critical = original.price(pot:p,bet:b).breakBet, critical <= cap, r.index(4) == 0 {
            // Use a terminating stake so display rounding cannot change the correct action.
            if abs(critical*100-(critical*100).rounded()) < 1e-8 { b = critical }
        }
        if v && id == "A204" { range[0].weight += 2 }
        if v && id == "C402" { b = b > p/2 ? (p*100/3).rounded()/100 : min(cap,p) }
        let odds = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
        let price = odds.price(pot:p,bet:b)
        q.condition = "单挑河牌，无抽水。下注前 \(bb(p))，对手下注 \(bb(b))，本街开始有效后手 \(bb(cap))。只跟或弃。"
        q.columns = ["对手底牌","相对权重"]; q.rows = range.map { [$0.text,fmt($0.weight)] }
        let win = odds.counts.win, tie = odds.counts.tie
        var steps = ["加权胜、平、负分别为 \(fmt(win))、\(fmt(tie))、\(fmt(odds.counts.loss))。权益 = (\(fmt(win)) + \(fmt(tie))/2) ÷ \(fmt(odds.counts.total)) = \(pct(odds.equity,4))。"]
        if id == "C402" {
            let mine = try Rank.evaluate(q.hero+q.board)
            let scores = try range.map { try Rank.evaluate($0.cards+q.board) }
            for k in 0..<2 {
                let names = range.indices.filter { k == 0 ? scores[$0] < mine : scores[$0] == mine }.map { range[$0].text }
                q.pick(k == 0 ? "你能赢的组合" : "与你平分的组合",range.map(\.text),names)
            }
            q.lines = ["其余组合计入输牌组。可留空。"]
        } else {
            q.percent("摊牌权益",odds.equity)
            let x = price.breakBet
            let reachable = x.map { $0 <= cap + 1e-8 } ?? false
            q.slider("保本下注额，超过后手或无有限值时拉到最右",min(x ?? cap,cap),cap,"BB")
            let options = ["后手内可到达","理论零点超出后手","没有有限零点"]
            q.choose("保本点",options,options[x == nil ? 2 : reachable ? 0 : 1])
            steps.append(x.map { "固定范围时 qP/(1−2q) = \(bb($0))。与后手 \(bb(cap)) 比较。" } ?? "权益至少一半，P 为正，正的有限下注都不能令跟注 EV 降到零。")
        }
        q.call(price)
        q.explain("平局计一半份额，跟注只扣新增投入","用胜率代替全部底池份额","把已投入的筹码再扣一次",steps+reach(price),
                  hint:"给每个组合比较最佳五张。权重乘以赢 1、平 0.5 或输 0 后相加。")
    }
}

extension Workshop {
    mutating func potMath() throws {
        switch id {
        case "A201":
            let opener = r.pick(["UTG","HJ"]), first = amount(8...17)/4
            let raised = first*2+amount(2...16)/2, paid = v ? 1.0 : 0
            let dead = v ? 0.5 : 1.5
            let pot = first+raised+dead+paid
            q.condition = "六人桌 100 BB，0.5/1 盲注。所有未提到的前位均弃牌。你是\(v ? "大盲" : "按钮位")，轮到你首次行动。"
            q.lines = ["\(opener) 开池到 \(bb(first))。"+(opener == "CO" ? "BTN" : "CO")+" 再加到 \(bb(raised))。"+(v ? "SB 弃牌。" : "双盲尚未行动。")]
            if opener == "CO" && !v {
                q.lines = ["HJ 开池到 \(bb(first))，CO 再加到 \(bb(raised))。双盲尚未行动。"]
            }
            q.number("行动前底池",pot)
            q.number("还需补入",raised-paid)
            q.number("你跟注后、别人行动前的底池",pot+raised-paid)
            q.explain("本街应匹配总额减自己的已付额","把加到的数额当作额外加注","弃牌者的盲注从底池中移走",[
                "原底池 = 0.5 + 1 + \(fmt(first)) + \(fmt(raised)) = \(bb(pot))。",
                "你已付 \(bb(paid))，补 \(bb(raised-paid))，新池 \(bb(pot+raised-paid))。"
            ])
        case "A202":
            let p = 2*amount(), ratio = r.pick([0.25,0.5,0.75,1,1.5,2])
            let nominal = p*change(ratio,by:0.5,limit:2)
            let behind = t ? p*r.pick([0.3,0.65,1.2]) : 2*p
            let b = min(nominal,behind), price = Price(pot:p,bet:b,equity:0)
            q.condition = "单挑河牌底池 \(bb(p))，对手推出 \(bb(nominal))，你还剩 \(bb(behind))。无抽水，未获匹配部分退回。"
            q.number("实际待跟",b); q.percent("保本权益",price.threshold)
            q.explain("待跟额除以跟后可争夺的底池","用名义投入计算未被覆盖的金额","跟注门槛等于下注占原池的比例",[
                "取有效下注 min(\(fmt(nominal)), \(fmt(behind))) = \(bb(b))。退回 \(bb(nominal-b))。",
                "跟后可争夺 \(bb(price.final))，跟注门槛 \(fmt(b))/\(fmt(price.final)) = \(pct(price.threshold))。"
            ])
        case "A203":
            var range = try riverInput(requireTie:true)
            let mine = try Rank.evaluate(q.hero+q.board)
            let scores = try range.map { try Rank.evaluate($0.cards+q.board) }
            let tieIndex = scores.firstIndex(of:mine)!, lossIndex = scores.firstIndex { $0 > mine }!
            if !t { range[lossIndex].weight += range[tieIndex].weight; range[tieIndex].weight = 0 }
            if v {
                let delta = t ? -range[tieIndex].weight : 1
                range[tieIndex].weight += delta; range[lossIndex].weight -= delta
            }
            let p = 2*amount(), b = amount()
            let o = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range)), price = o.price(pot:p,bet:b)
            q.condition = "单挑河牌，给定范围的加权胜 \(fmt(o.counts.win))、平 \(fmt(o.counts.tie))、负 \(fmt(o.counts.loss))。底池 \(bb(p))，待跟 \(bb(b))，不再有后续下注。"
            q.percent("权益",o.equity); q.number("跟注 EV",price.ev)
            q.explain("平局计半份底池","平局和赢都记一份","直接忽略所有平局再归一",[
                "权益 = (\(fmt(o.counts.win)) + \(fmt(o.counts.tie))/2) ÷ \(fmt(o.counts.total)) = \(pct(o.equity))。"
            ]+reach(price))
        case "A205":
            let range = try riverInput()
            let mine = try Rank.evaluate(q.hero+q.board)
            let stronger = try range.filter { try Rank.evaluate($0.cards+q.board) > mine }
            let p = amount()*2, b = change(amount(),by:5,limit:50), f = b/(p+b)
            q.condition = "纯诈唬。河牌底池 \(bb(p))，下注 \(bb(b))，过牌收益为零。对手只跟或弃，所有跟注牌都击败你。"
            q.lines = ["可能跟注的牌　"+stronger.map(\.text).joined(separator:"　")]
            q.percent("保本弃牌率",f)
            q.number("100 次同条件下注中，严格盈利最少需几次弃牌",Double(Int((100*b)/(p+b))+1),"次",tolerance:0)
            q.explain("令 F×P−(1−F)×B 为零，严格盈利还要更高","按跟注门槛计算","达到保本线就已经严格盈利",[
                "F = \(fmt(b)) / (\(fmt(p)) + \(fmt(b))) = \(pct(f,5))。",
                "严格盈利需超过 \(fmt(f*100,5)) 次，向下取整再加 1。"
            ])
        case "A206":
            try drawUnion(frozen:true)
            q.fields.removeAll(); q.dead = []
            let p = amount(12...55), b = amount(8...70)
            let range = weightRange(t ? 4 : 2,excluding:q.hero+q.board)
            let o = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
            let f = change(rate(1...15),by:0.2)
            let ev = MathModel.bet(p,b,fold:f,called:o.equity)
            q.condition = "翻牌底池 \(bb(p))，推 \(bb(b)) 后对手以 \(pct(f)) 弃牌，否则按所列条件范围跟入。跟入后直接发完转河。"
            q.lines = ["跟注范围　"+range.map { $0.text+" ×"+fmt($0.weight) }.joined(separator:"，"),
                       "现场枚举 \(o.trials) 局，被跟权益 \(pct(o.equity,6))。"]
            q.number("被跟后的分支 EV",Price(pot:p,bet:b,equity:o.equity).ev)
            q.number("推注总 EV",ev)
            q.explain("按两分支概率加权，被跟权益仅用在跟注分支","把权益与弃牌率直接相加","被跟后把整个推注视为损失",[
                "弃牌分支贡献 \(signed(f*p))。被跟后再按权益分最终底池，扣推注成本。",
                "总 EV = \(pct(f)) × \(fmt(p)) + \(pct(1-f)) × [\(pct(o.equity,5)) × \(fmt(p+2*b)) − \(fmt(b))] = \(signed(ev))。"
            ])
        case "A207":
            let pair = r.pick(Cards.allPairs.filter { $0.a%13 == $0.b%13 })
            q.hero = pair.cards
            q.dead = r.sample(Cards.deck.filter { $0%13 != pair.a%13 },t ? 4 : r.index(3))
            let n = 50-q.dead.count
            let hit = 1-Double(Cards.choose(n-2,3))/Double(Cards.choose(n,3))
            let c = amount(2...9), maxGain = amount(18...95), loss = amount(12...45)
            let bad = v ? 0.15 : 0
            let gain = ((1-hit)*c + hit*bad*loss)/(hit*(1-bad))
            q.condition = "跟注 \(bb(c))，未中即弃，击中指翻牌至少出现一张同点数牌。赢时最多净得 \(bb(maxGain))。"
            q.lines = [v ? "命中后仍有 15% 净输 \(bb(loss))，其余命中局获胜。" : "命中后全部获胜。净收益已经包含这次跟注成本。"]
            q.percent("命中概率（含四条）",hit); q.number("命中且获胜时，保本所需的平均净赢额",gain)
            q.choose("理论上能否达到",["可达","不可达"],gain <= maxGain ? "可达" : "不可达")
            q.explain("先算至少中一次，再对净额分支求期望","只统计恰好一张同点数牌","只看命中率就决定跟注盈利",[
                "h = 1−C(\(n-2),3)/C(\(n),3) = \(pct(hit,5))。",
                "设命中后失败率为 d，解 h(1−d)X − hdL − (1−h)C = 0，得 \(bb(gain))。再和 \(bb(maxGain)) 的上限比较。"
            ])
        case "A208":
            let suit = r.index(4)
            let ranks = r.sample(Array(0...9),4)
            q.hero = Array(ranks.prefix(2)).map { $0+suit*13 }
            q.board = Array(ranks.suffix(2)).map { $0+suit*13 } + r.sample(Cards.deck.filter { $0/13 != suit },2)
            let hit = 9.0/46, c = amount(2...8), gain = amount(15...60), loss = amount(12...52)
            let higher = change(rate(1...12),by:0.2)
            let ev = -(1-hit)*c + hit*((1-higher)*gain-higher*loss)
            q.condition = "转牌非坚果同花听牌。题设模型按 9/46 中花，未中净输 \(bb(c))。命中后以 \(pct(higher)) 撞更高同花净输 \(bb(loss))，否则净赢 \(bb(gain))。"
            q.number("跟注总 EV",ev)
            q.action("本模型的选择",["跟注","弃牌"],[ev,0],model:"反向隐含赔率")
            q.explain("三种互斥结果分别按净额加权","命中同花时必然获得底池","命中后失败率直接当作整手失败率",[
                "命中后的平均净额 = \(pct(1-higher)) × \(fmt(gain)) − \(pct(higher)) × \(fmt(loss))。",
                "再乘 9/46，扣去未中分支 37/46 × \(fmt(c))，得到 \(signed(ev))。"
            ])
        default: throw LabError(id)
        }
    }
}
