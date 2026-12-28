import PokerCore

extension Workshop {
    /// Always sample dead cards to preserve the seeded sequence, even for
    /// lessons that reuse the draw without revealing any dead cards.
    @discardableResult
    mutating func dealComboDraw(varyBoard: Bool = false) -> [Int] {
        let patterns = [[0,1,3,4,7],[0,1,2,3,7],[0,2,3,4,6],[0,3,4,5,6]]
        let shape = r.pick(t ? [patterns[2],patterns[3]] : patterns)
        let low = r.int(0...(12-shape.max()!))
        let ranks = r.shuffle(shape.map { $0+low }), suits = r.shuffle([0,1,2,3])
        let suited = ranks.prefix(4).map { $0+13*suits[0] }
        q.hero = Array(suited.prefix(2))
        let original = [suited[2],suited[3],ranks[4]+13*suits[1]]
        let replacement = ranks[3]+13*suits[2]
        q.board = [original[0],varyBoard ? replacement : original[1],original[2]]
        return cards(t ? 3 : r.int(0...1),excluding:q.hero+original+[replacement])
    }

    private mutating func drawUnion() throws {
        q.dead = dealComboDraw(varyBoard:v)
        let known = q.hero+q.board
        let (straight,flush) = try Rank.outs(known,dead:q.dead)
        let outs = straight.union(flush), overlap = straight.intersection(flush)
        q.condition = "下一张转牌能让你成顺或成花。选出全部这样的牌，已知死牌不再发出。"
        q.cards("点选所有补牌",Cards.remaining(known+q.dead),Array(outs))
        q.explain("把两类实体牌取并集","把听顺张数与听花张数直接相加","先除去未知的对手底牌",[
            "顺子补牌 \(straight.count) 张 · \(Cards.show(straight.sorted()))",
            "同花补牌 \(flush.count) 张 · \(Cards.show(flush.sorted()))",
            "重复 \(overlap.count) 张 \(Cards.show(overlap.sorted()))。并集为 \(straight.count) + \(flush.count) − \(overlap.count) = \(outs.count) 张。",
            "下一张命中率 \(outs.count)/\(47-q.dead.count) = \(pct(Double(outs.count)/Double(47-q.dead.count)))。成牌后仍可能被反超。"
        ],hint:"先列出能补齐五个连续点数的牌，再逐张圈出同花补牌。")
    }

