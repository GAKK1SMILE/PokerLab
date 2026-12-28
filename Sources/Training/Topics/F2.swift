import PokerCore

extension Workshop {
    mutating func diagnoseHistory() throws {
        let dealt = cards(5)
        q.hero = Array(dealt.prefix(2))
        let flop = Array(dealt.suffix(3)), error = r.index(5)
        let open = amount(4...9)/2, total = 2*open+0.5
        let bet = amount(1...7)
        let listed = error == 1 ? total+1 : total
        let board = error == 2 ? [dealt[0]]+Array(flop.suffix(2)) : flop
        let call = error == 3 ? "行动缺失" : "跟注"
        let lead = error == 4 ? "BTN 抢先下注" : "BB 过牌，BTN 下注"
        q.condition = "核验一份六人桌记录。100 BB，盲注 0.5/1，无前注和抽水。BB 未亮底牌。"
        q.lines = ["UTG、HJ、CO 弃，BTN（你）加到 \(bb(open))，SB 弃，BB \(call)。",
                   "记录的翻牌底池 \(bb(listed))。公共牌 \(Cards.show(board))。", "\(lead) \(v ? "金额缺失" : bb(bet))，BB 弃。"]
        let options = ["翻牌底池错误","实体牌重复","翻前行动缺失","翻牌行动错序","下注金额缺失","缺少对手底牌就无法结算"]
        var correct = [String]()
        if listed != total { correct.append(options[0]) }
        if (try? Cards.validate(q.hero+board)) == nil { correct.append(options[1]) }
        if call == "行动缺失" { correct.append(options[2]) }
        if !lead.hasPrefix("BB") { correct.append(options[3]) }
        if v { correct.append(options[4]) }
        q.pick("标出全部问题，无误时留空",options,correct)
        q.explain("只依据已知行动和筹码校验","用公共牌反推未知底牌","弃牌者的盲注应退回",[
            "若 BB 跟入，翻牌底池 = 2 × \(fmt(open)) + 0.5 = \(bb(total))。BB 翻后应先行动。","可查出 \(correct.isEmpty ? "没有记录错误" : correct.joined(separator:"、"))。弃牌无需亮牌，未知金额不能凭空补入。"
        ])
    }

