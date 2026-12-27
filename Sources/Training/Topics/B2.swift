import PokerCore

extension Workshop {
    func preflopNode(_ position: String,_ actions: [String:String],_ size: Double, stack: Double = 100) -> TableNode {
        let history = ChartBook.seats.prefix { $0 != position }.map { seat in seat+" "+(actions[seat] ?? "弃牌") }
        return TableNode(position:position,history:history,stack:stack,raiseTo:size)
    }
    mutating func defenseSkills() throws {
        let size = r.pick([2.0,2.25,2.5,3.0])
        switch id {
        case "B201","B202","B203","B207":
            let bbSeat = id == "B201" || id == "B202"
            let base = r.index(bbSeat ? 4 : id == "B207" ? 2 : 3)
            let index = v && (id == "B201" || id == "B203") ? (base+1)%(bbSeat ? 4 : 3) : base
            let opener = ChartBook.seats[index]
            var history = [opener:"开到 "+bb(size)]
            let callers = id == "B207" ? (t && base == 0 ? 2 : 1)-(v ? 1 : 0) : 0
            if callers > 0 { for n in 1...callers { history[ChartBook.seats[index+n]] = "跟注" } }
            let names = candidates(t ? 9 : 7,upper:63,including:[2...8,9...17,18...30,38...52])
            let position = bbSeat ? "BB" : "BTN"
            func response(_ stake: Double) -> TeachingTable {
                var history = history
                history[opener] = "开到 "+bb(stake)
                let raise = stake*(bbSeat ? 4.5 : 3)+stake*Double(callers)
                let node = preflopNode(position,history,raise)
                let tight = Int((stake-2)*4)
                if bbSeat {
                    let k = index*4-tight
                    return ChartBook.chart(node,band:.init(5+index,13+index,31+k,46+k),aggressive:"再加注")
                }
                let adj = index-tight+callers*2
                return ChartBook.chart(node,band:.init(4+index,9+index,18+adj,29+adj),aggressive:callers > 0 ? "挤压" : "再加注")
            }
            let chart = response(size)
            if id == "B202" {
                try compareCharts(chart,response(size+(v ? 1.5 : 0.75)),names,open:false)
            } else if id == "B201" {
                try filterChart(chart,names,"重建有任意防守频率的范围。","跟注或再加注任一为正",matrix:true) { $0[1]+$0[2] > 0 }
            } else if id == "B203" {
                try filterChart(chart,names,"找出只冷跟的手牌。","未主动入池且此处跟注频率恰为 100%") { $0[1] == 1 }
            } else {
                try filterChart(chart,names,"找出可跟注、且绝不再加注的手牌。","跟注为正且进取动作频率为零") { $0[1] > 0 && $0[2] == 0 }
            }
        case "B204":
            let state = r.index(3)
            let open = amount(8...20)/4, raised = 4*open
            let sb = v ? "SB 再加到 \(bb(raised))" : "SB 跟入 \(bb(open))"
            let last = r.pick(["弃牌","跟注"])
            let end = v ? "，BTN \(last)" : ""
            let history = [sb,"BB 跟注，"+sb,sb+"，BB 跟注"+end][state]
            q.condition = "六人桌，100 BB。前位全弃，BTN 开到 \(bb(open))。检查下面的翻前记录能否直接发出翻牌。"
            q.frames = [Frame("盲注","SB 已付 0.5，BB 已付 1。"),Frame("按钮开池后",history+"，随后发出翻牌。")]
            let options = ["漏记 BB 行动","行动错序","记录无误"]
            q.choose("最先出现的问题",options,options[state])
            q.explain("从按钮之后依次检查 SB、BB，若有再加注还要回到开池者","小盲跟注后立即结束翻前","行动记录可以按最后投入排序",[
                "BTN 开池后，SB 必须先于 BB。"+(v ? "SB 再加注后，BB 与 BTN 都需响应。" : "SB 只跟注，仍须等 BB 表态。"),
                "当前记录的判断为「\(options[state])」。"
            ])
        case "B205":
            let h = pair(Array(ChartBook.order.prefix(56)))
            let table: TeachingTable
            if v {
                let node = preflopNode("BB",["SB":"开到 "+bb(size)],size*4)
                table = ChartBook.chart(node,band:.init(9,18,36,53),aggressive:"加到 "+bb(size*4))
            } else {
                let node = preflopNode("BB",["SB":"补齐到 1 BB"],size+2)
                var rows = [String:[Double]]()
                for (i,n) in ChartBook.order.enumerated() {
                    let f: Double = i < 12 ? 1 : i < 28 ? 0.5 : i < 42 ? 0.25 : 0
                    rows[n] = [1-f,f]
                }
                table = TeachingTable(version:"1.1",source:ChartBook.source,node:node,actions:["过牌","加到 "+bb(size+2)],rows:rows)
            }
            try mainAction(table,hand:h,question:v ? "面对开池，按对应盲战表选择。" : "没有差额，按盲战表选择。")
        case "B206":
            let opener = v ? "BTN" : "SB", first = v ? "BB" : "SB", last = v ? "BTN" : "BB"
            let d = cards(5), end = r.int(1...3)
            q.condition = "100 BB。\(opener) 开到 \(bb(size))，BB 跟注，其他人全弃。翻后双方过牌至提问街道。"
            q.frames = [Frame("翻前","仅剩 \(opener) 和 BB。")]
            for n in 1...end { q.frames.append(Frame(Cards.street(n+2),n == end ? "轮到谁先行动？" : "\(first) 过牌，\(last) 过牌。",Array(d.prefix(n+2)))) }
            for j in 1...end { q.choose(Cards.street(j+2)+"先行动",["SB","BB","BTN"],first) }
            q.explain("翻后从按钮左侧首名仍在局中的玩家开始","翻前最后跟注者必须先行动","有位置的一方先行动",[
                "\(first) 在按钮左侧更先遇到，故三条翻后街都先行动。\(last) 后行动，有位置。"
            ])
        case "B208":
            let seat = r.pick(["UTG","HJ","CO","BTN","SB"])
            let jam = amount(8...40)/2+(v ? 2 : 0), dead = seat == "SB" ? 0.0 : 0.5
            let behind = jam-1, final = 2*jam+dead
            q.condition = "六人桌，0.5/1。\(seat) 首入全下到 \(bb(jam))，其余人弃到你（BB）。你有足够后手，无抽水。"
            q.number("还需补入",behind); q.number("跟后底池",final); q.percent("最低跟注权益",behind/final)
            q.explain("大盲已付 1 BB，保留已弃小盲的死钱","跟注必须再支付整个全下总额","跟后双方投入直接对半分",[
                "待跟 = \(fmt(jam)) − 1 = \(bb(behind))。未匹配退回后，双方各 \(bb(jam))，另有 \(bb(dead)) 死钱。",
                "保本权益 = \(fmt(behind))/\(fmt(final)) = \(pct(behind/final))。"
            ])
        default: throw LabError(id)
        }
    }
}
