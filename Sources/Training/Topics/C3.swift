import PokerCore

extension Workshop {
    mutating func turnSkills() throws {
        switch id {
        case "C301":
            let x = r.int(0...5), suits = r.shuffle([0,1,2,3])
            let flop = [x+13*suits[0],x+1+13*suits[0],x+7+13*suits[1]]
            let turn = x+2+13*suits[v ? 2 : 0]
            q.board = flop+[turn]
            let special = Combo(x+3+13*suits[0],x+4+13*suits[0])
            var range = weightRange(t ? 8 : 5,excluding:flop)
            if !t && !range.contains(where:{ $0.key == special.key }) { range.insert(special,at:0) }
            var straight = [String](), flush = [String]()
            for c in range where !c.conflicts(q.board) {
                let first = Rank.made(flop+c.cards), next = Rank.made(q.board+c.cards)
                if !first.straight && next.straight { straight.append(c.text) }
                if !first.flush && next.flush { flush.append(c.text) }
            }
            q.condition = "翻牌持续下注获跟。最后一张是转牌。给定翻牌跟注范围 "+rangeLine(range)+"。只选新成牌，冲突组合剔除，可同时成顺成花。"
            q.pick("转牌新成顺的组合",range.map(\.text),straight)
            q.pick("转牌新成花的组合",range.map(\.text),flush)
            q.explain("逐组合比较前后两街，先排除新公牌冲突","以转牌后的最终牌型覆盖前一街","两个目标不能同时满足",[
                "转牌 \(Cards.label(turn)) 移除 \(range.filter { $0.conflicts(q.board) }.count) 组。",
                "新增顺子 \(straight.count) 组，新增同花 \(flush.count) 组，重叠 \(Set(straight).intersection(flush).count) 组。"
            ])
        case "C302","C303":
            let d = cards(4), open = amount(4...8)/2, b = amount(1...5), turn = amount(3...12)
            q.condition = "六人桌 100 BB，前位全弃至 BTN。以翻前最后进攻者、翻牌行动和转牌首注判断。"
            q.frames = [Frame("翻前","BTN 加到 \(bb(open))，SB 弃，BB 跟注。")]
            if id == "C302" {
                let delayed = t && !v
                let flop = v ? "BB 过牌，BTN 下注 \(bb(b))，BB 跟注。" : "BB 和 BTN 都过牌。"
                q.frames += [Frame("翻牌",flop,Array(d.prefix(3))),Frame("转牌",(delayed ? "BB 过牌，BTN" : "BB")+" 下注 \(bb(turn))。",d)]
                let names = ["BB 主动试探","BB 跟注后领打","BTN 延迟持续下注"]
                let label = names[delayed ? 2 : v ? 1 : 0]
                q.choose("转牌首注类别",names,label)
                q.explain("先看翻牌是否过回，再看转牌首注者","所有转牌首注都叫试探","只看翻前位置即可判断",[
                    "BTN 是翻前进攻者。翻牌"+(v ? "有下注跟注。" : "双方过牌。"),
                    "据此，当前线路是\(label)。"
                ])
            } else {
                let labels = ["甲","乙","丙","丁"]
                let kinds = r.shuffle([0,1,2,3])
                let flop = kinds.map { k in k == 1 || (v && k == 0) ? "BB 过，BTN 下 \(bb(b))，BB 跟" : "双方过牌" }
                let turns = kinds.map { k in k == 2 ? "BB 领打" : k == 3 ? "双方过牌" : "BB 过，BTN 下 \(bb(turn))" }
                q.frames += [Frame("翻牌","同一牌面四条独立记录。",Array(d.prefix(3))),Frame("转牌","对照下表找出延迟持续下注。",d)]
                q.columns = ["记录","翻牌","转牌"]
                q.rows = labels.indices.map { [labels[$0],flop[$0],turns[$0]] }
                let list = labels.indices.filter { flop[$0] == "双方过牌" && turns[$0].hasPrefix("BB 过") }.map { labels[$0] }
                q.pick("只选延迟持续下注",labels,list)
                q.explain("BTN 翻牌未下注，首次在转牌主动下注","只要转牌有人下注都属于延迟下注","翻牌已下注，转牌再下也叫延迟",[
                    "先排除翻牌已有下注的记录，再核对首注是否来自 BTN。",
                    "符合条件的记录为 "+(list.isEmpty ? "空集" : list.joined(separator:"、"))+"。"
                ])
            }
        case "C304": try secondBarrel()
        case "C305":
            let p = 2*amount(6...31), target = r.pick([0.5,0.75,1,1.5])
            let known = amount(3...22)
            let behind = t ? amount(15...90) : known+target*(p+2*known)
            let f = v ? target+0.25 : target
            let plan = MathModel.plan(p,behind,fraction:f)
            let possible = plan.turn >= 1 && plan.turn <= behind && abs(2*plan.turn-(2*plan.turn).rounded()) < 1e-8
            q.board = cards(4)
            q.condition = "原始双方各 \(bb(behind+p/2))，此前各已投 \(bb(p/2))，无死钱。转牌底池 \(bb(p))，有效后手 \(bb(behind))。跟入后希望河牌恰好推 \(pct(f)) 底池。最小下注 1 BB，筹码单位 0.5 BB。"
            q.number("理论转牌额（暂不考虑合法性）",plan.turn)
            q.choose("目标能否准确实现",["可行","无解"],possible ? "可行" : "无解")
            if possible { q.number("河牌底池",plan.riverPot); q.number("剩余筹码",plan.behind) }
            q.explain("对手跟注后底池增长两倍下注，后手减少一份","直接用转牌前底池乘河牌比例","四舍五入到任意金额都算达成",[
                "设 X 为转牌下注，S−X = f(P+2X)。所以 X = (S−fP)/(1+2f) = \(fmt(plan.turn,6)) BB。",
                possible ? "符合最小额和筹码单位。河牌 \(bb(plan.behind)) / \(bb(plan.riverPot)) = \(pct(f))。" : "不满足最小下注、后手或 0.5 BB 的离散要求，不能精确实现。"
            ])
        case "C306":
            try drawUnion(frozen:true)
            q.fields = []; q.dead = []
            let allowed = Cards.remaining(q.hero+q.board).filter { !Rank.made(q.hero+q.board+[$0]).flush && !Rank.made(q.hero+q.board+[$0]).straight }
            q.board.append(r.pick(allowed))
            var range = weightRange(t ? 5 : 3,excluding:q.hero+q.board)
            let spare = range.removeLast()
            if v { range[0] = spare }
            let p = amount(12...60), b = amount(6...78)
            let o = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
            let price = o.price(pot:p,bet:b)
            q.condition = "转牌面对有效全下 \(bb(b))，下注前底池 \(bb(p))。每个组合下逐张发完合法河牌，表中为未加权次数。"
            q.columns = ["组合","权重","你赢","平局","你输"]
            for c in range {
                let single = try Odds.calculate(.init(hero:q.hero,board:q.board,range:[Combo(c.a,c.b)]))
                q.rows.append([c.text,fmt(c.weight)]+single.counts.values.map { fmt($0) })
            }
            q.percent("按权重汇总权益",o.equity); q.call(price)
            q.explain("每个对手组合对应 44 张可用河牌，平局折半","所有顺花补牌都保证赢","忽略对手手牌，以 46 为每行分母",[
                "加权胜 \(fmt(o.counts.win))，平 \(fmt(o.counts.tie))，总权重 \(fmt(o.counts.total))。权益 \(pct(o.equity,5))。"
            ]+reach(price))
        case "C307":
            let p = amount(16...45), b = amount(3...9), stack = amount(50...88), initial = b*2+amount(2...10)
            let to = v ? stack : initial
            let book = MathModel.raise(p,b,to)
            let d = cards(4)
            q.condition = "本街开始各余 \(bb(stack))。填出合法行动、跟注成本和剩余筹码，区分可以判分和资料不足的部分。"
            q.frames = [Frame("翻牌","双方有投入，来到转牌底池 \(bb(p))。",Array(d.prefix(3))),Frame("转牌","你下注 \(bb(b))，对手加到 \(bb(to))。",d)]
            let canJam = to < stack
            q.pick("当前合法行动（再加只考虑推满）",["弃牌","跟注","再推"],canJam ? ["弃牌","跟注","再推"] : ["弃牌","跟注"])
            q.number("还需跟入",book.cost); q.number("跟注后自己剩余",stack-to)
            if canJam { q.number("若推满，还要投入",stack-b) }
            let known = v || !t
            q.lines = [known ? "跟注后不再加注，直接摊牌权益 32%。"+(canJam ? "对手面对再推的反应未知。" : "") : "没有提供跟注后河牌模型，也未给再推时的对手反应。"]
            if known { q.number("跟注净额",0.32*book.final-book.cost) }
            q.choose("能否比较全部给定动作",["能","信息不足"],canJam || !known ? "信息不足" : "能")
            q.explain("先核对投入差与行动权，缺失响应的分支不计 EV","清楚待跟额就能知道整条路线谁更优","对手全下后还能继续加注",[
                "补 \(bb(book.cost))，跟入后池 \(bb(book.final))，剩 \(bb(stack-to))。",
                canJam ? "加注到 \(bb(stack)) 还要 \(bb(stack-b))。对方响应未知，不评该线收益。" : "有效全下只剩跟弃两项。",
                known ? "跟注 EV = 32% × \(fmt(book.final)) − \(fmt(book.cost)) = \(signed(0.32*book.final-book.cost))。" : "河牌路线尚缺条件，跟注 EV 未知。"
            ])
        case "C308":
            let d = unpaired(4)
            q.board = d
            q.condition = "单挑翻牌下注获跟，转牌双方均过牌。下表为各自的翻前权重、翻牌到达率和转牌过牌率。按各自范围独立更新，求暗三条的剩余占比。"
            q.columns = ["方","组合","先验","翻牌到达","转牌过牌"]
            var steps = [String]()
            for i in 0...1 {
                let label = i == 0 ? "甲" : "乙", rank = Cards.ranks[d[i]%13]
                let set = r.pick(Cards.combos(rank+rank,excluding:d))
                let hands = [set]+weightRange(t ? 4 : 2,excluding:d+set.cards)
                let prior = hands.map { _ in rate() }
                var pass = hands.map { _ in rate() }
                pass[0] = (v && i == 0) ? 0.8 : 0.2
                let flop = try Ranges.update(hands,blocking:Array(d.prefix(3)),frequencies:prior)
                let turn = try Ranges.update(flop,blocking:d,frequencies:pass)
                for j in hands.indices { q.rows.append([label,hands[j].text,fmt(hands[j].weight),pct(prior[j]),pct(pass[j])]) }
                let sets = try turn.filter { c in try Rank.evaluate(c.cards+d)/1_000_000 == 3 && c.a%13 == c.b%13 }
                let weight = sets.reduce(0.0) { $0+$1.weight }
                q.percent(label+"的暗三条后验占比",weight)
                steps.append(label+" 逐手乘先验 × 翻牌到达 × 过牌率，归一后，暗三条合计 "+pct(weight,5)+"。")
            }
            q.explain("逐街更新后按各自范围的到达权重归一","过牌后排除全部暗三条","只乘转牌过牌率忽略翻牌信息",steps)
        default: throw LabError(id)
        }
    }