    mutating func wholeHands() throws {
        switch id {
        case "F201": try fullLine()
        case "F202":
            let h = r.pick(Cards.allPairs.filter { $0.a%13 == $0.b%13 })
            q.hero = h.cards
            let call = amount(4...9)/2, squeeze = rate(1...9)+(v ? 0.2 : 0)
            let reward = amount(12...65)
            let hit = 1-Double(Cards.choose(48,3))/Double(Cards.choose(50,3))
            let see = hit*reward-(1-hit)*call, ev = -squeeze*call+(1-squeeze)*see
            q.condition = "100 BB。你在 BTN 面对开池和冷跟，若跟注，遇挤压立即弃牌。未挤压则看到三张随机翻牌，不按行动推断手牌。"
            q.frames = [Frame("前序","HJ 开到 \(bb(call))，CO 跟入。"),Frame("盲位响应","挤压概率 \(pct(squeeze))。见到翻牌后，同点数牌至少出现一张就净赢 \(bb(reward))，否则净输本次跟注。")]
            q.percent("从当前节点到见翻牌且命中的总概率",(1-squeeze)*hit)
            q.number("本次入池净 EV",ev)
            q.action("在题定模型内比较",["跟入","弃牌"],[ev,0],model:"多人隐含赔率")
            q.explain("先分是否遭到挤压，只在成功见翻牌的分支计算命中率","有口袋对子就一定看得到翻牌","隐含收益足够便能忽略盲位反加",[
                "见翻牌后的命中率为 1 − C(48,3)/C(50,3) = \(pct(hit,5))，该分支 EV \(signed(see))。",
                "总 EV = −\(pct(squeeze)) × \(fmt(call)) + \(pct(1-squeeze)) × \(fmt(see,6)) = \(signed(ev))。"
            ])
        case "F203":
            let d = cards(6), board = Array(d.suffix(4))
            q.hero = Array(d.prefix(2))
            let range = weightRange(t ? 6 : 3,excluding:d)
            let p = amount()*2, b = amount(3...65)
            let odds = try Odds.calculate(.init(hero:q.hero,board:board,range:range))
            let price = odds.price(pot:p,bet:b)
            q.condition = "先对转牌全下作盲评。牌局结果在提交后单独展示，决策只使用已知牌与给定范围。"
            q.frames = [Frame("翻牌","底牌已知，对手范围尚未亮出。",Array(board.prefix(3))),
                        Frame("转牌","底池 \(bb(p))，对手有效全下 \(bb(b))。",board)]
            q.columns = ["组合","权重","44 张河牌中的权益"]
            for c in range {
                let o = try Odds.calculate(.init(hero:q.hero,board:board,range:[c]))
                q.rows.append([c.text,fmt(c.weight),pct(o.equity,6)])
            }
            q.percent("加权权益",odds.equity); q.number("此时跟入的期望净收益",price.ev); q.call(price)
            q.explain("按决策点的信息计算，未来发牌不参与判分","看到自己输牌就应改判弃牌","用最后亮出的牌替换事先范围",reach(price))
            let shown = range[r.weighted(range.map(\.weight))]
            let end = cards(2,excluding:d+shown.cards)[v ? 1 : 0]
            let first = try Rank.evaluate(q.hero+board+[end]), second = try Rank.evaluate(shown.cards+board+[end])
            q.showdown = "原记录选择跟注。对手 \(shown.text)，河牌 \(Cards.label(end))，"+(first == second ? "平分。" : first > second ? "你赢。" : "对方赢。")+"转牌的正确判断不变。"
            q.variantNote = "只更换提交后才展示的河牌。同一决策点不计作独立新题。"
        case "F204": try blindRanges()
        case "F205":
            let d = cards(5)
            q.hero = Array(d.prefix(2)); q.board = Array(d.suffix(3))
            let open = amount(4...6)/2, three = 4*open, four = 2*three+amount(2...7)
            let stack = amount(55...90), p = 2*four+1, shove = stack-four
            let range = weightRange(t ? 6 : 4,excluding:d)
            var calls = range.map { _ in rate(2...19) }
            calls[0] = v ? 0.2 : 0.85
            q.condition = "六人桌 \(bb(stack))。前位全弃，BTN（你）开到 \(bb(open))，SB 加到 \(bb(three))，BB 弃，你加到 \(bb(four))，SB 跟。翻牌 SB 过牌。"
            q.lines = ["你若过牌，此后均过牌。你若推，对手只跟弃。表内权益均已枚举转河。"]
            let tree = try response(p,shove,range,calls)
            q.number("当前底池",p); q.number("推注额",shove); q.percent("被跟时的加权权益",tree.calledEquity!)
            q.action("比较两条线",["过牌","推注"],[tree.check,tree.bet],model:"翻牌四次加注池")
            q.explain("先还原 4-bet 账本，再按对手跟推概率更新权益","低 SPR 时一定要推","只用原始范围权益去算推注",["双盲中只有 BB 的 1 BB 是额外死钱。翻牌底池 \(bb(p))，后手 \(bb(shove))。"]+treeSteps(tree))
        case "F206": try threeModels()
        case "F207": try diagnoseHistory()
        case "F208": try blindAudit()
        default: throw LabError(id)
        }
    }

