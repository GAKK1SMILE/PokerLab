import PokerCore

extension Workshop {
    mutating func combinations() throws {
        switch id {
        case "A301":
            let ranks = r.sample(Array(0..<13),5).map { Cards.ranks[$0] }
            let names = [ranks[0]+ranks[0],pairName(ranks[1],ranks[2],"s"),pairName(ranks[3],ranks[4],v ? "s" : "o")]
            let all = names.map { Cards.combos($0).count }
            let total = all.reduce(0,+)
            q.condition = "完整牌堆，目标范围 "+names.joined(separator:"、")+"。手牌无先后顺序。"
            q.pick("在标准矩阵中圈出目标范围",Cards.grid,names,kind:.matrix,empty:false)
            q.number("实体组合总数",Double(total),"组",tolerance:0); q.percent("占全牌堆起手牌的比例",Double(total)/1326)
            q.explain("对子选两花色，同花选一花色，非同花排除同色","每个格子占 1/169","同花和非同花各占一半",[
                zip(names,all).map { $0+" \(String($1)) 组" }.joined(separator:"，")+"。",
                "共 \(total) 组。分母为 52 × 51 ÷ 2 = 1,326，得到 \(pct(Double(total)/1326,4))。"
            ])
        case "A302":
            let name = r.pick(Cards.grid)
            let options = Cards.combos(name)
            let focus = r.index(3)
            let rank = options[0].a%13
            var known: [Int]
            if focus == 2 {
                known = (0..<4).map { $0*13+rank }
                known += cards(1,excluding:known)
            } else if focus == 1 {
                known = [options[0].a]; known += cards(4,excluding:known)
            } else {
                known = r.sample(Cards.deck.filter { $0%13 != rank && $0%13 != options[0].b%13 },5)
            }
            let extra = cards(1,excluding:known)
            q.hero = Array(known.prefix(2)); q.board = Array(known.suffix(3))+(v ? extra : [])
            let left = Cards.combos(name,excluding:q.hero+q.board)
            q.condition = "候选范围为完整的 \(name) 一格。已知手牌和公牌不可再用。"
            q.pick("保留合法的对手组合",options.map(\.text),left.map(\.text))
            q.number("剩余组合",Double(left.count),"组",tolerance:0)
            q.explain("从具体实体牌对中删除冲突项","每亮一张牌就减一个组合","不同的候选组合不能共享任何牌",[
                "原有 \(options.count) 组，过滤了 \(options.count-left.count) 组，剩 \(left.count) 组。",
                "各个假设彼此互斥，允许它们共享牌。"
            ])
        case "A303":
            let names = r.sample(Cards.grid,t ? 5 : 3)
            let blocked = r.pick(Cards.combos(names[0])).a
            q.dead = [blocked]
            let mix = change(rate(4...15),by:0.2)
            var weights = [mix,1.0,0.0]
            while weights.count < names.count { weights.append(rate()) }
            let counts = names.map { Cards.combos($0,excluding:[blocked]).count }
            let total = counts.reduce(0,+), effective = zip(counts,weights).reduce(0.0) { $0+Double($1.0)*$1.1 }
            q.condition = "仅以下候选格，按各格频率入池。一张已知死牌。分母为候选格移除死牌后的全部组合。"
            q.columns = ["手牌","参与率"]; q.rows = zip(names,weights).map { [$0,pct($1)] }
            q.pick("有正频率且仍有合法手牌的格子",names,names.indices.filter { counts[$0] > 0 && weights[$0] > 0 }.map { names[$0] },kind:.matrix)
            q.number("加权组合总量",effective,"组"); q.percent("范围占比",effective/Double(total))
            q.explain("各格合法组合数乘入池频率后求和","只加格子上的百分数","用 1,326 作为任何局面的分母",[
                "按表顺序，合法数为 \(counts)。",
                zip(counts,weights).map { String($0)+"×"+pct($1) }.joined(separator:" + ")+" = \(fmt(effective))。再除以 \(total) 得 \(pct(effective/Double(total)))。"
            ])
        case "A304":
            var range = try riverInput(requireTie:t)
            if v { range[0].weight += 1 }
            q.condition = "河牌面对下列相对权重，先逐手比较，再求你的范围权益。"
            q.columns = ["对手","权重"]; q.rows = range.map { [$0.text,fmt($0.weight)] }
            let x = try Rank.evaluate(q.hero+q.board), o = try Odds.calculate(.init(hero:q.hero,board:q.board,range:range))
            let scores = try range.map { try Rank.evaluate($0.cards+q.board) }
            let wins = range.indices.filter { scores[$0] < x }.map { range[$0].text }
            let ties = range.indices.filter { scores[$0] == x }.map { range[$0].text }
            q.pick("我赢",range.map(\.text),wins); q.pick("平局（其余均输）",range.map(\.text),ties)
            q.percent("加权权益",o.equity)
            q.explain("先求每手分到的份额，再按合法权重求均值","以出现最多的牌型代表整个范围","把每个权重都看作 1",[
                "加权胜 \(fmt(o.counts.win))，平 \(fmt(o.counts.tie))，负 \(fmt(o.counts.loss))。",
                "权益 = (胜 + 平/2) ÷ \(fmt(o.counts.total)) = \(pct(o.equity,5))。"
            ])
        case "A305":
            let initial = weightRange(t ? 5 : 3,excluding:[])
            var rates = initial.map { _ in rate(0...20) }
            if t && r.index(3) == 0 { rates = rates.map { _ in 0 } }
            let likelihoods = rates.map { v ? 1-$0 : $0 }
            q.condition = "对手本轮只能下注或过牌。当前观察到\(v ? "过牌" : "下注")，根据先验与行动表更新。"
            q.columns = ["组合","先验权重","下注概率"]
            q.rows = initial.indices.map { [initial[$0].text,fmt(initial[$0].weight),pct(rates[$0])] }
            let posterior = try? Ranges.update(initial,blocking:[],frequencies:likelihoods)
            q.choose("历史能否发生",["可达","零概率"],posterior == nil ? "零概率" : "可达")
            q.pick("保留全部正后验组合，不可达时留空",initial.map(\.text),posterior?.map(\.text) ?? [])
            q.percent("第一行后验，不可达时填 0",posterior?.first { $0.key == initial[0].key }?.weight ?? 0)
            q.explain("用先验乘观测似然，零分母时停止","观察到过牌不会带来信息","分母为零就改成平均分配",[
                "依次相乘得 "+zip(initial,likelihoods).map { fmt($0.weight*$1) }.joined(separator:"、")+"。",
                posterior?.map { $0.text+" "+pct($0.weight) }.joined(separator:"，") ?? "所有权重均为零，历史不可达。"
            ])
        case "A306":
            let board = cards(4)
            q.board = Array(board.prefix(2))+[board[v ? 3 : 2]]
            let a = weightRange(t ? 3 : 2,excluding:board)
            var b = weightRange(t ? 3 : 2,excluding:board+a[0].cards)
            let other = cards(1,excluding:board+a[0].cards)[0]
            b[0] = Combo(a[0].a,other,b[0].weight)
            let equity = try Ranges.joint(a,b,board:q.board)
            let pairs = a.flatMap { x in b.filter { !$0.conflicts(x.cards) } }
            q.condition = "固定翻牌与两个小范围。组合权重独立，条件为双方不持有相同实体牌，转河直接发完。"
            q.lines = ["甲　"+rangeLine(a),"乙　"+rangeLine(b)]
            q.columns = ["甲的牌"]+b.map(\.text)
            for h in a {
                var row = [h.text]
                for opponent in b {
                    if opponent.conflicts(h.cards) { row.append("冲突") }
                    else {
                        let single = try Odds.calculate(.init(hero:h.cards,board:q.board,range:[opponent]))
                        row.append(pct(single.equity,6))
                    }
                }
                q.rows.append(row)
            }
            q.lines.append("交叉表列出每个相容配对下甲方的枚举权益，尚未乘双方权重。")
            q.number("相容的甲乙组合对数",Double(pairs.count),"对",tolerance:0)
            q.percent("甲的平均权益",equity)
            q.choose("哪边平均权益更高",["甲","乙","相同"],abs(equity-0.5) < 1e-9 ? "相同" : equity > 0.5 ? "甲" : "乙")
            q.explain("按相容组合对权重乘积求联合均值","分别在双方范围里等权抽一手后不检查冲突","把不可能的手牌对计作平局",[
                "\(a.count*b.count) 对候选中有 \(pairs.count) 对相容，每对枚举 990 组转河。",
                "求和 Σ(w甲 × w乙 × q甲) 后除以 Σ(w甲 × w乙)，得到 \(pct(equity,5))。"
            ])
        case "A307":
            let p = 2*amount(), raw = t && r.index(3) == 0 ? 0.0 : rate()
            let b = amount(), attack = v ? 0.35 : 0
            let fold = rate(1...14)
            let ev = (1-attack)*(fold*p+(1-fold)*Price(pot:p,bet:b,equity:raw).ev)
            q.condition = "底池 \(bb(p))，原始摊牌权益 \(pct(raw))。你有位置，若对手过牌，你下注 \(bb(b))，对手以 \(pct(fold)) 弃牌，被跟权益仍为 \(pct(raw))。"
            q.lines = ["对手先下注概率 \(pct(attack))，你遇到下注必弃。其余情况对手过牌。当前点之前的投入忽略。"]
            q.number("该行动计划的净 EV",ev)
            if raw > 0 { q.percent("EQR = EV / (P × 原始权益)",ev/(p*raw)) }
            else { q.choose("EQR 的定义",["0%","100%","分母为零，无定义"],"分母为零，无定义") }
            q.explain("逐支计算计划净收益，再与直接摊牌份额比较","原始权益等于最终收益比例","兑现率最高只能是 100%",[
                "对手领打时弃牌，分支净额为 0。对手过牌后的净额为 \(bb(MathModel.bet(p,b,fold:fold,called:raw)))。",
                "按过牌率加权得 \(signed(ev))。基准为 \(bb(p*raw))。"+(raw == 0 ? "故比值无定义。" : "比值 \(pct(ev/(p*raw)))。")
            ])
        case "A308":
            let gain = amount(3...22), loss = amount(4...26)
            let base = loss/(gain+loss)
            let chance = t ? base : min(0.97,max(0.03,base+r.pick([-0.12,0.12])))
            let n = r.int(8...35)*(v ? 10 : 1)
            let event = (0..<n).map { _ in r.unit() < chance }
            let count = event.filter { $0 }.count
            let expected = chance*gain-(1-chance)*loss, average = (Double(count)*(gain+loss)-Double(n)*loss)/Double(n)
            q.condition = "每次独立，以 \(pct(chance,7)) 净赢 \(bb(gain))，否则净输 \(bb(loss))。"+(t ? "题设精确概率为损失额除以两种绝对净额之和。" : "")
            q.lines = ["本次 \(n) 手，第一手\(event.first! ? "赢" : "输")，共赢 \(count) 手。变式沿用相同随机流。"]
            q.number("理论 EV",expected); q.number("样本均值",average)
            q.choose("相对弃牌 0 的长期期望",["更高","更低","相等"],abs(expected) < 1e-9 ? "相等" : expected > 0 ? "更高" : "更低")
            q.explain("用理论概率算期望，用实际频数算样本均值","首手输赢决定长期策略","哪组样本均值大，理论期望就必然大",[
                "理论 EV 为 \(signed(expected))，方差 p(1−p)(赢额+损失额)² = \(fmt(chance*(1-chance)*(gain+loss)*(gain+loss))) BB²。",
                "样本净额 ÷ \(n) = \(signed(average))。单次结果不改变原模型。"
            ])
        default: throw LabError(id)
        }
    }
    func rangeLine(_ range: [Combo]) -> String { range.map { $0.text+"×"+fmt($0.weight) }.joined(separator:"　") }
    func pairName(_ a: String, _ b: String, _ suffix: String) -> String {
        Cards.ranks.firstIndex(of:a)! > Cards.ranks.firstIndex(of:b)! ? a+b+suffix : b+a+suffix
    }
}
