import PokerCore

extension Workshop {
    mutating func flopActions() throws {
        let open = amount(4...8)/2
        switch id {
        case "C201":
            let three = (r.index(2) == 0) != v, lead = r.index(3)
            let size = r.int(2...5)
            let action = ["BB 下注 \(size) BB","BB 过牌，BTN 下注 \(size) BB","双方都过牌"][lead]
            let aggressor = three ? "BB" : "BTN"
            let actual = lead == 2 ? "整街过牌" : lead == 0 ? (three ? "BB 持续下注" : "BB 领先下注") : (three ? "BTN 面对过牌下注" : "BTN 持续下注")
            let board = cards(3)
            q.condition = "六人桌前位全弃到 BTN。根据最后一次翻前进攻和翻牌的实际顺序给首注分类。"
            q.frames = [Frame("翻前","BTN 开到 \(bb(open))，SB 弃，"+(three ? "BB 再加到 \(bb(open*4))，BTN 跟。" : "BB 跟注。")),Frame("翻牌",action,board)]
            q.choose("本手出现的是",["BB 持续下注","BTN 持续下注","BB 领先下注","BTN 面对过牌下注","整街过牌"],actual)
            q.explain("持续下注须由翻前最后进攻者在翻牌发起","只要按钮下注都是持续下注","先行动的玩家不能持续下注",[
                "翻前最后进攻者是 \(aggressor)。翻牌记录为 \(action)。","对应分类为 \(actual)。位置本身不决定是否为持续下注。"
            ])
        case "C202":
            q.board = cards(3)
            let pool = weightRange(t ? 4 : 3,excluding:q.board)
            let p = amount(3...12)*4, small = p/4, large = p*0.75
            let rf = rate(0...3), sr = rf+(v ? 0.15 : 0)
            let sf = rate(3...10), lf = rate(6...13), lr = rate(0...5)
            q.condition = "底池 \(bb(p))。你可过牌、小注 \(bb(small)) 或大注 \(bb(large))。被加注总弃牌，过牌或被跟均摊牌。各行是简化树给定的条件权益。"
            q.lines = ["小注后弃 \(pct(sf))、加 \(pct(sr))，大注后弃 \(pct(lf))、加 \(pct(lr))，余下为跟注。"]
            q.columns = ["你的牌","过牌权益","小注被跟","大注被跟"]
            var details = [String]()
            for (i,c) in pool.enumerated() {
                let check = rate(2...19), sc = rate(), lc = rate()
                let smallTree = try ResponseTree(pot:p,size:small,equity:[sc],weights:[1],calls:[1-sf-sr],raises:[sr])
                let largeTree = try ResponseTree(pot:p,size:large,equity:[lc],weights:[1],calls:[1-lf-lr],raises:[lr])
                let values = [p*check,smallTree.bet,largeTree.bet]
                let names = ["过牌","小注","大注"]
                q.rows.append([c.text,pct(check),pct(sc),pct(lc)])
                q.oneOf("第 \(i+1) 手　"+c.text,names,values.indices.filter { abs(values[$0]-values.max()!) < 1e-9 }.map { names[$0] })
                details.append(c.text+" 的过、小、大 EV 依次为 "+values.map(bb).joined(separator:"、")+"。")
            }
            q.explain("逐手比较三条分支的加权净额，等值均可","不区分被跟与过牌权益","对手加注时不扣已经投入的下注",[
                "过牌 = Pq。下注 = FP + C[q跟(P+2B)−B] − RB。F、C、R 分别为弃、跟、加概率。"
            ]+details)
        case "C203","C208":
            let check = id == "C203" || v
            q.board = unpaired(3)
            let first = q.board[0]%13
            var pool = weightRange(5,excluding:q.board)
            let made = r.pick(Cards.combos(Cards.ranks[first]+Cards.ranks[first],excluding:q.board))
            pool = [made]+pool.filter { $0.key != made.key }
            var probabilities = pool.map { _ in rate() }
            if id == "C203" { probabilities[0] = change(probabilities[0],by:0.2) }
            let after = try Ranges.update(pool,blocking:q.board,frequencies:probabilities.map { check ? $0 : 1-$0 })
            q.condition = (id == "C203" ? "BTN 开到 \(bb(open))，BB 跟注并在翻牌过牌。" : "BTN 开到 \(bb(open))，SB 加到 \(bb(open*4))，BB 弃，BTN 跟，SB 翻牌过牌。")+"BTN "+(check ? "随后过牌。" : "下注半池。")+"按教学表 v1.0 计算该次观察后的范围。"
            q.columns = ["BTN 组合","先验","过牌率","下注率"]
            q.rows = pool.indices.map { i in [pool[i].text,fmt(pool[i].weight),pct(probabilities[i]),pct(1-probabilities[i])] }
            q.lines = ["本地条件表，假设 BTN 仅可过牌或下注。起始 100 BB，无抽水。"]
            let high = after.map(\.weight).max()!
            q.pick("后验权重最高的全部组合",pool.map(\.text),after.filter { abs($0.weight-high)<1e-9 }.map(\.text))
            q.percent("第一行的后验比例",after.first { $0.key == made.key }!.weight)
            if id == "C208" {
                let draws = try pool.filter { c in
                    let out = try Rank.outs(c.cards+q.board)
                    let flags = Rank.made(c.cards+q.board)
                    return (!flags.flush && !out.flush.isEmpty) || (!flags.straight && !out.straight.isEmpty)
                }
                q.pick("具有直接顺子或同花听牌的组合",pool.map(\.text),draws.map(\.text))
            }
            q.explain("先验乘实际行动概率，归一后仍可有强牌","过牌必然意味着没有强牌","直接把过牌概率当成后验占比",[
                "本次观察为"+(check ? "过牌" : "下注")+"，逐行乘匹配列。分母为所有乘积之和。",
                "后验　"+after.map { $0.text+" "+pct($0.weight,4) }.joined(separator:"，")+"。"
            ])
        case "C204":
            let pot = 2*open+0.5, lead = amount(2...7), base = 2*lead+amount(1...6), to = base+(v ? 1 : 0)
            let stack = t ? base+2 : 100-open, book = MathModel.raise(pot,lead,to)
            q.board = cards(3)
            q.condition = "BB 过牌。底池 \(bb(pot))，两人街初各余 \(bb(stack))。你在 BTN 下注 \(bb(lead))，BB 加到 \(bb(to))。"
            q.number("本次补跟",book.cost); q.number("跟后底池",book.final)
            q.number("理论最小完整再加注到",book.minTo)
            q.choose("若选择再加注",["可以完整再加","只能不足额全下"],stack >= book.minTo ? "可以完整再加" : "只能不足额全下")
            q.explain("上一次完整增量是加到额减原注","最低再加到对方当前总额的两倍","待跟等于对手全部投入",[
                "补差 \(fmt(to)) − \(fmt(lead)) = \(bb(book.cost))，跟后池 \(bb(book.final))。",
                "最低完整再加到 \(fmt(to)) + \(fmt(book.cost)) = \(bb(book.minTo))，与后手 \(bb(stack)) 比较。"
            ])
        case "C205":
            try drawUnion(frozen:true)
            q.fields = []; q.dead = []
            let p = open*2+0.5, b = amount(2...5), shove = amount(18...58), f = rate(2...15)
            let suit = q.hero[0]/13
            let high = Cards.remaining(q.hero+q.board).filter { $0/13 == suit }.sorted(by:>)
            let strong = Combo(high[0],high[1])
            var range = weightRange(3,excluding:q.hero+q.board+strong.cards)
            range.append(strong)
            let previous = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
            range[range.count-1].weight = v ? 6 : 2
            let called = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
            let call = Price(pot:p,bet:b,equity:previous.equity)
            let ev = f*(p+b)+(1-f)*Price(pot:p,bet:shove,equity:called.equity).ev
            q.condition = "BB 的你过牌，BTN 向 \(bb(p)) 下注 \(bb(b))。你跟后双方过牌到底，权益 \(pct(previous.equity,6))。可加到 \(bb(shove)) 全下。"
            q.lines = ["对手以 \(pct(f)) 弃牌，否则按以下权重跟推。全下被跟权益 \(pct(called.equity,6))。",rangeLine(range)]
            q.number("跟注 EV",call.ev); q.number("加注全下 EV",ev)
            q.action("比较三项",["弃牌","跟注","过牌加注全下"],[0,call.ev,ev],model:"翻牌过牌加注全下")
            q.explain("对手弃牌时赢原池和当前下注，被跟时按全下终池计","两条线共用同一权益","跟注后还应再次扣除盲注",[
                "跟注 = \(pct(previous.equity,5)) × \(fmt(p+2*b)) − \(fmt(b)) = \(signed(call.ev))。",
                "推注 = \(pct(f)) × \(fmt(p+b)) + \(pct(1-f)) × [\(pct(called.equity,6)) × \(fmt(p+2*shove)) − \(fmt(shove))] = \(signed(ev))。"
            ])
        case "C206":
            let p = open*2+0.5, lead = amount(2...5), b = amount(3...7)
            let f = rate(2...12), back = rate(1...14)+(v ? 0.2 : 0), called = rate(), free = rate(), facing = rate()
            let ev = MathModel.bet(p,lead,fold:f,called:called)
            let checkRaise = b*3, foldToRaise = rate()
            let raised = foldToRaise*(p+b)+(1-foldToRaise)*Price(pot:p,bet:checkRaise,equity:facing).ev
            let passive = back*free*p+(1-back)*raised
            let d = cards(5)
            q.hero = Array(d.prefix(2))
            q.condition = "BB（你）跟入 BTN 开池。以下两棵树只比较指定行动，分支到达后均直接摊牌。"
            q.frames = [Frame("翻前","BTN 开到 \(bb(open))，SB 弃，BB 跟。"),Frame("翻牌","轮到你，底池 \(bb(p))。",Array(d.suffix(3)))]
            q.lines = ["领打 \(bb(lead))，对手弃 \(pct(f))，其余跟，被跟权益 \(pct(called))。",
                       "先过牌，BTN 随后过牌率 \(pct(back))，你摊牌权益 \(pct(free))。否则对手下 \(bb(b))，你加到 \(bb(checkRaise))。对手弃 \(pct(foldToRaise))，其余跟注，被跟权益 \(pct(facing))。"]
            q.number("领打 EV",ev); q.number("过牌加注计划 EV",passive)
            q.action("选择计划",["领打","过牌加注"],[ev,passive],model:"翻牌领打比较")
            q.explain("过牌树包含对手过回和下注两支","过牌等于放弃底池","两条线必须使用同一个权益",[
                "领打 = 弃牌率 × 原池 + 跟注率 × 被跟净额 = \(signed(ev))。",
                "对方下注后，加注获弃可赢原池与初注。被跟则按最终池 \(bb(p+2*checkRaise)) 计权益，再扣总投入 \(bb(checkRaise))。这条分支为 \(signed(raised))。",
                "过回贡献 \(signed(back*free*p))，过牌加注贡献 \(signed((1-back)*raised))，合计 \(signed(passive))。"
            ])
        case "C207":
            let stack = r.pick([75.0,100,125,150]), to = open*r.pick([3,3.5,4]), p = 2*to+1.5
            let bet = amount(4...13)+(v ? 3 : 0), behind = stack-to-bet, final = p+2*bet
            let d = cards(4)
            q.condition = "六人桌，无抽水，起始各 \(bb(stack))。BTN 再加注获跟，计算转牌筹码底池比。"
            q.frames = [Frame("翻前","前位弃至 CO 开到 \(bb(open))，BTN 加到 \(bb(to))，双盲弃，CO 跟。"),
                        Frame("翻牌","CO 过牌，BTN 下注 \(bb(bet))，CO 跟注。",Array(d.prefix(3))),Frame("转牌","未有新投入。",d)]
            q.number("转牌底池",final); q.number("有效后手",behind); q.number("转牌 SPR",behind/final,"倍")
            q.explain("双方按加到总额记账，双盲死钱留池","开池与跟再加注分开重复计入","SPR 的分子用起始筹码",[
                "翻牌池 = 2 × \(fmt(to)) + 1.5 = \(bb(p))，转牌池加两份 \(bb(bet))。",
                "后手 \(bb(behind))，除以 \(bb(final)) 得 SPR \(fmt(behind/final,4))。"
            ])
        default: throw LabError(id)
        }
    }
}