    mutating func fullLine() throws {
        let seat = r.pick(["HJ","CO","BTN"]), table = ChartBook.opening(seat)
        let names = table.rows.keys.sorted().filter { table.rows[$0]![1] > 0 }
        let h = pair(names)
        let raw = cards(6,excluding:h.cards), flop = Array(raw.prefix(3))
        let turn = flop+[raw[v ? 5 : 3]], river = turn+[raw[4]]
        q.hero = h.cards
        let start = weightRange(t ? 6 : 4,excluding:h.cards+Array(raw.prefix(5)))
        let flopRates = start.map { _ in rate() }, turnRates = start.map { _ in rate() }, riverRates = start.map { _ in rate() }
        let afterFlop = try Ranges.update(start,blocking:h.cards+flop,frequencies:flopRates)
        let afterTurn = try Ranges.update(afterFlop,blocking:h.cards+turn,frequencies:turnRates)
        let conditional = afterTurn.map { c in riverRates[start.firstIndex(where:{ $0.key == c.key })!] }
        let afterRiver = try Ranges.update(afterTurn,blocking:h.cards+river,frequencies:conditional)
        let b1 = amount(2...5), b2 = amount(4...12), b3 = amount(6...28)
        let p = 5.5+2*b1+2*b2
        let odds = try Odds.calculate(.init(hero:h.cards,board:river,range:afterRiver))
        let price = odds.price(pot:p,bet:b3)
        q.condition = "单加注池。\(seat) 是你，BB 的条件行动表从翻前跟注后起算。未给定的已发生动作概率为 1。"
        q.frames = [
            Frame("翻前","前位弃至 \(seat)。本地教学表 v1.1 给 \(h.name) 的开池率 \(pct(table.rows[h.name]![1]))，你开到 2.5 BB，仅 BB 跟。"),
            Frame("翻牌","BB 过，你下 \(bb(b1))，BB 跟。",flop),
            Frame("转牌","BB 过，你下 \(bb(b2))，BB 跟。",turn),
            Frame("河牌","BB 领打 \(bb(b3))，你只比较跟弃。",river)
        ]
        q.columns = ["BB","起始","翻牌跟","转牌跟","河牌领打"]
        q.rows = start.indices.map { [start[$0].text,fmt(start[$0].weight),pct(flopRates[$0]),pct(turnRates[$0]),pct(riverRates[$0])] }
        q.lines = ["六人桌 100 BB，0.5/1，无前注无抽水。若与新牌冲突，组合立即移除。"]
        q.choose("开池是表内的合法正频动作吗",["是","否"],table.rows[h.name]![1] > 0 ? "是" : "否")
        q.number("河牌下注前底池",p); q.percent("最终摊牌权益",odds.equity); q.call(price)
        q.explain("按原历史逐街过滤并相乘，在河牌重新核对价格","只从河牌下注大小判断对手牌型","直接沿用翻前组合比重",[
            "翻前后底池为 5.5 BB。翻牌、转牌各加两份下注，总计 \(bb(p))。",
            "翻牌后　"+rangeLine(afterFlop),"转牌后　"+rangeLine(afterTurn),"河牌下注后　"+rangeLine(afterRiver)
        ]+reach(price))
        q.showdown = "原牌局回到跟注路线，BB 示出 "+afterRiver[r.weighted(afterRiver.map(\.weight))].text+"。不可由这一次摊牌反推原范围。"
    }

