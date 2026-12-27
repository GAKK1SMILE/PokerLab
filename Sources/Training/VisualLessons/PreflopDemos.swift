import PokerCore

struct TeachingMove {
    let seat: String, kind: HandAction.Kind, amount: String, note: String
    init(_ seat:String,_ kind:HandAction.Kind,_ note:String) {
        self.init(seat,kind,"",note)
    }
    init(_ seat:String,_ kind:HandAction.Kind,_ amount:String,_ note:String) {
        self.seat = seat; self.kind = kind; self.amount = amount; self.note = note
    }
}

extension DemoSource {
    /// Skipped seats folded. The same six-seat ledger used by hand history
    /// auditing verifies every action before its diagram can be displayed.
    func desk(_ line:[TeachingMove],short:(String,Double)? = nil) throws -> [Beat] {
        let seats = ActionLedger.seats
        let stacks = seats.map { short?.0 == $0 ? short!.1 : 100 }
        var ledger = try ActionLedger(stacks:stacks)
        var moves = [String:String]()
        var scenes = [Beat]()
        for step in line {
            var skipped = 0
            while let who = ledger.next, who != step.seat {
                guard skipped < 5 else { throw LabError("示例行动没有轮到指定座位") }
                try ledger.apply(.init(who,.fold,street:ledger.street))
                moves[who] = "弃牌"
                skipped += 1
            }
            let street = ledger.street
            try ledger.apply(.init(step.seat,step.kind,step.amount,street:street))
            let amount = step.amount.isEmpty ? "" : " "+step.amount
            moves[step.seat] = step.kind.rawValue+amount
            let name = step.seat+" "+step.kind.rawValue+amount
            let state = LessonDemo.SeatMap(position:step.seat,moves:moves,active:Set(ledger.active.map { seats[$0] }),paid:ledger.paid,pot:ledger.pot,street:Cards.street(street))
            scenes.append(Beat(name,step.note,.seats(state)))
        }
        return scenes
    }
    func positions(_ names:[String]) -> [Beat] {
        let info = [
            "UTG":"翻前从大盲左边开始。枪口位身后还有五人。",
            "HJ":"枪口位后面是 HJ，再下一位是 CO。",
            "CO":"CO 紧邻按钮右侧，身后还有按钮和双盲。",
            "BTN":"按钮标定了座位顺序。翻后仍在局中时，按钮最后行动。",
            "SB":"小盲已付 0.5 BB。全弃到这里时只剩大盲。",
            "BB":"大盲已付 1 BB。若前面全弃，直接获池。"
        ]
        return names.map { position in
            let seats = ActionLedger.seats, index = seats.firstIndex(of:position) ?? 0
            let state = LessonDemo.SeatMap(position:position,moves:[:],active:Set(seats.suffix(from:index)),paid:[0,0,0,0,0.5,1],pot:1.5,street:"翻前")
            return Beat("轮到 "+position,info[position] ?? "",.seats(state))
        }
    }
    func rangeChart(_ pos:String,_ text:String,_ focus:String) -> Beat {
        let table = ChartBook.opening(pos)
        let weights = table.rows.mapValues { $0[1] }
        return Beat(pos+" 开池范围",text,.range(.init(names:weights,focused:focus,label:pos+" · 教学表 v1.1")))
    }
    func strategyDraw() -> [Beat] {
        [0.16,0.50,0.87].map { u in
            let selected = u < 0.50 ? "开池" : "弃牌"
            return units("抽到 "+fmt(u,2)+" · "+selected,"教学表中 JTs 一半开池、一半弃牌。0.50 正好落在后一段的起点。",[("开池",50),("弃牌",50)],"0 ≤ u < 1",marker:u)
        }
    }
    func preflop() throws -> [Beat] {
        let button = TeachingMove("BTN",.raise,"2.5","前位全弃，按钮第一次主动入池。")
        let sbRaise = TeachingMove("SB",.raise,"10","小盲加到 10 BB，包含已经付过的 0.5 BB。")
        let bigFold = TeachingMove("BB",.fold,"大盲弃牌，但已交的 1 BB 还在池里。")
        let four = TeachingMove("BTN",.raise,"22","按钮已付 2.5 BB，再投入 19.5 BB。")
        let jam = TeachingMove("SB",.allIn,"小盲推到 100 BB。此时按钮只剩跟注或弃牌。")
        let co = TeachingMove("CO",.raise,"2.5","前位弃牌，CO 开到 2.5 BB。")
        let flat = TeachingMove("BTN",.call,"按钮此前未投入，跟入 2.5 BB。")
        let complete = TeachingMove("SB",.call,"全弃到小盲。补入 0.5 BB，与大盲匹配。")
        switch level {
        case "B101": return positions(ActionLedger.seats)
        case "B102":
            return [rangeChart("UTG","深格纯开，浅格混合，空白格未提供数据。看当前开池列。","AJs"),
                    rangeChart("HJ","其他条件相同，只改变首入位置。对照边界格。","98s")]
        case "B103":
            return [rangeChart("HJ","从前位往后移动，先记住 55 所在的对角格。","55"),
                    rangeChart("CO","CO 的教学表允许 55 以正频率开池。","55"),
                    rangeChart("BTN","再换到按钮。新加入和原有牌提频应分开计算。","55")]
        case "B104": return strategyDraw()
        case "B105":
            let names = [["AA"],["AA","AKs"],["AA","AKs","KQs"]]
            return names.map { group in
                let count = group.reduce(0) { $0+Cards.combos($1).count }
                return Beat("累计 \(count) 组","示例预算 14 组。\(group.joined(separator:"、")) 分别按实体牌数计入。",.range(.init(names:Dictionary(uniqueKeysWithValues:group.map { ($0,1.0) }),focused:group.last!,label:"\(count) / 14 组")))
            }
        case "B106","B205":
            return try desk([complete,.init("BB",.check,"待跟额为零。大盲过牌，两个玩家进入翻牌。"),.init("SB",.check,"翻牌开始，小盲先行动。")])
        case "B107":
            return try desk([.init("HJ",.call,"HJ 首次主动投入 1 BB，选择跛入。"),.init("BTN",.raise,"4.5","前面已有一人入池。按钮加到 4.5，尝试隔离。"),.init("HJ",.call,"双盲弃牌后，原跛入者补 3.5 BB。")])
        case "B108":
            return try desk([.init("HJ",.call,"第一名玩家跟入 1 BB。"),.init("CO",.call,"第二名玩家也跛入。"),.init("BTN",.call,"BTN 没有提高价格。这次跟注属于跟着跛入。")])
        case "B201":
            return try desk([button,.init("SB",.fold,"小盲弃牌，保留 0.5 BB 死钱。"),.init("BB",.call,"大盲已有 1，补 1.5 BB 后底池是 5.5 BB。")])
        case "B202":
            return [2.0,2.5,3.5].map { size in
                chips("开到 "+bb(size),"BTN 开池、SB 弃。BB 本街已投 1，需再付 "+bb(size-1)+"。",[("BTN",size),("SB",0.5),("BB 已付",1),("待跟",size-1)],3,"待跟  "+bb(size-1))
            }
        case "B203": return try desk([co,flat,bigFold])
        case "B204":
            return try desk([button,.init("SB",.call,"小盲跟注，大盲还没行动。"),.init("BB",.raise,"12","大盲加到 12，两位原入池者都要再次回应。")])
        case "B206":
            return try desk([.init("SB",.raise,"3","前位全弃，SB 开池。"),.init("BB",.call,"BB 跟入，只有双盲进入翻牌。"),.init("SB",.check,"翻牌由小盲先行动。"),.init("BB",.check,"大盲可以看见小盲的行动后再作决定。")])
        case "B207":
            return try desk([.init("HJ",.raise,"2.5","HJ 首入开池。"),.init("CO",.call,"CO 冷跟。"),.init("BTN",.call,"按钮跟入一个已经有人跟注的底池，未加注。")])
        case "B208":
            return try desk([.init("BTN",.allIn,"短码按钮推到 12 BB。"),.init("SB",.fold,"小盲的 0.5 BB 留在底池。"),.init("BB",.call,"大盲实际补 11 BB。跟后 24.5 BB，门槛约 44.90%。")],short:("BTN",12))
        case "B301":
            let linear = ["AA","KK","QQ","AKs","JJ","AKo"]
            let mixed = ["AA","KK","QQ","AKs","A5s","A4s"]
            return [linear,mixed].enumerated().map { i,list in
                Beat(i == 0 ? "线性选择" : "极化选择",i == 0 ? "按题定强度次序取连续高端。" : "保留强牌并加入两手偏低的同花 A。中段留给其他动作。",
                     .range(.init(names:Dictionary(uniqueKeysWithValues:list.map { ($0,1.0) }),focused:list.last!,label:"结构示例 · "+(i == 0 ? "线性" : "极化"))))
            }
        case "B302":
            return try desk([button,sbRaise,bigFold,.init("BTN",.call,"这次加注幅度为 7.5 BB，按钮同样补入 7.5。")])
        case "B303": return try desk([co,flat,.init("BB",.raise,"12","前面既有开池又有跟注。这次大盲反加就是挤压。")])
        case "B304": return try desk([button,sbRaise,bigFold,four])
        case "B305": return try desk([co,.init("BTN",.raise,"8","按钮在开池后做 3-bet。"),.init("SB",.raise,"21","小盲此前只交了强制盲注。这是冷 4-bet，接着轮到 BB。")])
        case "B306": return try desk([co,flat,.init("BB",.raise,"12","小盲弃，大盲挤压。"),.init("CO",.fold,"先回到原开池者，他选择弃牌。"),.init("BTN",.call,"按钮最初只冷跟，现在需补 9.5 BB。")])
        case "B307": return try desk([button,sbRaise,bigFold,four,jam])
        case "B308":
            return try desk([button,sbRaise,bigFold,four,jam,.init("BTN",.call,"已投入的 22 BB 不再扣。还要补 78，最终池为 201 BB。")])
        default: throw LabError("未识别的翻前示例")
        }
    }
}