    mutating func handSkills() throws {
        switch id {
        case "A101":
            let focus = t ? r.pick([0,1]) : r.index(4)
            var chosen = [Int]()
            for _ in 0..<1500 {
                let d = cards(10), shared = Array(d[4...8])
                let h = Array(d[0...1]), v = Array(d[2...3])
                let a = try Rank.evaluate(h+shared), b = try Rank.evaluate(v+shared)
                if focus == 0 && (a != b || a != (try? Rank.evaluate(shared))) { continue }
                if focus == 1 && (a == b || a/1_000_000 != b/1_000_000) { continue }
                if focus >= 2 {
                    let best = try Rank.bestFive(h+shared)
                    if !best.allSatisfy({ Set($0).intersection(h).count == focus-1 }) { continue }
                }
                chosen = d; break
            }
            guard !chosen.isEmpty else { throw LabError("未能构造指定的最佳五张情形") }
            q.hero = Array(chosen[0...1]); q.other = Array(chosen[2...3])
            q.board = Array(chosen[4...7])+[chosen[v ? 9 : 8]]
            let a = try Rank.evaluate(q.hero+q.board), b = try Rank.evaluate(q.other+q.board)
            let best = try Rank.bestFive(q.hero+q.board)
            let theirs = try Rank.bestFive(q.other+q.board)
            q.condition = "双方亮牌。为你自己选择最佳五张，比较对手的最强组合。等价的五张均可。"
            q.fields.append(Field(title:"你的最佳五张",kind:.cards,options:(q.hero+q.board).map(Cards.label),acceptable:best.map { $0.map(Cards.label) },requiredCount:5))
            let result = a > b ? "我赢" : a == b ? "平分" : "对手赢"
            q.choose("摊牌结果",["我赢","平分","对手赢"],result)
            q.explain("只比较两边最佳五张的点数序列","双方都必须用两张底牌","点数相同再比较花色大小",[
                "各枚举 C(7,5)=21 种选法。你是\(Cards.categories[a/1_000_000])，\(Cards.show(best[0]))。",
                "对手是\(Cards.categories[b/1_000_000])，\(Cards.show(theirs[0]))。依次比较牌型、主要点数和踢脚，结果为\(result)。"
            ])
        case "A102":
            let stage = r.pick([0,3,4]), n = t ? 1 : r.index(2), dead = r.int(0...3)
            let d = cards(2+stage+2+dead)
            q.hero = Array(d.prefix(2)); q.board = Array(d.dropFirst(2).prefix(stage))
            q.other = Array(d.dropFirst(stage+2).prefix(n+(v ? 1 : 0))); q.dead = Array(d.suffix(dead))
            let known = q.hero+q.board+q.other+q.dead
            q.condition = "从你的视角抽下一张公共牌。对手共两张底牌，未展示的部分完全未知，没有其他信息。"
            q.cards("先标出全部已知实体牌",Cards.deck,known)
            q.number("下一张有多少种可能",Double(52-known.count),"张",tolerance:0)
            q.explain("只扣除已知牌和亮出的死牌","暗牌已发出就要直接扣掉","死牌也可以重新发出",[
                "手牌 \(q.hero.count)，公共牌 \(stage)，亮出 \(q.other.count)，死牌 \(dead)。","52 − \(known.count) = \(52-known.count)。暗牌位置未知，不改变边际分母。"
            ])
        case "A103": try drawUnion()
        case "A104":
            let d = cards(5)
            q.hero = Array(d.prefix(2)); q.board = Array(d.suffix(3))
            q.dead = cards(t ? 3 : 0,excluding:d)
            let deck = Cards.remaining(d+q.dead)
            let suit = r.index(4)
            let pool = deck.filter { $0/13 == suit || (t && $0%13 == d[0]%13) }
            let n = Double(deck.count), o = Double(pool.count), p = 1-(n-o)/n*(n-o-1)/(n-1)
            q.condition = "固定目标为 \(Cards.show(pool))。"+(v ? "目前只付到转牌，想看河牌可能还要付费。" : "已经全下，转河两张均可看完。")
            q.percent("下一张命中",o/n)
            q.percent("假设两张都发出，至少中一次",p)
            q.choose("当前价格保证能看到几张？",["一张","两张"],v ? "一张" : "两张")
            q.explain("无放回，先求两张都不中的概率","直接把单张命中率乘二","只要有两张待发就一定能免费看完",[
                "N = \(Int(n))，O = \(Int(o))，下一张为 O/N = \(pct(o/n))。",
                "至少命中一次 = 1−[(N−O)/N]×[(N−O−1)/(N−1)] = \(pct(p))。是否需要再付费影响当前决策，不改变这个条件事件。"
            ])
        case "A105": try dirtyOuts()
        case "A106": try backdoors()
        case "A107":
            let dead = r.int(0...5), n = 47-dead, k = t ? 2 : r.int(1...2)
            let o = r.int(1...18)+(v ? 1 : 0)
            q.dead = cards(dead)
            let precise = 1-Double(Cards.choose(n-o,k))/Double(Cards.choose(n,k)), rough = Double(2*k*o)
            q.condition = "翻牌已发，除手牌和三张公共牌，另知 \(dead) 张死牌。固定 \(o) 张补牌，还能连续看 \(k) 张。"
            q.slider("二四法则的估计值",rough,100)
            q.percent("精确命中概率",precise)
            q.number("估计减精确，保留正负号",rough-precise*100,"个百分点")
            q.explain("用同一固定补牌集合计算无放回概率","直接把两次命中视为独立事件","二四法则在任何补牌数都精确",[
                "速估 \(o) × \(2*k) = \(fmt(rough))%。精确为 1−C(\(n-o),\(k))/C(\(n),\(k)) = \(pct(precise,5))。",
                "误差 \(fmt(rough-precise*100,4)) 个百分点。命中率本身也不等于最终权益。"
            ])
        case "A108":
            let rank = r.index(13), suits = r.shuffle([0,1,2,3])
            let h = suits.prefix(2).map { $0*13+rank }
            let extra = 13*suits[2]+rank, rest = cards(6,excluding:h+[extra])
            let board = Array(rest.prefix(4)), enemy = Array(rest.suffix(2))
            func swap(_ c: Int) -> Int { c%13 + 13*(c/13 == suits[0] ? suits[2] : c/13 == suits[2] ? suits[0] : c/13) }
            q.hero = h; q.board = board; q.other = enemy
            let input = OddsInput(hero:h,board:board,range:[Combo(enemy[0],enemy[1])])
            let afterH = h.map(swap), afterB = v ? board : board.map(swap), afterO = v ? enemy : enemy.map(swap)
            let orig = try Odds.calculate(input), after = try Odds.calculate(.init(hero:afterH,board:afterB,range:[Combo(afterO[0],afterO[1])]))
            q.condition = "转牌明牌。\(v ? "只给第一张底牌换色" : "全桌交换两种花色")，比较发完河牌后的权益。"
            q.lines = ["新手牌 \(Cards.show(afterH))，新公牌 \(Cards.show(afterB))，对手 \(Cards.show(afterO))。"]
            q.percent("原权益",orig.equity); q.percent("新权益",after.equity)
            q.choose("是否变化",["不变","变化"],orig.counts == after.counts ? "不变" : "变化")
            q.explain("整体换色是双射，局部换色需重新枚举","口袋对子只要换色就改变权益","换一张牌永远保持同花阻断",[
                "前后各有 44 张合法河牌。原胜平负 \(orig.counts.values.map { Int($0) })，新胜平负 \(after.counts.values.map { Int($0) })。",
                "原权益 \(pct(orig.equity))，新权益 \(pct(after.equity))。全桌置换不改变牌力次序。"
            ])
        default: throw LabError(id)
        }
    }