    mutating func blindRanges() throws {
        let board = unpaired(3), open = amount(4...8)/2
        q.board = board
        q.condition = "六人桌 100 BB，前位全弃。两条盲战历史共用翻牌。请重建各自范围，强牌指翻牌恰为三条或更强。"
        q.lines = ["甲线 SB 补齐、BB 过牌。乙线 SB 开到 \(bb(v ? open+0.5 : open))，BB 跟注。表内为双方各自到达行动的条件概率，按各自先验分别归一。"]
        q.columns = ["位置","组合","先验","甲到达","乙到达"]
        var detail = [String]()
        for i in 0...1 {
            let s = i == 0 ? "SB" : "BB", rank = Cards.ranks[board[i]%13]
            let strong = r.pick(Cards.combos(rank+rank,excluding:board))
            let hands = [strong]+weightRange(t ? 4 : 3,excluding:board+strong.cards)
            let a = hands.map { _ in rate() }
            var b = hands.map { _ in rate(1...14) }
            if v { b[0] += 0.25 }
            for j in hands.indices { q.rows.append([s,hands[j].text,fmt(hands[j].weight),pct(a[j]),pct(b[j])]) }
            for (tag,probs) in [("甲",a),("乙",b)] {
                let live = try Ranges.update(hands,blocking:board,frequencies:probs)
                let made = try live.filter { try Rank.evaluate(board+$0.cards)/1_000_000 >= 3 }
                let fraction = made.reduce(0.0) { $0+$1.weight }
                q.percent(tag+" · "+s+" 强牌占比",fraction)
                detail.append(tag+" "+s+"　"+rangeLine(live)+"，强牌占 "+pct(fraction,5)+"。")
            }
        }
        q.explain("两条历史的到达率分别作用于原始权重","看到相同翻牌就能共用范围","只按强牌格数计算比例",detail)
    }
    mutating func threeModels() throws {
        let p = amount(6...36)*2, b = p*r.pick([0.5,1,1.5])
        let value = amount(3...10), air = amount(8...14)
        let g = Polar(pot:p,bet:b,value:value,air:air)
        let f = t ? g.solution.foldRate-0.18 : g.solution.foldRate+0.14
        let low = v ? max(0,f-0.2) : f, high = v ? min(1,f+0.2) : f
        let best = MathModel.bluff(p,b,low) > 0 ? 1.0 : 0.0
        let fixed = Polar(pot:p,bet:b,value:value,air:air,airRate:best,foldRate:low)
        let worst = min((value+air*best)*p,value*(p+b)-air*best*b)/(value+air)
        q.condition = "极化河牌。价值固定下注且必胜，空气过牌为零、被跟必输。纯抓诈只跟弃，所有类型等权。"
        q.frames = [Frame("配平","底池 \(bb(p))，下注 \(bb(b))，\(fmt(value)) 个价值组合，\(fmt(air)) 个空气候选。"),
                    Frame("对手信息",v ? "只知弃牌率在 \(pct(low,6)) 至 \(pct(high,6))。仅为空气选择最大化区间内最坏收益的策略。" : "现在已知固定弃牌率 \(pct(f,6))，求空气最佳回应。"),
                    Frame("允许反制","进攻方固定第二步的纯回应。防守者重新自由选择全跟或全弃。")]
        q.lines = ["原池 \(bb(p))，下注 \(bb(b))，价值 \(fmt(value))、空气 \(fmt(air))。"+(v ? "区间 [\(pct(low,6)), \(pct(high,6))]。" : "固定弃牌率 \(pct(f,6))。")]
        q.percent("均衡空气平均下注率",g.optimalRate)
        q.choose("第二步选哪项",["全部下注","全部过牌"],best == 1 ? "全部下注" : "全部过牌")
        q.number("允许完全反制后的进攻方最坏平均收益",worst)
        q.explain("均衡、固定或区间对手、完全反制分三步计算","对手反制后仍沿用旧弃牌率","配平后就无需检查对手行动集",[
            "均衡下注 \(fmt(g.required,5)) 份空气，平均率 \(pct(g.optimalRate,5))。原保证值 \(bb(g.solution.attacker))。",
            "按给定弃牌率下端，单份空气下注 \(signed(fixed.bluffEV))，与 0 比较。",
            "允许反制时对全跟、全弃两条总收益取较低值，按 \(fmt(value+air)) 个类型平均，为 \(bb(worst))。"
        ])
    }
    mutating func blindAudit() throws {
        let p = amount(10...38)*2, b = p*r.pick([0.5,1])
        let names = ["甲","乙","丙","丁"]
        let shifts = r.shuffle([0.02,0.05,0.08,0.12])
        let threshold = b/(p+2*b)
        q.condition = "结局遮蔽。四手均是单挑、无抽水、只跟弃、跟后直接摊牌，损失单位为 BB。权益来自同一口径的已核对范围报告。无法比较的放入待分析，其余按放弃的 EV 从高到低排。"
        q.columns = ["牌局","街道","底池","待跟","权益","当时动作"]
        var values = [String:Double](), missing = [String]()
        for i in names.indices {
            let action = r.index(2)
            let e = threshold + (action == 0 ? -1 : 1)*shifts[i]
            let unknown = i == 3 || (i == 2 && v)
            let street = ["翻牌全下","转牌全下","河牌","河牌"][i]
            q.rows.append([names[i],street,bb(p),bb(b),unknown ? "范围缺失" : pct(e,8),action == 0 ? "跟注" : "弃牌"])
            let ev = Price(pot:p,bet:b,equity:e).ev
            if unknown { missing.append(names[i]) }
            else { values[names[i]] = max(ev,0)-(action == 0 ? ev : 0) }
        }
        let order = values.keys.sorted { values[$0]! > values[$1]! }
        q.pick("证据不足",names,missing)
        q.pick("可比较牌局，按损失降序依次点击",order.sorted(),order,kind:.ordered,empty:false)
        q.number("其中最大损失",values[order[0]]!)
        q.explain("先检查模型、单位、证据，再用最优 EV 减已选 EV","实际输掉最多的就是决策最差的一手","证据缺失时用 50% 权益代替",[
            "可比部分按 max(跟注 EV, 0) − 实际选择 EV 计算。",
            order.map { $0+" 损失 "+bb(values[$0]!) }.joined(separator:"、")+"。","待分析　"+missing.joined(separator:"、")+"。"
        ])
    }
}