    mutating func secondBarrel() throws {
        let d = unpaired(5), flop = Array(d.prefix(3))
        let top = flop.map { $0%13 }.max()!
        let topHand = r.pick(Cards.pairs(Cards.remaining(d)).filter {
            ($0.a%13 == top || $0.b%13 == top) && (try? Rank.topPairLabel($0,board:flop)) == "顶对"
        })
        let left = weightRange(t ? 3 : 2,excluding:d+topHand.cards)
        let right = [Combo(topHand.a,topHand.b,v ? 5 : 1)]+weightRange(2,excluding:d+topHand.cards+left.flatMap(\.cards))
        let calls = [0.95,0.25,0.55], p = 2*amount(6...18), b = p/2
        q.board = flop
        q.condition = "翻牌下注获跟，转牌底池 \(bb(p))。你持表中某手，转牌可过牌或下注 \(bb(b))，对手只跟或弃，随后直接摊牌。"
        q.lines = ["双方已按翻牌行动过滤。你　"+rangeLine(left),"对手　"+rangeLine(right)+"。三手跟注率依次 95%、25%、55%。",
                   "表内按上述顺序列出你的逐组合河牌权益。每张候选转牌都是独立局面。"]
        q.columns = ["转牌","你的牌","对手 1","对手 2","对手 3"]
        var details = [String]()
        for turn in d.suffix(2) {
            var keep = [String]()
            for h in left {
                let equities = try right.map { try Odds.calculate(.init(hero:h.cards,board:flop+[turn],range:[$0])).equity }
                let tree = try ResponseTree(pot:p,size:b,equity:equities,weights:right.map(\.weight),calls:calls)
                if tree.bet > tree.check+1e-9 { keep.append(h.text) }
                q.rows.append([Cards.label(turn),h.text]+equities.map { pct($0,5) })
                details.append(Cards.label(turn)+" · "+h.text+"　过牌 "+bb(tree.check)+"，下注 "+bb(tree.bet)+"。")
            }
            q.pick(Cards.label(turn)+" 上下注严格优于过牌",left.map(\.text),keep)
        }
        q.explain("对每张转牌重新枚举，再以条件跟注率计净额","在两张转牌上沿用翻牌权益","选原始摊牌权益最高的牌就够",details)
    }
}
