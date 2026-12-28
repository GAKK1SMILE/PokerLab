import PokerCore

extension Workshop {
    /// All streets are dealt from a supported history. The same prior and
    /// frequencies are used in the river counterfactual.
    mutating func reconstruct() throws {
        let dealt = cards(8)
        q.hero = Array(dealt.prefix(2))
        let flop = Array(dealt[2...4]), turn = flop+[dealt[5]], river = turn+[dealt[v ? 7 : 6]]
        let initial = weightRange(t ? 6 : 4,excluding:dealt)
        let rates = initial.map { _ in [rate(),rate(),rate()] }
        var range = initial
        var posteriors = [String]()
        for i in 0..<3 {
            range = try Ranges.update(range,blocking:q.hero+[flop,turn,river][i],frequencies:rates.map { $0[i] })
            posteriors.append(range.map { pct($0.weight) }.joined(separator:" / "))
        }
        let open = r.pick([2.0,2.5,3.0]), p0 = 2*open+0.5
        let b1 = amount(2...5), b2 = amount(4...12), b3 = amount(6...34)
        let p = p0+2*(b1+b2)
        q.condition = "六人桌 100 BB，BTN 是你。候选为 BB 跟入后的相对权重。各街按表中给定行动的条件概率更新，其他已记录动作概率为 1。"
        q.frames = [
            Frame("翻前","UTG、HJ、CO 弃。你加到 \(bb(open))，SB 弃，BB 跟。底池 \(bb(p0))。"),
            Frame("翻牌","BB 过牌，你下注 \(bb(b1))，BB 跟注。",flop),
            Frame("转牌","BB 下注 \(bb(b2))，你跟注。",turn),
            Frame("河牌","底池 \(bb(p))，BB 下注 \(bb(b3))。只比较跟弃。",river)
        ]
        q.columns = ["对手","初始","翻牌跟","转牌下注","河牌下注"]
        q.rows = initial.indices.map { i in [initial[i].text,fmt(initial[i].weight)] + rates[i].map { pct($0) } }
        let odds = try Odds.calculate(.init(hero:q.hero,board:river,range:range))
        let price = odds.price(pot:p,bet:b3)
        q.percent("最终 \(initial[0].text) 占比",range[0].weight)
        q.percent("你的摊牌权益",odds.equity)
        q.call(price)
        q.explain("各街持续乘以条件概率，最后用相容权重归一","只按最后一次下注概率重置范围","用一次亮牌改判之前的选择",[
            "按表格顺序，翻牌后 \(posteriors[0])。","转牌后 \(posteriors[1])。","河牌后 \(posteriors[2])。你的权益 \(pct(odds.equity,4))。"
        ]+reach(price))
        let shown = range[r.weighted(range.map(\.weight))]
        q.showdown = "原记录继续跟注。BB 亮出 \(shown.text)。这次摊牌不参与评分。"
    }

