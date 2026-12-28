import PokerCore

extension Workshop {
    mutating func buttonMix() throws {
        let table = TeachingTable.button
        let eligible = table.rows.keys.sorted().filter { !t || (table.rows[$0]![0] > 0 && table.rows[$0]![0] < 1) }
        let hand = pair(eligible)
        let freq = table.rows[hand.name]!
        var u = r.index(1000)
        if v { u = (u+503)%1000 }
        let index = try Ranges.execute(freq,draw:Double(u)/1000)
        q.hero = hand.cards
        q.condition = table.context + " 你的手牌 \(hand.name)，随机数 u = \(fmt(Double(u)/1000,3))。"
        q.lines = [table.source,"按表中从左到右的动作顺序，执行这一次抽签。"]
        q.columns = ["手牌"]+table.actions; q.rows = [[hand.name]+freq.map { pct($0) }]
        q.choose("本次执行",table.actions,table.actions[index])
        q.explain("用累计频率，左端含、右端不含","总是执行主动作","用抽到这手牌的概率判断",[
            "前 \(pct(freq[0])) 的区间 [0, \(fmt(freq[0]))) 加到 2.5 BB，其余区间弃牌。",
            "u = \(fmt(Double(u)/1000,3)) 落在第 \(index+1) 段，应\(table.actions[index])。一次执行不能评价长期频率。"
        ])
    }

