import PokerCore

extension Workshop {
    mutating func crossingGame() throws -> ZeroSum {
        try ZeroSum([amount(2...15),-amount(1...12)],[-amount(1...12),amount(2...14)])
    }
    mutating func matrix(_ game: ZeroSum,_ title: String, scale: Double = 1) {
        q.condition = title
        q.columns = ["我方"]+Array(["左","右","中"].prefix(game.top.count))
        q.rows = [["上"]+game.top.map { fmt($0*scale,5) },["下"]+game.bottom.map { fmt($0*scale,5) }]
    }
    mutating func toyGame() throws {
        switch id {
        case "D101":
            let d = cards(13), flop = Array(d[2...4])
            let p = 2*amount(), b = amount()
            q.hero = Array(d.prefix(2)); q.board = flop
            let enemy = [Array(d[5...6]),Array(d[7...8]),Array(d[9...10]),Array(d[11...12])]
            let sizes = [b,b+(v ? 1 : 0),b+2,t ? b : b+2]
            let keys = ["甲","乙","丙","丁"]
            q.condition = "你面对 BB 的翻牌首注，底池 \(bb(p))。四个世界除表内数据外完全相同。研究者能看见对手底牌，行动者不能。"
            q.columns = ["世界","公开下注","仅研究者可见的 BB 底牌"]
            q.rows = r.shuffle(keys.indices.map { [keys[$0],bb(sizes[$0]),Cards.show(enemy[$0])] })
            q.pick("与甲属于同一信息集的世界（含甲）",keys,keys.indices.filter { sizes[$0] == sizes[0] }.map { keys[$0] })
            q.number("信息集总数",Double(Set(sizes).count),"个",tolerance:0)
            q.explain("自己的底牌与公开历史相同就不能按暗牌分流","能从研究者视角看见的都可以用于决策","不同对手手牌一定对应不同信息集",[
                "忽略最后一列，只保留自己的牌、翻牌和可见下注额。",
                "不同公开下注额为 \(Set(sizes).sorted().map(bb).joined(separator:"、"))，得到 \(Set(sizes).count) 个信息集。"
            ])
        case "D102":
            let p = amount()*2, b = amount()+(v ? 3 : 0)
            let win = t != (r.index(2) == 0)
            q.condition = "单挑河牌，当前池 \(bb(p))。攻方拿\(win ? "必胜价值牌" : "必败空气牌")，可过牌或下 \(bb(b))。守方只能跟弃。以本决策点为零，回填双方净额。"
            q.columns = ["终点","攻方","守方"]
            q.rows = [["双方过牌","？","？"],["下注获弃","？","？"],["下注被跟","？","？"]]
            let payouts = [win ? p : 0,p,win ? p+b : -b]
            for (i,name) in ["过牌","下注获弃","被跟"].enumerated() {
                q.number(name+" · 攻方",payouts[i]); q.number(name+" · 守方",p-payouts[i])
            }
            q.explain("按同一时点计净额，两方相加始终为原底池","获胜时赢得原池和双方全部新增投入","对手弃牌时进攻方的下注额是额外利润",[
                "过牌时胜者得到原池 \(bb(p))。对方弃牌时原池归进攻者，未被跟的下注收回。",
                "被跟后赢家净得 \(bb(p+b))，输家净亏 \(bb(b))。所以双方收益和始终为 \(bb(p))。"
            ])
        case "D103":
            let chance = rate(3...14)
            let f = chance+(v ? 0.2 : 0), reward = amount(6...18), loss = amount(2...12)
            let backup = t ? (1-chance)*reward-chance*loss : amount(0...6)
            let game = try ZeroSum([reward,-loss],[backup,backup])
            let values = game.rows(at:1-f)
            matrix(game,"收益单位为 BB。对方以 \(pct(1-f)) 选左（弃牌），以 \(pct(f)) 选右（跟注）。只给我方净收益。")
            q.number("上行 EV",values[0]); q.number("下行 EV",values[1])
            q.action("最佳回应",["上","下"],values,model:"给定双行动收益表")
            q.explain("对固定列概率作行内加权，再取最大值","取表中单个最大的格子","有随机策略时只能随机回应",[
                "上行 = \(pct(1-f)) × \(fmt(reward)) − \(pct(f)) × \(fmt(loss)) = \(signed(values[0]))。",
                "下行恒为 \(bb(backup))，并列最优可选任一。"
            ])
        case "D104":
            let game: ZeroSum
            if t {
                let a = amount(1...12)
                game = try ZeroSum([a,a],[a,a+amount(2...8)])
            } else { game = try crossingGame() }
            let x = game.optimum.x, y = game.minimizer
            let candidates = [(x,y),(rate(),y),(x,rate()),(rate(),rate())]
            let tags = ["甲","乙","丙","丁"]
            matrix(game,"零和收益表，给出行方净额。x 是选上的概率，y 是选左的概率。"+(v ? "只放开行方，找出行方不能获利偏离的候选。" : "双方均可分别单边偏离，找出纳什均衡。"))
            q.lines = tags.indices.map { i in
                let a = candidates[i]
                return tags[i]+"　x="+pct(a.0,7)+"，y="+pct(a.1,7)
            }
            let gains = candidates.map { game.deviations($0.0,$0.1) }
            let valid = tags.indices.filter { gains[$0].row < 1e-9 && (v || gains[$0].column < 1e-9) }
            q.pick("所有符合条件的组合",tags,valid.map { tags[$0] })
            q.explain("固定另一方，分别找允许的单边收益增量","允许两人同时改变后比较总收益","只要双方当前收益相同就已经均衡",
                      tags.indices.map { tags[$0]+" · 行方增益 \(fmt(gains[$0].row,5))，列方增益 \(fmt(gains[$0].column,5))。" })
        case "D105":
            var a = amount(1...15), b = -amount(1...12), c = -amount(1...12), d = amount(2...15)
            if t {
                switch r.index(3) {
                case 0: c = a; d = b
                case 1: b = d+2
                default: c = a
                }
            }
            if v { a -= 4 }
            let game = try ZeroSum([a,b],[c,d])
            matrix(game,"表内是行方净收益。求列方选左的概率 y，使行方的两行收益相同。若不可行，再比较两行的支配关系。")
            let labels = ["唯一可行解","任意概率等值","无可行概率"]
            var steps = ["令 \(fmt(a))y + (\(fmt(b)))(1−y) = \(fmt(c))y + (\(fmt(d)))(1−y)。"]
            switch game.indifferent {
            case .every: q.choose("解的类型",labels,labels[1]); steps.append("两行完全相同，所有 y 都使行方无差异。")
            case .none:
                q.choose("解的类型",labels,labels[2])
                q.choose("严格占优行",["上","下"],a > c ? "上" : "下")
                steps.append("差值在两个端点同号，概率区间内没有交点。")
            case .at(let y):
                q.choose("解的类型",labels,labels[0]); q.percent("选左概率",y)
                steps.append("解得 y = \(pct(y,5))。0 与 1 都是可行的边界概率。")
            }
            q.explain("比较两端点差值，再检验交点是否在概率区间","负概率取绝对值即可","让自己两个动作等值就能决定自己的混合率",steps)
        case "D106":
            let game = try crossingGame(), y = game.minimizer
            let x = game.optimum.x, values = game.rows(at:y)
            let low = x <= 0.5 ? 0 : 1
            q.condition = "小型零和教学报告 v1 · 可达节点。考察较低频的\(low == 0 ? "上" : "下")行动。仅可引用当前报告列出的信息。"
            q.columns = ["动作","频率","同口径 EV"]
            q.rows = ["上","下"].indices.map { i in [["上","下"][i],pct(i == 0 ? x : 1-x,5),v ? "未提供" : bb(values[i])] }
            q.choose("能否确认该选择损失了收益",["严格损失","没有损失","仅凭报告无法判断"],v ? "仅凭报告无法判断" : "没有损失")
            q.explain("频率决定执行分布，损失必须用同口径 EV 比较","罕见动作一定低收益","频率乘以当前底池就是动作 EV",[
                v ? "报告没有提供两行动的 EV。频率不能推出损失。" : "精确解中对手取左 \(pct(y,5))，两行价值相同，较低频行动仍在支持集内。"
            ])
        case "D107":
            let base = try crossingGame(), extra = [-amount(),amount(1...7)]
            let game = try ZeroSum(base.top+(v ? [extra[0]] : []),base.bottom+(v ? [extra[1]] : []))
            let x = rate(1...9), y = rate(10...19), a = game.guarantee(x), b = game.guarantee(y)
            matrix(game,"你是行方，最大化自己的 BB 净收益。甲策略以 \(pct(x)) 取上，乙以 \(pct(y)) 取上。对手可选任一列使你收益最低。")
            q.number("甲保证值",a); q.number("乙保证值",b); q.number("博弈值",game.optimum.value)
            q.number("甲的单方损失",game.optimum.value-a)
            q.choose("哪套更难被针对",["甲","乙","相同"],ranked(a,b))
            q.explain("对每种混合取所有列的最小值，再比较保证值","将各列简单平均","只看最佳单格机会收益",[
                "甲各列 "+game.columns(at:x).map(bb).joined(separator:"、")+"。乙各列 "+game.columns(at:y).map(bb).joined(separator:"、")+"。",
                "枚举收益直线的交点和端点，较低一条的最大值在 x = \(pct(game.optimum.x,4))，值 \(bb(game.optimum.value))。单方损失为博弈值减保证值。"
            ])
        case "D108":
            let a = amount(2...10), game = try ZeroSum([a,-amount(1...8)],[t ? a : -amount(1...6),amount(1...10)])
            let history = (0..<r.int(3...6)).map { _ in r.index(2) }
            let record = t ? Array(repeating:0,count:history.count) : history
            let result = game.regret(history:record)
            matrix(game,"初始遗憾为 0。每轮按策略期望收益记账，纯动作收益减该期望为本轮遗憾。正累计遗憾按比例分配，若都非正则均匀。")
            q.lines = ["列方历史　"+record.map { $0 == 0 ? "左" : "右" }.joined(separator:" → "),v ? "另计算历史已执行策略的平均值。" : "计算下一轮策略。"]
            q.number("上行动累计遗憾",result.totals[0]); q.number("下行动累计遗憾",result.totals[1])
            q.percent("下一轮选上",result.next)
            if v { q.percent("历史平均选上",result.mean) }
            let steps = (1...record.count).map { n -> String in
                let x = game.regret(history:Array(record.prefix(n)))
                return "第 \(n) 轮后　累计 (\(fmt(x.totals[0],4)), \(fmt(x.totals[1],4)))，下一轮上 \(pct(x.next,4))。"
            }
            q.explain("先累计后截取正部分，全部非正才用均匀分配","每轮清空上次的遗憾","以最后一轮代替平均策略",steps+["只平均已执行的 \(record.count) 轮，上行动 \(pct(result.mean,5))。"])
        default: throw LabError(id)
        }
    }
}