    mutating func dirtyOuts() throws {
        let ranks = r.sample(Array(0..<13),5), s = r.shuffle([0,1,2,3])
        let blocked = r.index(2) == 0
        let x = ranks[0], y = ranks[1], z = ranks[2]
        q.board = [x+13*s[0],y+13*s[0],z+13*s[1]]
        q.hero = [(blocked ? z : ranks[3])+13*s[0],ranks[4]+13*s[0]]
        let trips = t != v
        q.other = [x+13*s[2],(trips ? x : y)+13*s[3]]
        let all = Cards.remaining(q.board+q.hero+q.other)
        let hits = all.filter { $0/13 == s[0] }
        let dirty = try hits.filter { c in
            try Rank.evaluate(q.hero+q.board+[c]) < Rank.evaluate(q.other+q.board+[c])
        }
        q.condition = "面对已知的\(trips ? "暗三条" : "两对")，找出转牌让自己成花、却仍然落后的牌。暂不发河牌。"
        q.cards("只点出脏补牌",all,dirty)
        q.explain("逐张比较转牌后的双方最佳五张","成花就必然领先","转牌暂时领先就算最终胜出",[
            "能成花的 \(hits.count) 张为 \(Cards.show(hits))。",
            dirty.isEmpty ? "逐张比较，成花时没有落后。仍需考虑河牌反超。" : "其中 \(Cards.show(dirty)) 也给对手组成了更强的牌。"
        ])
    }

    mutating func backdoors() throws {
        let s = r.shuffle([0,1,2,3]), start = r.int(0...2)
        let ranks = r.shuffle([0,2,4,7,10].map { $0+start })
        q.hero = [ranks[0]+13*s[0],ranks[1]+13*s[0]]
        q.board = [ranks[2]+13*s[v ? 3 : 0],ranks[3]+13*s[1],ranks[4]+13*s[2]]
        let visible = q.hero+q.board, deck = Cards.remaining(visible)
        var groups = [[String]](repeating:[],count:4)
        for a in deck { for b in deck where b != a {
            let about = Rank.made(visible+[a,b])
            groups[(about.straight ? 1 : 0)+(about.flush ? 2 : 0)].append(Cards.label(a)+" → "+Cards.label(b))
        }}
        var paths = [String]()
        for group in groups where !group.isEmpty { paths += r.sample(group,min(group.count,t ? 3 : 2)) }
        let success = groups.dropFirst().flatMap { $0 }
        q.condition = "翻牌尚未成顺或成花。按先转后河的顺序选出两张发完能成顺或成花的路径。"
        q.pick("所有达标路径",r.shuffle(paths),paths.filter(success.contains))
        q.number("全部有序发牌中达标路径总数",Double(success.count),"条",tolerance:0)
        q.explain("逐对枚举，两种目标重合的路径只计一次","转河允许抽到同一张实体牌","把两种路径数相加且不减交集",[
            "总路径 47 × 46 = 2,162。只成顺 \(groups[1].count)，只成花 \(groups[2].count)，两者兼有 \(groups[3].count)。",
            "合计 \(success.count)，概率 \(pct(Double(success.count)/2162))。先后对调是不同有序路径。"
        ])
    }
}
