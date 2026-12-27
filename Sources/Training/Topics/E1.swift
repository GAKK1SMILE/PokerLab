import PokerCore

extension Workshop {
    mutating func evidence() throws {
        switch id {
        case "E101":
            let size = amount(4...9)/2, count = r.int(5...10)
            var events = (0..<count).map { _ in r.index(4) }
            if t { events = events.map { $0 == 0 ? 1 : $0 } }
            events[0] = (t != v) ? 1 : 0
            let names = events.indices.map { "第 \($0+1) 手" }
            let responses = events.map { _ in r.pick(["弃牌","跟注","再加注"]) }
            let opportunities = events.indices.filter { events[$0] == 0 }
            let folds = opportunities.filter { responses[$0] == "弃牌" }.count
            q.condition = "统计 BB 面对 BTN 首入开池、SB 弃牌时的弃牌率。忽略其他线路。全部六人桌，未列出的前位已弃。"
            q.columns = ["记录","BB 之前的行动","BB"]
            let history = ["BTN 开到 \(bb(size))，SB 弃","CO 跛入，BTN 隔离到 \(bb(size+2))，SB 弃","BTN 开到 \(bb(size))，SB 反加到 \(bb(4*size))","BTN 弃，SB 开到 \(bb(size))"]
            q.rows = events.indices.map { [names[$0],history[events[$0]],responses[$0]] }
            q.pick("圈出所有有效机会",names,opportunities.map { names[$0] })
            if opportunities.isEmpty { q.choose("频率",["0%","100%","未知"],"未知") }
            else { q.percent("这个节点的样本弃牌率",Double(folds)/Double(opportunities.count)) }
            q.explain("先按前序行动筛出有效机会，再数弃牌","所有坐在大盲的牌都要作分母","没有机会时记为零弃牌率",[
                "剔除已有跛入、SB 再加注和非 BTN 开池。共有 \(opportunities.count) 次机会，其中 \(folds) 次弃牌。",
                opportunities.isEmpty ? "分母为 0，结果未知。" : "弃牌率 \(folds)/\(opportunities.count) = \(pct(Double(folds)/Double(opportunities.count)))。"
            ])
        case "E102":
            let seats = r.sample(Array(ChartBook.seats.prefix(5)),2)
            let base = [r.int(3...18),t && r.index(3) == 0 ? 0 : r.int(3...18)]
            let opens = base.map { r.int(0...$0) }
            let multiples = v ? [3,1] : [1,2]
            var n = 0, k = 0, steps = [String]()
            q.condition = "同一玩家的首入样本。前面无人主动入池时才是一次机会。按位置计算，不把不同分母直接平均。"
            q.columns = ["位置","发牌次数","可开池","实际开池"]
            for i in 0...1 {
                let denominator = base[i]*multiples[i], count = opens[i]*multiples[i]
                q.rows.append([seats[i],String(denominator+r.int(2...9)),String(denominator),String(count)])
                if denominator == 0 { q.choose(seats[i]+" 开池率",["未知","0%"],"未知") }
                else { q.percent(seats[i]+" 开池率",Double(count)/Double(denominator)) }
                n += denominator; k += count
                steps.append(seats[i]+"　"+(denominator == 0 ? "没有有效机会。" : "\(count)/\(denominator) = \(pct(Double(count)/Double(denominator)))。"))
            }
            q.percent("合并样本开池率",Double(k)/Double(n))
            q.explain("按每个位置各自可开池的次数做分母","用该位置收到的总手数做分母","合并时给每个位置同等权重",steps+["合并为 \(k)/\(n)，调整位置占比就可能改变合计。"])
        case "E103":
            let base = r.int(3...16), k = r.int(0...base)
            let small = v ? 3 : 1, large = r.int(5...18)
            let multiples = r.shuffle([small,large])
            q.condition = "两组独立同类机会。比较 Wilson 约 95% 置信区间宽度，z=1.96。"
            q.lines = ["设样本率 p、机会 n。宽度 = 2z√[p(1−p)/n + z²/(4n²)] / (1+z²/n)。"]
            q.columns = ["组","弃牌","机会"]
            var widths = [Double](), notes = [String]()
            for (i,m) in multiples.enumerated() {
                let label = i == 0 ? "甲" : "乙", range = MathModel.wilson(k*m,base*m)!
                let width = range.upperBound-range.lowerBound
                q.rows.append([label,String(k*m),String(base*m)])
                widths.append(width); q.number(label+"区间宽度",100*width,"个百分点")
                notes.append(label+"　"+pct(range.lowerBound,4)+" 至 "+pct(range.upperBound,4)+"，宽 "+fmt(width*100,4)+" 个百分点。")
            }
            q.choose("哪组区间更窄",["甲","乙","相同"],ranked(widths[1],widths[0]))
            q.explain("同观测比例时样本量越大区间通常越窄","观测比例相同，证据强度也相同","置信区间就是下一手的结果概率",notes)
        case "E104":
            let value = t ? 0 : r.int(2...28), bluff = t ? 0 : r.int(1...13), missing = r.int(2...25)
            let reveal = r.index(2), size = value+bluff+missing
            let known = bluff+(v ? reveal : 0), unknown = missing-(v ? 1 : 0)
            q.condition = "共 \(size) 次河牌下注。已确认价值 \(size-known-unknown) 次，已确认诈唬 \(known) 次，未标注 \(unknown) 次。只问这批记录内诈唬比例的可识别区间。"
            q.percent("最低可能占比",Double(known)/Double(size)); q.percent("最高可能占比",Double(known+unknown)/Double(size))
            q.choose("可以把未亮牌都归入价值吗",["证据不足","必须归为价值","必须归为诈唬"],"证据不足")
            q.explain("让未知记录分别取两端，分母仍是全部下注","只统计亮牌就能代表所有下注","摊牌输掉就说明是在诈唬",[
                "全部未标注是价值时下界 \(known)/\(size)。全部未标注是诈唬时上界 \(known+unknown)/\(size)。",
                "这只约束本样本的已知与未知标签，不保证总体频率。"
            ])
        case "E105":
            let k = r.int(3...8), n = r.int(5...13), x = r.int(0...k), y = r.int(0...n)
            let scale = v ? 2 : 1
            let left = r.shuffle(Array(repeating:"弃",count:x)+Array(repeating:"跟",count:k-x)).joined()
            let right = r.shuffle(Array(repeating:"弃",count:y)+Array(repeating:"跟",count:n-y)).joined()
            q.condition = "同一牌面结构，按对手面对下注的尺度分层。小注 1/3 池，大注 \(t ? "125%" : "75%") 池。"
            q.lines = ["小注记录　"+String(repeating:left,count:scale),"大注记录　"+right]
            q.percent("面对小注的样本弃牌率",Double(x)/Double(k)); q.percent("面对大注的样本弃牌率",Double(y)/Double(n))
            q.percent("合并弃牌率",Double(x*scale+y)/Double(k*scale+n))
            q.explain("总弃牌数除以总机会数","把两个百分数直接取平均","只保留最近一次行动",[
                "小注 \(x*scale)/\(k*scale)，大注 \(y)/\(n)。",
                "合计 \(x*scale+y)/\(k*scale+n) = \(pct(Double(x*scale+y)/Double(k*scale+n)))。"
            ])
        case "E106":
            let n = t ? 5 : r.int(7...55), k = r.int(0...n)
            let name = r.pick(["弃牌","跟注","4-bet"]), p = Double(k)/Double(n)
            q.condition = "对手在同一位置面对 3-bet，\(n) 次机会有 \(k) 次选择\(name)。"+(v ? "额外题设明确指定未来每次的\(name)概率固定为 \(k)/\(n)。" : "只有这份历史，没有固定响应假设。")
            let names = ["样本内记录为 \(k)/\(n)","可用 \(pct(p)) 作为样本估计","未来每次概率确定为 \(k)/\(n)","可以确定下一次实际行动"]
            var correct = Array(names.prefix(v ? 3 : 2))
            if v && k == n { correct.append(names[3]) }
            q.pick("根据已知条件可支持的陈述",names,correct)
            q.explain("样本事实、点估计和固定模型要分开","观察到的频率就是真实固定策略","历史越极端就越能保证下一手",[
                "记录给出 \(k)/\(n)，可描述已发生的事件并作点估计。",
                v ? "未来参数来自额外的固定模型条款。只有确定性动作才能直接断定下一手。" : "没有额外条款，未来真实策略仍然未知。"
            ])
        case "E107":
            let a = amount(1...12)*(v ? 3 : 1), b = amount(1...12)*(v ? 3 : 1)
            let none = t && r.index(3) == 0
            let x = none ? 0 : amount(0...34), y = none ? 0 : amount(0...30)
            q.condition = "翻牌同类机会下，以弃牌为成功。先验 Beta(\(fmt(a)), \(fmt(b)))，新记录弃牌 \(fmt(x)) 次、继续 \(fmt(y)) 次。"
            q.number("更新后的 α",a+x,"",tolerance:0); q.number("更新后的 β",b+y,"",tolerance:0)
            q.percent("后验均值",(a+x)/(a+b+x+y))
            q.explain("成功数加 α、继续数加 β，再求均值","只保留这一轮的样本比例","把全部观测都加到成功参数",[
                "更新为 Beta(\(fmt(a+x)), \(fmt(b+y)))。均值 \(fmt(a+x))/\(fmt(a+b+x+y)) = \(pct((a+x)/(a+b+x+y)))。",
                "先验等效样本量为 \(fmt(a+b))，没有新观测时均值保持原状。"
            ])
        case "E108":
            let p = 2*amount(), b = r.pick([p/4,p/2,p,1.5*p]), threshold = b/(p+b)
            let k = r.index(4)
            let low = max(0,threshold + [0.06,0,-0.06,-0.16][k]-(v ? 0.09 : 0))
            let high = threshold+(k == 3 ? -0.03 : 0.12)
            q.condition = "河牌底池 \(bb(p))，纯诈唬 \(bb(b))，被跟必输，过牌 0。只知道弃牌率位于闭区间 [\(pct(low,7)), \(pct(high,7))]。比较端点时允许 0.000001 误差。"
            q.percent("保本弃牌率",threshold)
            let choices = ["全区间严格盈利","全区间严格亏损","触及或跨过保本线"]
            q.choose("证据能支持什么",choices,choices[low > threshold+1e-9 ? 0 : high < threshold-1e-9 ? 1 : 2])
            q.explain("对单调收益函数检查区间的最坏端点","只要区间中点盈利就稳定获利","下界等于保本时也叫严格获利",[
                "阈值 \(fmt(b))/\(fmt(p+b)) = \(pct(threshold,7))。下端收益 \(signed(MathModel.bluff(p,b,low)))，上端 \(signed(MathModel.bluff(p,b,high)))。",
                "只有整个区间高于门槛才全程为正。"
            ])
        default: throw LabError(id)
        }
    }
}
