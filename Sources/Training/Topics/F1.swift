import PokerCore

extension Workshop {
    mutating func specialPots() throws {
        switch id {
        case "F101":
            let d = unpaired(4)
            q.hero = [d[0],d[1]]; q.board = [d[2],d[3],(d[0]+13)%52]
            let paid = amount(3...28), a = amount(12...78)
            let b = a+(t ? 0 : amount(1...90))+(v ? 20 : 0), p = paid*2
            q.condition = "双盲单挑翻牌，各已投 \(bb(paid))，无死钱。你起始 \(bb(paid+a))，对手起始 \(bb(paid+b))。"
            q.number("底池",p); q.number("有效后手",min(a,b)); q.number("SPR",min(a,b)/p,"倍")
            q.choose("能否仅凭 SPR 判断一对应该打光",["应该","不应该","仍缺范围与行动模型"],"仍缺范围与行动模型")
            q.explain("后手取较短者，决策还需要对手范围和响应","用较深玩家的起始筹码除以底池","小底池比保证任何一对都能盈利",[
                "双方剩余 \(bb(a)) 和 \(bb(b))，可匹配部分 \(bb(min(a,b)))。",
                "SPR = \(fmt(min(a,b)))/\(fmt(p)) = \(fmt(min(a,b)/p,5))。只有比例，无法给出整条策略的收益。"
            ])
        case "F102":
            let p = amount(6...32)*2, stack = amount(20...135)
            let n = t ? (v ? 2 : 3) : (v ? 1 : 2)
            let plan = MathModel.geometric(p,stack,streets:n)
            var left = stack, pot = p, rounds = [String]()
            for i in 0..<n {
                let amount = i == n-1 ? left : min(left,(pot*plan.fraction).rounded())
                left -= amount; pot += 2*amount
                rounds.append("第 \(i+1) 街下注 \(bb(amount))，获跟后底池 \(bb(pot))，还余 \(bb(left))。")
            }
            q.condition = "单挑，底池 \(bb(p))，双方还余 \(bb(stack))。计划剩余 \(n) 街等比例下注且都获跟，最后打光。先算连续比例，再按前几街四舍五入至 1 BB、末街推余量结算。"
            q.slider("连续模型每街比例",plan.fraction*100,max(150,100*plan.fraction+30))
            q.number("理论第一街下注",plan.bets[0])
            q.number("取整结算后的最终底池",pot)
            q.explain("每街底池乘 1+2f，最终池为初始池加双方后手","每一街都用最初底池作分母","直接用后手平均分成等额下注",[
                "f = [(1+2S/P)^(1/n)−1]/2 = \(pct(plan.fraction,6))。","连续下注额 "+plan.bets.map(bb).joined(separator:"、")+"。"
            ]+rounds)
        case "F103":
            let s = r.shuffle([0,1,2,3]), ranks = r.sample(Array(0...10),7)
            q.hero = [ranks[0]+13*s[0],ranks[1]+13*s[0]]
            q.board = [ranks[2]+13*s[0],ranks[3]+13*s[0],ranks[4]+13*s[0],ranks[5]+13*s[1],ranks[6]+13*s[2]]
            if Rank.made(Array(q.board.prefix(3))+q.hero).straight {
                let choice = Cards.remaining(q.hero+q.board).filter { $0/13 == s[0] && $0%13 < 11 && !Rank.made([q.hero[0],$0]+q.board.prefix(3)).straight }
                guard let card = choice.first else { throw LabError("无法形成非坚果同花") }
                q.hero[1] = card
            }
            let a = amount(30...70), b = a+amount(50...170), gain = amount(6...25)
            let f = rate(1...6)+(v ? 0.1 : 0)
            q.condition = "非坚果同花，比较两种有效深度。遇更大同花的概率为 \(pct(f))，净输全部有效后手。其余情况净赢 \(bb(gain))。"
            q.lines = ["浅局后手 \(bb(a))，深局后手 \(bb(b))，所有净额都从当前决策点计算。"]
            for (name,depth) in [("浅局",a),("深局",b)] {
                q.number(name+" EV",(1-f)*gain-f*depth)
                q.number(name+"最大可能损失（填正值）",depth)
            }
            q.explain("按分支概率计价，并分别核对损失上限","小概率输大池可忽略","深筹码必然让所有成牌更赚钱",[
                "浅局 = \(pct(1-f)) × \(fmt(gain)) − \(pct(f)) × \(fmt(a))。深局把损失改为 \(bb(b))。",
                "深局相对浅局少 \(bb(f*(b-a)))。最大损失分别由两个后手决定。"
            ])
        case "F104":
            let rate = r.pick([0.025,0.04,0.05]), cap = amount(2...5), b = amount(3...12)
            let edge = cap/rate, diff = amount(1...9)
            let p = edge-2*b+(v ? diff : -diff)
            let final = p+2*b, rake = MathModel.rake(final,rate:rate,cap:cap)
            let equity = (b/(final-rake/2)*10000).rounded()/10000
            let ev = equity*(final-rake)-b
            q.condition = "河牌原池 \(bb(p))，有效下注 \(bb(b))，单挑只跟弃。抽水按跟后底池 \(pct(rate))，封顶 \(bb(cap))，向下取到 0.01 BB。权益 \(pct(equity,4))。"
            q.number("实际抽水",rake); q.percent("抽水后保本权益",b/(final-rake))
            q.action("按扣费后的 EV 决定",["跟注","弃牌"],[ev,0],model:"封顶抽水跟弃")
            q.explain("先对最终池算封顶抽水，再对可分配部分计权益","从自己的跟注额中扣掉抽水","最终底池应无条件扣除整个封顶额",[
                "跟后池 \(bb(final))，抽水 min(\(bb(final*rate)), \(bb(cap))) 并按规则取整，实际 \(bb(rake))。",
                "无抽水 EV \(signed(equity*final-b))，扣费后 \(signed(ev))，新门槛 \(pct(b/(final-rake),5))。"
            ])
        case "F105":
            let p = amount(12...45), b = amount(4...16), raise = rate(1...6), fold = rate(3...10), call = 1-fold-raise
            let q2 = rate(3...15), q3 = max(0.05,q2-0.15)
            let two = Price(pot:p,bet:b,equity:q2).ev, three = q3*(p+3*b)-b
            let ev = v ? two : fold*two+call*three-raise*b
            q.condition = "三人翻牌，底池 \(bb(p))，第一家下注 \(bb(b))。无后续投入时，你对一家权益 \(pct(q2))，三方权益 \(pct(q3))。"
            q.frames = [Frame("翻牌",v ? "你在最后一位，中间玩家已经弃牌。" : "你在中间，若跟注，还要等末位响应。",cards(3))]
            q.lines = [v ? "你跟注后直接摊牌。" : "末位弃 \(pct(fold))、跟 \(pct(call))、加 \(pct(raise))。遇加你必弃，其他分支直接摊牌。"]
            q.choose("你的跟注是否封闭本街",["是","否"],v ? "是" : "否")
            q.number("跟注计划 EV",ev); q.action("给定路线",["跟注","弃牌"],[ev,0],model:"三人未封闭跟注")
            q.explain("身后仍有行动者时要为每种后续响应分别计价","面对一次下注就能按两人终局计算","被加注后弃牌的损失是零",[
                "单挑分支 \(signed(two))。"+(v ? "中间已弃，无其他分支。" : "三方分支 \(signed(three))，被加注弃牌净输 \(bb(b))。"),
                "按仍可能发生的响应加权，跟注计划 \(signed(ev))。"
            ])
        case "F106":
            let p = amount(5...36), b = amount(4...35), f1 = v ? 1 : rate(2...18)
            var secondary = DealRandom(q.seed ^ 0x4c36b)
            let f2 = Double(secondary.int(3...20))/20
            let total = f1*f2, ev = MathModel.bluff(p,b,total)
            q.condition = "三人局。你向 \(bb(p)) 下注 \(bb(b))，被任一家继续就净输下注。甲弃 \(pct(f1))，给定甲弃，乙弃 \(pct(f2))。"
            q.percent("联合防守率",1-total); q.number("纯诈唬收益",ev)
            q.choose("只凭联合保本率，能否唯一分配两家的防守率",["可以直接平分","不能唯一分配"],"不能唯一分配")
            q.explain("先求两家全弃的联合概率，联合门槛不指定个人分工","把单挑 MDF 平均分给两家","两家防守率可以直接相加",[
                "全弃概率 \(pct(f1)) × \(pct(f2)) = \(pct(total))，联合防守率 \(pct(1-total))。",
                "诈唬净额 \(signed(ev))。保本全弃率 \(pct(b/(p+b))) 只约束乘积。"
            ])
        case "F107":
            let short = r.int(7...39), middle = short+r.int(5...35)
            let deep = t ? middle : middle+r.int(2...51)
            let paid = [short+(v ? 3 : 0),middle,deep]
            let d = cards(11)
            q.board = Array(d.prefix(5))
            let names = ["甲","乙","丙"]
            let hands = (0...2).map { Array(d[(5+2*$0)...(6+2*$0)]) }
            let scores = try hands.map { try Rank.evaluate(q.board+$0) }
            let result = try Payout(invested:paid,scores:scores)
            let ledger = try MathModel.sidePots(paid.map(Double.init))
            q.condition = "三人均未弃牌，已停止下注。单位为 1 BB，平分时零头按甲、乙、丙顺序给符合资格的赢家。"
            q.columns = ["玩家","累计投入","亮牌"]
            q.rows = names.indices.map { [names[$0],String(paid[$0]),Cards.show(hands[$0])] }
            var steps = [String]()
            for (i,pot) in ledger.pots.enumerated() {
                let label = i == 0 ? "主池" : "边池 \(i)"
                q.number(label+"金额",pot.amount)
                q.pick(label+"有资格争夺者",names,pot.eligible.map { names[$0] })
                q.pick(label+"实际赢家",names,result.winners[i].map { names[$0] })
                steps.append(label+" "+bb(pot.amount)+"。"+zip(result.winners[i],result.shares[i]).map { names[$0]+" 得 \($1)" }.joined(separator:"、")+"。")
            }
            q.number("退回丙的未匹配筹码",ledger.refund[2])
            q.explain("按累计投入分层，每一层独立比较有资格玩家的最佳五张","把全桌最大的牌直接授予所有底池","把单人超额投入也作为边池",steps+["退回 \(result.returned[2])。含退回各人合计 \(result.awards)，等于投入总额 \(paid.reduce(0,+)) BB。"])
        case "F108":
            let bet = amount(3...12), increment = bet+amount(1...8), to = bet+increment
            let extra = v ? increment+(t ? 1 : 0) : increment-amount(1...Int(increment-1))
            let allIn = to+extra
            let opens = MathModel.reopened(lastFull:increment,matchedAt:to,current:allIn,acted:true)
            q.condition = "四人翻牌，除丁外后手都充足。按从上次行动起累计面对的加注达到上次完整增量才重开，未匹配最新金额的人仍有跟弃权。"
            q.frames = [Frame("第一步","甲下 \(bb(bet))，乙加到 \(bb(to))，丙跟至 \(bb(to))。"),Frame("短码行动","丁全下到 \(bb(allIn))。假定前面其余玩家之后均只跟注，逐一判断甲乙丙能否加注。")]
            q.number("乙的完整加注增量",increment)
            q.pick("轮到自己时有加注权",["甲","乙","丙"],opens ? ["甲","乙","丙"] : ["甲"])
            q.number("仍有加注权者最小完整加到",allIn+max(increment,extra))
            q.explain("逐人比较已面对的累计增量和上次完整加注幅度","任何全下都重开所有人的加注权","不能再加就必须弃牌",[
                "乙完整加注 \(bb(increment))。丁实际多投 \(bb(extra))，"+(opens ? "足额重开。" : "不足额，乙丙只能跟弃。"),
                "甲尚未回应乙的完整加注，仍可加注。最新完整增量为 \(bb(max(increment,extra)))。"
            ])
        default: throw LabError(id)
        }
    }
}