    mutating func riverSkills() throws {
        if id == "C402" { return try riverChoice() }
        if id == "C408" { return try reconstruct() }
        let p = amount(5...20)*2, b = r.pick([0.25,0.5,0.75,1])*p
        switch id {
        case "C401","E306":
            var range = [Combo]()
            for _ in 0..<120 {
                let d = unpaired(6), sorted = d.prefix(5).sorted { $0%13 > $1%13 }
                let hero = [(sorted[1]+13)%52,d[5]], board = Array(d.prefix(5))
                let mine = try Rank.evaluate(hero+board)
                if mine/1_000_000 != 1 { continue }
                let pool = Cards.pairs(Cards.remaining(hero+board))
                let weaker = try pool.filter { c in
                    let score = try Rank.evaluate(c.cards+board)
                    return score/1_000_000 == 1 && score < mine
                }
                let stronger = try pool.filter { try Rank.evaluate($0.cards+board) > mine }
                let tie = try pool.filter { try Rank.evaluate($0.cards+board) == mine }
                guard weaker.count >= 3, stronger.count >= 2, !tie.isEmpty else { continue }
                q.hero = hero; q.board = board
                range = r.sample(weaker,3)+r.sample(stronger,2)+[r.pick(tie)]
                break
            }
            guard !range.isEmpty else { throw LabError("没有构成薄价值比较的河牌") }
            var callRates = range.map { _ in rate(4...19) }
            if v { for j in 0..<3 { callRates[j] /= 2 } }
            q.condition = "河牌对手已过牌，你最后行动。底池 \(bb(p))，可选择下注 \(bb(b)) 或过牌。对手仅跟或弃，平分各半。"
            let tree = try response(p,b,range,callRates)
            if id == "E306" {
                q.pick("更差且有跟注概率的组合",range.map(\.text),Array(range.prefix(3)).map(\.text))
                q.pick("更强但有弃牌概率的组合",range.map(\.text),Array(range[3...4]).map(\.text))
                q.number("下注相对过牌的增益",tree.bet-tree.check)
            }
            q.number("过牌摊牌 EV",tree.check); q.number("下注 EV",tree.bet)
            q.action("在已给定的两条路线中选择",["下注","过牌"],[tree.bet,tree.check],model:"河牌跟弃树")
            q.explain("逐组合计入被差牌支付和撞上强牌的净额","只要过半组合比我差就必下注","平分和完全获胜的贡献相同",treeSteps(tree))
        case "C403": try bluffBlockers(p,b)
        case "C404":
            let s = r.shuffle([0,1,2,3])
            let ranks = r.sample(Array(0..<13),7)
            let board = [ranks[0]+13*s[0],ranks[1]+13*s[0],ranks[2]+13*s[1],ranks[3]+13*s[2],ranks[4]+13*s[3]]
            let pairRank = ranks.prefix(5).min()!
            let low = r.pick((0...3).map { $0*13+pairRank }.filter { !board.contains($0) })
            let miss = [ranks[5]+s[0]*13,ranks[6]+s[0]*13]
            // Select a river that leaves both the suited hand and the small pair short of a straight.
            let weak = [low,miss[1]]
            if Rank.made(miss+board).straight || Rank.made(weak+board).straight {
                for _ in 0..<64 {
                    let rr = r.sample(Array(0..<13),7)
                    let b2 = board.indices.map { board[$0]/13*13+rr[$0] }
                    let h2 = [rr[5]+s[0]*13,rr[6]+s[0]*13]
                    let second = (b2.min(by:{ $0%13 < $1%13 })!+13)%52
                    if !Rank.made(h2+b2).straight && !Rank.made([second,h2[1]]+b2).straight {
                        q.hero = v ? [second,h2[1]] : h2
                        q.board = b2
                        try missedTree(p,b,excluded:b2+h2+[second])
                        return
                    }
                }
                throw LabError("没有找到合适的落空结构")
            }
            q.board = board; q.hero = v ? weak : miss
            try missedTree(p,b,excluded:board+miss+[low])
        case "C405":
            for _ in 0..<80 {
                let board = cards(5)
                let hands = try Rank.nuts(board:board).hands
                if let h = hands.first(where:{ c in hands.allSatisfy { $0.conflicts(c.cards) } }) {
                    q.board = board; q.hero = h.cards; break
                }
            }
            guard !q.hero.isEmpty else { throw LabError("未找到独赢坚果") }
            let sizes = [p/4,p/2,p,p*1.5], labels = sizes.map(bb)
            var rates = [rate(10...20),rate(7...16),rate(3...12),rate(1...9)]
            if v { rates[2] += 0.25 }
            let values = zip(sizes,rates).map(*)
            q.condition = "河牌独赢坚果，已逐组合核对。底池 \(bb(p))，对手只跟弃，各尺度均可支付。"
            q.columns = ["下注额","跟注率"]; q.rows = sizes.indices.map { [labels[$0],pct(rates[$0])] }
            q.number("相对过牌的最高额外收益",values.max()!)
            q.action("选择最优尺度（并列均可）",labels,values.map { $0+p },model:"河牌坚果定价")
            q.explain("底池已保证赢得，只比较各档额外支付","下注越大，收益一定越高","只需要选择跟注率最高的一档",[
                "当前是\(Cards.categories[(try Rank.evaluate(q.hero+q.board))/1_000_000])，所有相容对手均更弱。",
                "各档下注额乘跟注率得 "+values.map(bb).joined(separator:"、")+"。最大的额外收益为 \(bb(values.max()!))。"
            ])
        case "C406":
            let range = try riverInput(requireTie:t)
            let lead = amount(2...6), raised = lead*r.pick([2.5,3,4])+(v ? 4 : 0)
            let behind = t ? lead*4+4 : 90.0
            let odds = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
            let price = Price(pot:p+lead,bet:raised,cost:raised-lead,equity:odds.equity)
            q.condition = "河牌初始池 \(bb(p))，双方各余 \(bb(behind))。你先下 \(bb(lead))，对手加到 \(bb(raised))。只比较跟弃。"
            q.lines = ["加注范围　"+rangeLine(range)]
            q.number("本次还需投入",price.cost); q.percent("跟注保本权益",price.threshold); q.call(price)
            q.explain("首注已经在底池中，只为本次补差付费","把加到额再全额支付一次","可以把原下注从弃牌基准中退回",[
                "权益 \(pct(odds.equity))。先注与原池合计 \(bb(p+lead))，对手投入 \(bb(raised))。"
            ]+reach(price))
        case "C407": try induce(p,b)
        default: throw LabError(id)
        }
    }
    mutating func missedTree(_ p: Double,_ b: Double,excluded: [Int]) throws {
        let range = weightRange(t ? 7 : 5,excluding:excluded)
        let calls = range.map { _ in rate() }
        q.condition = "翻牌两同花，转河都没有补成这门花。现在底池 \(bb(p))，你有位置，可过牌或下注 \(bb(b))。对手无加注。"
        let tree = try response(p,b,range,calls)
        q.number("过牌收益",tree.check); q.number("下注相对过牌的增益",tree.bet-tree.check)
        q.action("如何处理本手",["过牌","下注"],[tree.check,tree.bet],model:"河牌跟弃树")
        q.explain("对照过牌可赢的份额，扣除诈唬的机会成本","所有落空听牌过牌收益都为零","只看对手跟注率就够了",treeSteps(tree))
    }
    mutating func bluffBlockers(_ pot: Double,_ bet: Double) throws {
        for _ in 0..<60 {
            let d = unpaired(9), board = Array(d.prefix(5))
            let h1 = Array(d[5...6]), h2 = Array(d[7...8]), alt = [(d[5]+13)%52,d[6]]
            let scores = try [h1,h2,alt].map { try Rank.evaluate($0+board) }
            guard scores.allSatisfy({ $0/1_000_000 == 0 }) else { continue }
            let all = Cards.pairs(Cards.remaining(board))
            let strong = try all.filter { try Rank.evaluate($0.cards+board) > scores.max()! }
            let relevant = [h1[0],h2[0],alt[0]]
            let shared = strong.filter { !$0.conflicts(h1+h2+alt) }
            guard shared.count > 5 else { continue }
            var range = r.sample(shared,5)
            for c in relevant {
                let options = strong.filter { $0.conflicts([c]) && !range.contains($0) && $0.cards.filter(relevant.contains).count == 1 }
                if !options.isEmpty { range.append(r.pick(options)) }
            }
            guard range.count == 8 else { continue }
            let a = v ? alt : h1
            let calls = [true,true,false,false,false,true,false,r.index(2) == 0]
            q.board = board
            q.condition = "河牌底池 \(bb(pot))，下注 \(bb(bet))。甲 \(Cards.show(a))，乙 \(Cards.show(h2))，两手对合法候选都摊牌必输。候选等权。"
            q.columns = ["对手","面对下注"]; q.rows = range.indices.map { [range[$0].text,calls[$0] ? "跟注" : "弃牌"] }
            var values = [Double](), detail = [String]()
            for (label,hero) in [("甲",a),("乙",h2)] {
                let live = range.indices.filter { !range[$0].conflicts(hero) }
                let folds = live.filter { !calls[$0] }.count, f = Double(folds)/Double(live.count)
                q.pick(label+" 挡住的所有组合",range.map(\.text),range.filter { $0.conflicts(hero) }.map(\.text))
                values.append(MathModel.bluff(pot,bet,f))
                detail.append(label+" 的弃牌率 \(folds)/\(live.count) = \(pct(f))，纯诈唬 EV \(signed(values.last!))。")
            }
            q.action("选纯诈唬收益较高的候选",["甲","乙"],values,model:"河牌纯诈唬")
            q.explain("分别移除被挡住的跟牌与弃牌，再计算新分母","有高花色阻断就必然适合诈唬","只移除跟注牌，不改变弃牌池",detail)
            return
        }
        throw LabError("找不到两手零摊牌价值候选")
    }
    mutating func induce(_ p: Double,_ b: Double) throws {
        for _ in 0..<60 {
            let s = r.shuffle([0,1,2,3]), ranks = r.sample(Array(0..<13),7)
            let board = [ranks[0]+s[0]*13,ranks[1]+s[0]*13,ranks[2]+s[1]*13,ranks[3]+s[2]*13,ranks[4]+s[3]*13]
            let hero = [ranks[2]+s[2]*13,ranks[2]+s[3]*13]
            let miss = Combo(ranks[5]+s[0]*13,ranks[6]+s[0]*13)
            if Rank.made(miss.cards+board).straight || Rank.made(hero+board).straight { continue }
            q.board = board; q.hero = hero
            let range = [miss]+weightRange(4,excluding:board+hero+miss.cards)
            let calls = range.map { _ in rate() }
            var stabs = range.map { _ in rate() }
            stabs[0] = v ? 0.8 : 0.2
            let qv = try range.map { try Odds.calculate(.init(hero:hero,board:board,range:[$0])).equity }
            let tree = try ResponseTree(pot:p,size:b,equity:qv,weights:range.map(\.weight),calls:calls)
            let size = p*0.75
            let total = range.reduce(0.0) { $0+$1.weight }
            var check = 0.0
            for i in range.indices {
                let passive = qv[i]*p
                let call = Price(pot:p,bet:size,equity:qv[i]).ev
                check += range[i].weight*((1-stabs[i])*passive+stabs[i]*call)/total
            }
            q.condition = "河牌你在前位，底池 \(bb(p))。可领打 \(bb(b))，对方只跟弃。也可过牌，若对手下注 \(bb(size)) 则你总跟。"
            q.columns = ["对手","权重","跟领打","你过后下注","你权益"]
            q.rows = range.indices.map { [range[$0].text,fmt(range[$0].weight),pct(calls[$0]),pct(stabs[$0]),pct(qv[$0])] }
            q.number("主动下注净额",tree.bet); q.number("过牌跟注计划净额",check)
            q.action("比较两条线路",["主动下注","过牌跟注"],[tree.bet,check],model:"河牌诱导")
            q.explain("诱导线同时包含对方下注和随后过牌的分支","只要对手能诈唬就总该过牌","主动下注与被诱导下注的范围必相同",[
                "主动下注的跟弃分支合计 \(signed(tree.bet))。",
                "每组过牌跟注计划 = (1−下注率)qP + 下注率 × [q(P+2B)−B]，加权合计 \(signed(check))。"
            ])
            return
        }
        throw LabError("无法生成诱导牌面")
    }
}
