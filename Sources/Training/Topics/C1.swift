import PokerCore

extension Workshop {
    mutating func unpaired(_ n: Int) -> [Int] {
        let ranks = r.sample(Array(0..<13),n)
        return ranks.map { $0+13*r.index(4) }
    }
    func weightedHoldings(_ chart: TeachingTable, board: [Int], action: Int) -> [Combo] {
        chart.rows.keys.sorted().flatMap { name -> [Combo] in
            let w = chart.rows[name]![action]
            if w <= 0 { return [] }
            return Cards.combos(name,excluding:board).map { Combo($0.a,$0.b,w) }
        }
    }
    func grouped(_ pairs: [Combo], board: [Int]) throws -> [String:Double] {
        var result = ["超对":0.0,"顶对":0.0,"其余":0.0]
        for hand in pairs { result[try Rank.topPairLabel(hand,board:board),default:0] += hand.weight }
        return result
    }
    func ranked(_ x: Double,_ y: Double) -> String { abs(x-y) < 1e-9 ? "相同" : x > y ? "甲" : "乙" }
    mutating func structure() throws {
        switch id {
        case "C101":
            let suit = r.shuffle([0,1,2,3]), ranks = r.sample(Array(0..<13),3)
            let paired = r.index(4) == 0, style = paired ? 2 : r.index(3)
            let suits = [suit[0],style == 0 ? suit[0] : suit[1],v ? (style == 2 ? suit[0] : suit[3]) : style == 2 ? suit[2] : suit[0]]
            q.board = [ranks[0]+13*suits[0],(paired ? ranks[0] : ranks[1])+13*suits[1],ranks[2]+13*suits[2]]
            let set = Set(q.board.map { $0%13 }), colors = Set(suits).count
            let straight = set.count == 3 && ((0...8).contains { set.isSubset(of:Set($0...($0+4))) } || set.isSubset(of:[12,0,1,2,3]))
            let names = ["彩虹","两同花","单色","对子面","可用两张底牌直接成顺","可用两张底牌凑到至少四张同花色"]
            let flags = [colors == 3,colors == 2,colors == 1,set.count == 2,straight,colors <= 2]
            q.condition = "仅看翻牌。判断客观属性，顺子包括 A2345。暂不假设任何翻前范围。"
            q.pick("选出全部成立的描述",names,names.indices.filter { flags[$0] }.map { names[$0] })
            q.explain("分别看不同花色数、不同点数和五连窗口","用最高点数单独决定牌面结构","两同花翻牌一定已有成花",[
                "共有 \(colors) 种花色、\(set.count) 个点数。两张底牌至多新增两张同花色牌。",
                straight ? "三个不同点数能同时放入一个五连窗口，余下两点可由底牌补齐。" : "没有五连窗口能用这三张牌再加两张底牌组成顺子。"
            ])
        case "C102":
            let raw = cards(3), replacement = r.pick(Cards.deck.filter { $0/13 == raw[2]/13 && !raw.contains($0) })
            q.board = Array(raw.prefix(2))+[v ? replacement : raw[2]]
            let original = try Rank.nuts(board:raw)
            let current = try Rank.nuts(board:q.board)
            var list = weightRange(6,excluding:raw+[replacement])
            if !t {
                let nuts = Set(original.hands.map(\.key))
                list = Array(original.hands.prefix(2))+list.filter { !nuts.contains($0.key) }
            }
            let legal = list.filter { !$0.conflicts(q.board) }
            let winners = Set(current.hands.map(\.key))
            let correct = legal.filter { winners.contains($0.key) }.map(\.text)
            q.condition = "翻牌绝对坚果以全部合法底牌为基准。候选范围 "+rangeLine(list)+"。先移除冲突。"
            q.choose("绝对坚果的牌型",Cards.categories,Cards.categories[current.score/1_000_000])
            q.pick("范围中所有绝对坚果",list.map(\.text),correct)
            q.explain("枚举完整牌堆求上界，再与所列范围相交","所列范围中最强的一手总是绝对坚果","只比较自己的两张底牌",[
                "从 49 张里选两张，比较 1,176 个组合。绝对坚果是\(Cards.categories[current.score/1_000_000])，共 \(winners.count) 组。",
                "例如 \(current.hands.prefix(4).map(\.text).joined(separator:"、"))。候选范围中有 \(correct.count) 组。"
            ])
        case "C103":
            q.board = unpaired(3)
            let position = (r.index(4)+(v ? 1 : 0))%4
            let chart = ChartBook.opening(ChartBook.seats[position])
            let pool = weightedHoldings(chart,board:q.board,action:1)
            let groups = try grouped(pool,board:q.board)
            let sum = pool.reduce(0) { $0+$1.weight }
            let sample = r.sample(pool,t ? 7 : 5)
            let labels = try sample.map { try Rank.topPairLabel($0,board:q.board) }
            q.condition = chart.context+"。按开池到 2.5 BB 后的合法组合分组，仅最佳五张恰为一对时计顶对或超对。"
            q.lines = [chart.source,"下表是本题完整开池范围。每格先扣冲突，再乘开池概率。"]
            q.columns = ["开池率","起手牌（同一行等频）"]
            for w in [1.0,0.5] { q.rows.append([pct(w),chart.rows.keys.sorted().filter { chart.rows[$0]![1] == w }.joined(separator:" ")]) }
            for name in ["顶对","超对"] {
                q.pick("抽查组合中的"+name,sample.map(\.text),sample.indices.filter { labels[$0] == name }.map { sample[$0].text })
                q.percent("完整范围中"+name+"占比",groups[name]!/sum)
            }
            q.explain("分类以当前最佳五张为准，再按开池权重汇总","手里有翻牌最高点数就一定只是顶对","忽略被公共牌挡住的组合",[
                "有效组合权重合计 \(fmt(sum))。顶对 \(fmt(groups["顶对"]!))，超对 \(fmt(groups["超对"]!))，其余 \(fmt(groups["其余"]!))。",
                "三类互斥，按各自权重除以总权重。"
            ])
        case "C104","C105":
            let d = cards(6)
            q.board = id == "C104" && v ? Array(d.suffix(3)) : Array(d.prefix(3))
            let a = weightRange(t ? 3 : 2,excluding:d), b = weightRange(3,excluding:d+a[0].cards)
            let equity = try Ranges.joint(a,b,board:q.board)
            let threshold = r.int(1...3)+(v && id == "C105" ? 1 : 0)
            q.condition = "单加注池。甲为 BTN，乙为 BB。以相容底牌对的联合权重为分母，比较双方摊牌权益。"
            q.lines = ["甲　"+rangeLine(a),"乙　"+rangeLine(b),"每一行的权益由所有合法转河精确枚举。"]
            q.columns = ["甲","乙","甲权益"]
            var wa = 0.0, wb = 0.0, sum = 0.0
            for x in a { for y in b where !x.conflicts(y.cards) {
                let w = x.weight*y.weight
                let o = try Odds.calculate(.init(hero:x.cards,board:q.board,range:[y]))
                q.rows.append([x.text,y.text,pct(o.equity,5)])
                if try Rank.evaluate(x.cards+q.board)/1_000_000 >= threshold { wa += w }
                if try Rank.evaluate(y.cards+q.board)/1_000_000 >= threshold { wb += w }
                sum += w
            }}
            if id == "C105" {
                q.lines.append("本题强牌指当前达到\(Cards.categories[threshold])或更强的牌。")
                q.choose("强牌占比更高",["甲","乙","相同"],ranked(wa,wb))
            } else { q.percent("甲方平均权益",equity) }
            q.choose("平均权益更高",["甲","乙","相同"],ranked(equity,1-equity))
            q.explain("只对相容组合对按双方权重乘积求和","最强的一手决定平均权益","强牌比例和平均权益总是同序",[
                "联合分母 \(fmt(sum))，甲平均权益 \(pct(equity,4))，乙 \(pct(1-equity,4))。",
                "若以\(Cards.categories[threshold])及以上为强牌，对应占比为甲 \(pct(wa/sum))，乙 \(pct(wb/sum))。两个问题的排序可能不同。"
            ])
        case "C106":
            let ranks = r.sample(Array(0..<13),3), ss = r.shuffle([0,1,2,3])
            let x = ranks[0], y = ranks[1], z = ranks[2]
            let raw = [x+ss[0]*13,x+ss[1]*13,y+ss[2]*13]
            q.board = Array(raw.prefix(2))+[(v ? z : y)+ss[2]*13]
            let a = x+13*ss[2], b = x+13*ss[3]
            let fixed = [Combo(a,b),Combo(a,y+13*ss[3]),Combo(b,z+13*ss[1]),Combo(y,y+13),Combo(x+ss[0]*13,z+ss[3]*13)]
            let rest = Cards.pairs(Cards.remaining(raw+[z+ss[2]*13])).filter { !fixed.contains($0) }
            let choices = r.shuffle(Array(fixed.dropFirst(t ? 1 : 0))+r.sample(rest,4))
            q.condition = "防守范围包括下列手牌。去掉与翻牌冲突的组合，按最佳五张分类。"
            let groups = try Dictionary(grouping:choices) { hand in
                hand.conflicts(q.board) ? -1 : try Rank.evaluate(hand.cards+q.board)/1_000_000
            }
            let options = choices.map(\.text)
            var counts = [String]()
            for category in [3,6,7] {
                let label = Cards.categories[category], matches = groups[category] ?? []
                q.pick(label,options,matches.map(\.text))
                counts.append("\(label) \(matches.count) 组")
            }
            q.explain("公对与底牌合并后按最佳牌型互斥分类","只要持有公对同点数就都归三条","葫芦与三条重复计入范围",[
                "先排除 \(groups[-1]?.count ?? 0) 组冲突。公对两张同点数底牌组成四条，一张加另一对可组成葫芦。",
                counts.joined(separator:"，")+"。"
            ])
        case "C107":
            let suits = r.shuffle([0,1,2,3]), ranks = r.shuffle([0,2,4,7,10]).map { $0+Int(q.seed%3) }
            let raw = [ranks[2]+suits[0]*13,ranks[3]+suits[1]*13,ranks[4]+suits[2]*13], new = ranks[2]+suits[3]*13
            q.hero = [ranks[0]+suits[0]*13,ranks[1]+suits[0]*13]
            q.board = [v ? new : raw[0],raw[1],raw[2]]
            let range = weightRange(t ? 4 : 3,excluding:q.hero+raw+[new])
            let p = amount(4...14)*3, b = p/3, calls = range.map { _ in rate() }
            q.condition = "你有位置，底池 \(bb(p))，可过牌或下注 \(bb(b))。对手只跟或弃，之后过牌到底。"
            let tree = try response(p,b,range,calls)
            q.number("过牌收益",tree.check); q.number("小注收益",tree.bet)
            q.action("比较两条线",["过牌","小注"],[tree.check,tree.bet],model:"翻牌终局跟弃树")
            q.explain("过牌保留后门权益，被跟后按条件权重另算","未成牌的过牌收益一定为零","对手跟注不会改变其组合权重",treeSteps(tree))
        case "C108":
            q.board = unpaired(3)
            let pos = r.pick(["HJ","CO","BTN"]), plain = ChartBook.opening(pos)
            let tight = v ? 8 : 14
            let three = ChartBook.chart(preflopNode("SB",[pos:"开到 2.5"],10),band:.init(tight,tight+4,22,32),aggressive:"3-bet")
            q.condition = "同一翻牌。甲为 \(pos) 开池到 2.5 BB、BB 跟的单加注池开池者。乙为 \(pos) 开池后 SB 加到 10 BB、BB 弃、\(pos) 跟的再加注者。100 BB，其余人均弃。"
            q.lines = [ChartBook.source,"比较甲和乙各自范围中超对的权重占比。"]
            q.columns = ["节点","范围 · 每格频率"]
            var rates = [Double]()
            for (name,table,column) in [("甲",plain,1),("乙",three,2)] {
                let pool = weightedHoldings(table,board:q.board,action:column)
                let total = pool.reduce(0.0) { $0+$1.weight }
                let groups = try grouped(pool,board:q.board)
                let ratio = groups["超对"]!/total; rates.append(ratio)
                q.rows.append([name,table.rows.keys.sorted().filter { table.rows[$0]![column] > 0 }.map { $0+" "+pct(table.rows[$0]![column]) }.joined(separator:"　")])
                q.percent(name+"超对占比",ratio)
            }
            q.explain("各自先移除冲突，再按该节点的频率作分母","两边使用同一个总组合数","只要是口袋对子就算超对",[
                "翻牌最高点为 \(Cards.ranks[q.board.map { $0%13 }.max()!])，超对要求口袋对子更高且当前仅为一对。",
                "逐组加权得甲 \(pct(rates[0],4))，乙 \(pct(rates[1],4))。"
            ])
        default: throw LabError(id)
        }
    }
    mutating func response(_ p: Double, _ b: Double, _ range: [Combo], _ calls: [Double]) throws -> ResponseTree {
        let qs = try range.map { try Odds.calculate(.init(hero:q.hero,board:q.board,range:[$0])).equity }
        q.columns = ["对手","权重","跟注率","你的权益"]
        q.rows = range.indices.map { i in [range[i].text,fmt(range[i].weight),pct(calls[i]),pct(qs[i],5)] }
        return try ResponseTree(pot:p,size:b,equity:qs,weights:range.map(\.weight),calls:calls)
    }
    func treeSteps(_ tree: ResponseTree) -> [String] {
        ["过牌直接摊牌的加权收益 \(bb(tree.check))。弃牌率 \(pct(tree.foldRate))，被跟权益 "+(tree.calledEquity.map { pct($0) } ?? "无此分支")+"。",
         "对手弃牌贡献 \(signed(tree.foldContribution))，跟注贡献 \(signed(tree.callContribution))，遇加注弃牌贡献 \(signed(tree.raiseContribution))。合计 \(signed(tree.bet))。"]
    }
}