    mutating func candidates(_ count: Int = 7, upper: Int = 57, including bands: [ClosedRange<Int>] = []) -> [String] {
        var chosen = [String]()
        let source = Array(ChartBook.order.prefix(upper))
        for band in bands {
            let options = band.map { ChartBook.order[$0-1] }.filter { !chosen.contains($0) }
            if !options.isEmpty { chosen.append(r.pick(options)) }
        }
        chosen += r.sample(source.filter { !chosen.contains($0) },count-chosen.count)
        return chosen.sorted { ChartBook.order.firstIndex(of:$0)! < ChartBook.order.firstIndex(of:$1)! }
    }
    mutating func showChart(_ table: TeachingTable, names: [String], _ question: String) throws {
        try table.validate()
        q.condition = table.context+"。"+question
        q.lines = [table.source]
        if let raised = table.node.raiseTo { q.lines.append("进取动作加到 \(bb(raised))。") }
        q.columns = ["手牌"]+table.actions
        q.rows = try names.map { n in
            guard let row = table.rows[n] else { throw LabError("表中未收录 "+n) }
            return [n]+row.map { pct($0) }
        }
    }
    mutating func mainAction(_ table: TeachingTable, hand: Combo, question: String) throws {
        q.hero = hand.cards
        try showChart(table,names:[hand.name],question)
        let row = table.rows[hand.name]!
        let high = row.max()!
        let answers = table.actions.indices.filter { row[$0] == high }.map { table.actions[$0] }
        q.oneOf("最高频动作（并列任选）",table.actions,answers)
        q.explain("先匹配节点，再取频率最高的动作","只选有正频率的第一个动作","频率最高必然表示该动作 EV 严格更高",[
            "定位 \(hand.name)。同一行的频率和为 100%，最高值为 \(pct(high))。",
            "可选 \(answers.joined(separator:" 或 "))。题面没给行动 EV，无法进一步比较收益。"
        ])
    }
    mutating func filterChart(_ table: TeachingTable,_ names: [String],_ title: String, _ rule: String, matrix: Bool = false, match: ([Double])->Bool) throws {
        try showChart(table,names:names,title)
        let correct = names.filter { match(table.rows[$0]!) }
        q.pick("选出符合条件的起手牌",names,correct,kind:matrix ? .matrix : .multiple)
        q.explain(rule,"只看该格的总入池率","把表中没出现的格子当作必弃",[
            "逐行套用条件。满足的是 \(correct.isEmpty ? "空集" : correct.joined(separator:"、"))。",
            "已知候选中有 \(correct.count) 格满足，共 \(correct.reduce(0) { $0+Cards.combos($1).count }) 个未加权实体组合。"
        ])
    }
    mutating func openSkills() throws {
        switch id {
        case "B101":
            let button = (r.index(6)+(v ? 1 : 0))%6
            let seats = (0..<6).map { "座位 "+String((button+3+$0)%6+1) }
            let folds = t && r.index(2) == 0 ? 5 : r.int(0...4)
            q.condition = "六个座位按 1 到 6 顺时针编号，按钮在座位 \(button+1)。请从 UTG 开始重建翻前行动顺序。"
            q.frames = [Frame("定位盲位","按钮左手第一位是小盲，第二位是大盲。"),Frame("轮到谁","前 \(folds) 家均弃牌，尚无人主动入池。")]
            q.pick("依次点击六个座位",seats.sorted(),seats,kind:.ordered,empty:false)
            let names = seats.sorted()+["无需再行动"]
            q.choose("当前下一位",names,folds == 5 ? "无需再行动" : seats[folds])
            q.explain("大盲左侧先行动，弃到大盲即结束","翻前由小盲先行动","全弃到大盲仍需声明过牌",[
                "小盲 \(seats[4])，大盲 \(seats[5])。排在大盲之后的是 \(seats[0])。",
                "顺序 \(seats.joined(separator:" → "))。"+(folds == 5 ? "BB 直接获池。" : "跳过已弃牌的 \(folds) 家。")
            ])
        case "B102":
            let table = ChartBook.opening(v ? "HJ" : "UTG")
            let names = candidates(t ? 10 : 7,including:[12...18,21...26,28...32,35...42])
            try filterChart(table,names,"找出允许开池的手牌。","开池概率大于零即纳入") { $0[1] > 0 }
        case "B103":
            let left = ChartBook.opening(v ? "CO" : "HJ"), right = ChartBook.opening(v ? "BTN" : "CO")
            let names = candidates(t ? 10 : 7,upper:55,including:[24...29,33...40,41...51])
            try compareCharts(left,right,names,open:true)
        case "B104": try buttonMix()
        case "B105":
            let pool = candidates(13,upper:49,including:[1...10,11...20,21...30])
            let must = Array(pool.prefix(2)), common = Array(pool[2...6])
            let edge = common + Array(pool[(v ? 10 : 7)...(v ? 12 : 9)])
            let chosen = must+r.sample(common,t ? 3 : 2)
            func count(_ a: [String]) -> Int { a.reduce(0) { $0+Cards.combos($1).count } }
            let budget = count(chosen)
            q.condition = "BTN 首入教学题 v1.1 · 100 BB，六人桌 0.5/1，无前注、无抽水，前位全弃，加到 2.5 BB。整格选牌，必开 "+must.joined(separator:"、")+"。"
            q.lines = ["边缘候选 "+edge.joined(separator:"、")+"。含必开牌在内须恰好 \(budget) 个实体组合。"]
            var answers = [[String]]()
            for mask in 0..<(1<<edge.count) {
                let set = must+edge.indices.filter { (mask & (1 << $0)) != 0 }.map { edge[$0] }
                if count(set) == budget { answers.append(set) }
            }
            q.fields.append(Field(title:"拼出任意合规范围",kind:.matrix,options:must+edge,acceptable:answers))
            q.explain("必选全部纳入，并核对实体组合预算","相同格数总是相同组合数","候选格必须全部开池",[
                "必开合计 \(count(must)) 组，剩余 \(budget-count(must)) 组。对子、同花、非同花分别计 6、4、12 组。",
                "枚举候选得到 \(answers.count) 套合规范围，任一均可。"
            ])
        case "B106":
            let short = t != v
            let table = ChartBook.chart(.init(position:"SB",history:["UTG 至 BTN 全弃"],stack:short ? 40 : 100,raiseTo:3),
                                        band:short ? .init(9,23,41,54) : .init(7,29,46,60),passive:"补齐")
            let names = candidates(including:[6...11,15...21,24...29,40...48])
            try filterChart(table,names,"圈出既补齐又加注的牌。","补齐与加注两列同时有正频率",matrix:true) { $0[1] > 0 && $0[2] > 0 }
        case "B107","B108":
            let initial = r.index(3), seat = (initial+(id == "B107" && v ? 1 : 0))%3
            let n = id == "B107" ? 1 : (t ? 3 : 2)-(v ? 1 : 0)
            let order = (0..<n).map { (seat+$0)%3 }
            let history = (0..<3).map { ChartBook.seats[$0]+(order.contains($0) ? " 跛入 1" : " 弃牌") }
            let size = 3.5+Double(n)+(order.contains(0) ? 0.5 : 0)
            let offset = n+seat
            let table = ChartBook.chart(.init(position:"BTN",history:history,raiseTo:size),band:.init(9-offset,16-offset,24+offset,33+offset),passive:"跟入",aggressive:"隔离加到 "+bb(size))
            if id == "B107" {
                let h = pair(Array(ChartBook.order.prefix(t ? 20 : 45)))
                try mainAction(table,hand:h,question:"找出主动作及其对应的尺度。")
            } else {
                let names = candidates(including:[6...13,16...22,27...35])
                try filterChart(table,names,"挑出跟入为唯一主动作的牌。","跟入频率必须严格高于弃牌和加注") { $0[1] > max($0[0],$0[2]) }
            }
        default: throw LabError(id)
        }
    }
    mutating func compareCharts(_ a: TeachingTable,_ b: TeachingTable,_ names: [String],open: Bool) throws {
        try a.validate(); try b.validate()
        q.condition = a.context+"。对照节点　"+b.context+"。"
        q.lines = [a.source,open ? "两表均开到 2.5 BB。选出只在右表开始开池的牌，并计算右减左的加权组合数（含提频）。" : "只选小尺度跟注频率为正，且大尺度跟注为零的手牌。"]
        q.columns = ["起手牌",open ? "左表开池" : "小注跟入",open ? "右表开池" : "大注跟入"]
        let left = names.map { a.rows[$0]![1] }, right = names.map { b.rows[$0]![1] }
        q.rows = names.indices.map { [names[$0],pct(left[$0]),pct(right[$0])] }
        let correct = names.indices.filter { open ? left[$0] == 0 && right[$0] > 0 : left[$0] > 0 && right[$0] == 0 }.map { names[$0] }
        let change = names.indices.reduce(0.0) { $0 + Double(Cards.combos(names[$1]).count)*(right[$1]-left[$1]) }
        q.pick("核对两表的差集",names,correct,kind:open ? .matrix : .multiple)
        if open { q.number("候选格的加权宽度增量",change,"组") }
        q.explain(open ? "从零变为正频率才算新增" : "小注跟入为正且大注跟入为零","两列频率不同就属于差集","格子数可以替代组合总数",[
            "目标集合 "+(correct.isEmpty ? "为空" : correct.joined(separator:"、"))+"。",
            "各格组合数乘频率变化，候选范围右表减左表为 \(fmt(change)) 组。"
        ])
    }
}
