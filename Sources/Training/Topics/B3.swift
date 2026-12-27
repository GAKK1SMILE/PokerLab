import PokerCore

extension Workshop {
    mutating func reraiseSkills() throws {
        let open = r.pick([2.0,2.25,2.5,2.75,3.0])
        let seat = r.pick(["UTG","HJ","CO"])
        switch id {
        case "B301":
            let names = candidates(t ? 10 : 8,upper:47,including:[1...6,7...14,15...25,32...45])
            let top = r.index(2)+2, n = names.count
            let linear = Array(names.prefix(top+2))
            let polar = v ? linear : Array(names.prefix(top))+Array(names.suffix(2))
            q.condition = "六人桌 100 BB，0.5/1，无抽水、无前注。\(seat) 开到 \(bb(open))，其他人弃到 BTN。表内从强到弱排序。再加注到 \(bb(3*open))。"
            q.lines = [ChartBook.source,"线性表连续取前 \(top+2) 格。"+(v ? "此节点不允许冷跟，对照表也只取前 \(top+2) 格。" : "极化表取前 \(top) 与后两格，中间保留跟注。"),"顺序　"+names.joined(separator:" ＞ ")]
            q.pick("线性表",names,linear,kind:.matrix); q.pick("对照表",names,polar,kind:.matrix)
            q.explain("依照指定顺序和可用动作重建两表","极化表示所有中段都加注","按实际牌局结果重排手牌",[
                "候选 \(n) 格。线性表 \(linear.joined(separator:"、"))。",
                "对照表 \(polar.joined(separator:"、"))。这是结构演示，不能外推为通用频率。"
            ])
        case "B302":
            let who = v ? "BB" : "SB", paid = v ? 1.0 : 0.5
            let size = open*(v ? 4 : 4.5)
            let table = ChartBook.chart(preflopNode(who,["BTN":"开到 "+bb(open)],size),band:.init(6,16,24,38))
            let h = pair(Array(ChartBook.order.prefix(16)))
            q.hero = h.cards
            try showChart(table,names:[h.name],"本次已抽中再加注。核对总额与实际追加投入。")
            q.number("加到",size); q.number("还要投入",size-paid)
            q.number("最小完整再加注总额",open+(open-1))
            q.explain("加到指本街累计投入，另扣已付盲注","倍数只乘未付差额","加注增量就是加到总额",[
                "目标 \(bb(size))，已付 \(bb(paid))，追加 \(bb(size-paid))。",
                "上次完整增量 \(bb(open-1))，最小再加到 \(bb(2*open-1))，后手足够。"
            ])
        case "B303":
            let opener = r.pick(["UTG","HJ"])
            let caller = v ? "BTN" : opener == "UTG" ? "HJ" : "CO"
            let node = preflopNode("BB",[opener:"开到 "+bb(open),caller:"冷跟"],5*open)
            let table = ChartBook.chart(node,band:.init(v ? 6 : 4,12,17,28),aggressive:"挤压")
            let names = candidates(t ? 10 : 7,upper:34,including:[1...4,5...7,9...14])
            try filterChart(table,names,"圈出所有纯挤压牌。","此多人节点挤压概率必须为 1",matrix:true) { $0[2] == 1 }
        case "B304":
            let blind = r.pick(["SB","BB"]), size = open*(v ? 5 : 4)
            let h = pair(Array(ChartBook.order.prefix(36)))
            let before = blind == "BB" ? "SB 弃，BB 再加到 \(bb(size))" : "SB 再加到 \(bb(size))，BB 弃"
            let node = TableNode(position:"BTN",history:["UTG 至 CO 弃","BTN 开到 \(bb(open))",before],raiseTo:size*2.25)
            try mainAction(ChartBook.chart(node,band:.init(3,7,v ? 12 : 18,v ? 19 : 27),aggressive:"4-bet"),hand:h,question:"现在回到 BTN。找主动作，不做随机执行。")
        case "B305":
            let player = v ? "BB" : "SB", size = open*3, four = size*(v ? 2.6 : 2.8)
            let opener = r.pick(["UTG","HJ"]), three = r.pick(["CO","BTN"])
            let node = preflopNode(player,[opener:"开到 "+bb(open),three:"再加到 "+bb(size)],four)
            let table = ChartBook.chart(node,band:.init(2,v ? 6 : 5,7,9),aggressive:"冷 4-bet")
            let names = candidates(7,upper:20,including:[1...3,4...7,9...14])
            try filterChart(table,names,"挑出允许冷 4-bet 的牌。","尚未主动投入且 4-bet 正频",matrix:true) { $0[2] > 0 }
            q.frames = [Frame("开池",opener+" 开到 "+bb(open)),Frame("再加注",three+" 加到 "+bb(size)+"，轮到 "+player)]
            q.number("冷 4-bet 总额",four)
            q.choose("若这样加注，下一位是谁",["BB","SB",opener],v ? opener : "BB")
            q.steps.append(v ? "SB 已弃，BB 冷 4-bet 后回到 \(opener)。" : "SB 冷 4-bet 后，BB 还没有行动。")
        case "B306":
            let opener = r.pick(["HJ","CO"]), size = 5*open
            let h = pair(Array(ChartBook.order.prefix(t ? 25 : 38)))
            let node = TableNode(position:"BTN",history:["前位弃至 \(opener) 开到 \(bb(open))，其余弃到 BTN","BTN 冷跟，SB 弃，BB 挤压到 \(bb(size))",opener+(v ? " 跟注" : " 弃牌")],raiseTo:size*2.4)
            let table = ChartBook.chart(node,band:v ? .init(2,5,9,16) : .init(3,7,14,22),aggressive:"反加")
            try mainAction(table,hand:h,question:"根据开池者的最新动作选本手主动作。")
        case "B307":
            let stack = v ? 65.0 : 100.0, size = open*4, four = size*r.pick([2.0,2.25,2.5])
            let node = TableNode(position:"SB",history:["UTG 至 CO 弃，BTN 开到 \(bb(open))","SB 加到 \(bb(size))，BB 弃，BTN 4-bet 到 \(bb(four))"],stack:stack,raiseTo:stack)
            let table = ChartBook.chart(node,band:.init(2,v ? 8 : 5,10,13),aggressive:"全下")
            let names = candidates(8,upper:23,including:[1...2,3...6,7...11])
            try filterChart(table,names,"选出 5-bet 全下为正的组合。","在匹配的有效筹码节点检查全下列") { $0[2] > 0 }
        case "B308":
            let stack = amount(65...125), three = open*4, four = three*2+amount(0...5)
            let h = pair(Array(ChartBook.order.prefix(24)))
            q.hero = h.cards
            let common = r.sample(Cards.pairs(Cards.remaining(h.cards)),t ? 6 : 4)
            let other = Array(common.prefix(v ? 2 : common.count))
            let o = try Odds.calculate(.init(hero:h.cards,board:[],range:other,seed:q.seed))
            let price = Price(pot:four+three+1,bet:stack-three,cost:stack-four,equity:o.equity,margin:o.margin,exact:false)
            q.condition = "六人桌，盲注 0.5/1，有效 \(bb(stack))。前位全弃，你在 BTN 开到 \(bb(open))，SB 加到 \(bb(three))，BB 弃。你 4-bet 到 \(bb(four))，SB 推到 \(bb(stack))。"
            q.lines = ["对手等权范围 "+other.map(\.text).joined(separator:"、"),
                       "权益 \(pct(o.equity,7)) ± \(pct(o.margin,5))，约 95% 抽样区间，\(o.trials.formatted()) 次，种子 \(q.seed)。若区间覆盖保本点请选估计不足。"]
            q.number("剩余待跟额",price.cost); q.number("按点估计算跟注 EV",price.ev); q.call(price,label:"跟弃判断")
            q.explain("已投筹码不再扣，模拟区间跨零时保留判断","只看权益点估计","从最初筹码重新计入全部成本",reach(price)+["EV 误差约 ±\(bb(price.error))。\(price.action.headline)。"])
        default: throw LabError(id)
        }
    }
}
