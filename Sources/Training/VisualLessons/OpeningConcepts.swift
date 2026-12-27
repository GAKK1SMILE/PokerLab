import PokerCore

extension DemoSource {
    /// Short examples for terms whose main lesson covers a wider decision.
    /// For example, limping, raising and defending are different actions even
    /// when introduced at the same position.
    func openingConcept() throws -> [Beat]? {
        let open = TeachingMove("BTN",.raise,"2.5","前位全弃，按钮开到 2.5 BB。")
        let co = TeachingMove("CO",.raise,"2.5","UTG 和 HJ 弃牌，CO 率先加到 2.5。")
        let match = TeachingMove("BTN",.call,"按钮没有加注，只跟入 2.5 BB。")
        switch concept {
        case "K016":
            return [
                units("第一次选择","假设袋里 3 枚黑筹码和 7 枚白筹码，抽到黑色的概率是 30%。",[("黑",3),("白",7)],"3 / 10 = 30%"),
                units("已抽走一枚白筹码","在第一次没中黑色且不放回的条件下，下一次的分母只剩 9。",[("黑",3),("白",6)],"3 / 9 = 33.33%"),
                units("若第一枚是黑色","起点相同，已知条件换成第一枚为黑色。这次黑筹码也少了一枚。",[("黑",2),("白",7)],"2 / 9 = 22.22%")]
        case "K029":
            return [0.2,0.4,0.6].map { f in
                let ev = MathModel.bet(40,20,fold:f,called:0.25)
                return branches("获弃 "+pct(f),"原池 40，下 20。若被跟只有 25% 权益，恰好保本。新增收益全部来自对手弃牌。","EV "+signed(ev),[pay("获弃贡献",40*f),pay("被跟贡献",0)],0)
            }
        case "K041","K261": return positions(ActionLedger.seats)
        case "K042": return try desk([.init("UTG",.fold,"枪口位在大盲左手边，翻前先行动。"),.init("HJ",.raise,"2.5","枪口位弃牌后轮到 HJ。")])
        case "K043": return positions(["CO","BTN"])
        case "K044": return try desk([co,.init("BTN",.fold,"前面已有主动入池者。后面的人再加注会成为 3-bet。")])
        case "K045":
            return [["AA"],["AA","KK"],["AA","KK","QQ"]].map { names in
                let n = names.reduce(0) { $0+Cards.combos($1).count }
                return Beat("范围有 \(n) 组","假设只选 "+names.joined(separator:"、")+"。每一格口袋对子含六组不同的花色组合。",
                            .range(.init(names:Dictionary(uniqueKeysWithValues:names.map { ($0,1) }),focused:names.last!,label:"\(n) / 1,326 组")))
            }
        case "K046": return positions(["UTG","HJ"])
        case "K047": return positions(["HJ","CO"])
        case "K050":
            return try desk([open,.init("SB",.fold,"小盲放弃，仍有大盲可以防守。"),.init("BB",.fold,"双盲全弃。按钮收回未匹配额，另净赢双盲合计 1.5 BB。")])
        case "K052": return positions(["BTN","SB"])
        case "K053": return positions(["SB","BB"])
        case "K058","K166":
            let blind = concept == "K058"
            let call = blind ? 40.0:55, raise = 15.0
            return [units("列出可能的行动","给定 100 份等权决策，把跟注和加注分开统计。",[("跟注",call),("加注",raise),("弃牌",100-call-raise)],"全部行动 100 份"),
                    units("合并继续的部分","跟注与加注都能继续参与底池。两部分相加就是防守频率。",[("继续",call+raise),("弃牌",100-call-raise)],fmt(call)+"% + 15% = "+fmt(call+raise)+"%")]
        case "K062":
            return try desk([open,.init("SB",.call,"小盲跟注后，大盲仍可加注。"),.init("BB",.call,"大盲补齐，所有仍在局中的玩家都已回应并匹配，本街结束。")])
        case "K068": return try desk([co,.init("BTN",.raise,"8","按钮做出翻前第二次主动加注。3-bet 指顺序，金额无需恰好是三倍。")])
        case "K069":
            let base = try preflop()
            return base.reversed()
        case "K074":
            return try desk([open,.init("SB",.raise,"10","小盲加到 10，大盲随后弃牌。"),.init("BTN",.fold,"按钮弃牌，不再追加 7.5 BB。此前的 2.5 BB 仍然在池里。")])
        case "K076":
            return try desk([co,match,.init("SB",.raise,"12","小盲挤压，BB 和 CO 随后弃牌。"),.init("BTN",.allIn,"按钮最初只跟注。在行动重新回到自己时，选择再加注全下。")])
        case "K079":
            return try desk([.init("BTN",.raise,"25","按钮加到 25 BB，大盲起手只有 18 BB。"),.init("BB",.allIn,"大盲已交 1，再推 17 也匹配不到 25。多出的 7 退回按钮。")],short:("BB",18))
        case "K080":
            return [0.35,78.0/201,0.4].map { f in
                decision("摊牌权益 "+pct(f),"跟 78 BB 争最终 201 BB。面对同一个全下范围，过线的候选可纳入跟注。",f,78.0/201,"权益 / 门槛","跟注 EV  "+signed(f == 78.0/201 ? 0:201*f-78))
            }
        case "K257":
            return [chips("先看可用筹码","原池 10，身后 35。无限注允许你在合法范围内自行选择尺度。",[("底池",10),("后手",35),("下注",0)],1,"本次最多 35 BB"),
                    chips("选择超池","下注 15 BB，超过当前底池。仍有 20 BB 后手。",[("底池",10),("后手",20),("下注",15)],2,"下注为底池的 1.5 倍"),
                    chips("另一种选择","若直接全下，全部 35 BB 推出。不能再使用牌桌之外的筹码。",[("底池",10),("后手",0),("下注",35)],2,"全下 35 BB")]
        case "K258":
            return [100.0,120,80].enumerated().map { i,stack in
                chips("第 \(i+1) 手","这个现金局示例里，玩家筹码有输赢，但双盲始终是 0.5 和 1 BB。",[("小盲",0.5),("大盲",1),("起始筹码",stack)],2,"盲注 0.5 / 1 BB")
            }
        case "K259","K248":
            return try desk([.init("SB",.call,"小盲已付 0.5 BB。前位全弃后，小盲再补 0.5。"),.init("BB",.check,"大盲已付 1。无人加注，过牌后以 2 BB 底池看翻牌。")])
        case "K260": return [
            chips("先交双盲","六人桌，双盲合计 1.5 BB。",[("小盲",0.5),("大盲",1),("前注",0)],1,"0.5 + 1 = 1.5 BB"),
            chips("再计入六份前注","假设每人另付 0.1 BB。这笔前注进入底池，不抵扣本街待跟额。",[("小盲",0.5),("大盲",1),("前注",0.6)],2,"1.5 + 6 × 0.1 = 2.1 BB")]
        case "K281": return [
            chips("对手下注 3","本街还没有自己的投入。需要先匹配对手的 3 BB。",[("对手",3),("匹配",0),("增量",0)],0,"当前价格 3 BB"),
            chips("加到 9","加到总额包括原先的 3。新增加注幅度为 6，下一次完整再加注至少到 15。",[("对手",3),("匹配",3),("增量",6)],2,"加注增量 9 − 3 = 6 BB")]
        case "K282": return [
            bars("翻前已投 5","以开局为起点，翻牌弃牌后整手牌净亏 5 BB。",[pay("此前投入",-5),pay("弃牌追加",0)],0,"整手净额 −5 BB"),
            bars("只看当前决策","已经投进底池的 5 不能收回。从这个节点起，弃牌不再支付任何筹码。",[pay("弃牌",0),pay("假设跟注",-1)],0,"跟注若亏 1，弃牌多留 1 BB")]
        default: return nil
        }
    }
}
