import PokerCore

extension DemoSource {
    func evidence() throws -> [Beat] {
        switch level {
        case "E101": return [
            units("看过 20 手","只统计大盲面对指定偷盲开池的局面。20 手当中有 12 手没有这个机会。",[("有机会",8),("不适用",12)],"观察手数 20"),
            units("保留有效机会","8 次符合条件，其中 5 次弃牌、2 次跟注、1 次加注。",[("弃",5),("跟",2),("加",1)],"分母 8"),
            units("计算弃牌率","跟注和加注都属于继续。5 次弃牌要除以 8 次有效机会。",[("弃牌",5),("继续",3)],"5 ÷ 8 = 62.5%")]
        case "E102": return [
            units("枪口位 · 20 手","主动入池的四手里有三手加注。强制盲注不算主动入池。",[("加注",3),("仅跟",1),("未入",16)],"VPIP 20%   /   PFR 15%"),
            units("按钮位 · 20 手","同一位玩家在按钮位更宽。主动入池十手，其中八手有翻前加注。",[("加注",8),("仅跟",2),("未入",10)],"VPIP 50%   /   PFR 40%"),
            units("合并两个位置","合并后分母为 40。总体值会掩盖不同位置之间的差异。",[("加注",11),("仅跟",3),("未入",26)],"VPIP 35%   /   PFR 27.5%")]
        case "E103","E108":
            return try [5,25,50].map { n in
                let k = n*4/5
                guard let bounds = MathModel.wilson(k,n) else { throw LabError("区间示例缺少有效机会") }
                let note = level == "E108" ? (bounds.lowerBound>0.6 ? "底池 40，下 60 纯诈唬的门槛是 60%。区间下端也高于门槛。" : "底池 40，下 60 纯诈唬。区间仍跨过 60% 的保本线，结论对假设敏感。") :
                    (n==5 ? "5 次机会中有 4 次弃牌。黑点是样本比例，两端是威尔逊区间。" : "弃牌比例仍为 80%。在同样的抽样假设下，机会越多，区间越窄。")
                return Beat("\(n) 次机会",note,.interval(k,n,bounds,level == "E108" ? 0.6 : nil))
            }
        case "E104": return [
            units("只看到 5 次摊牌","20 次下注中，15 次对手弃牌。摊牌显示 2 次诈唬、3 次价值下注。",[("诈唬",2),("价值",3),("未知",15)],"摊牌子集 2 / 5"),
            units("未亮牌的全是价值牌","先取一个极端。若另外 15 次都没有诈唬，总体只有 2 次诈唬。",[("诈唬",2),("价值",18)],"下界 2 / 20 = 10%"),
            units("未亮牌的全是诈唬","再看另一个极端。仅凭这些摊牌，整体诈唬率只能限定在 10% 到 85%。",[("诈唬",17),("价值",3)],"上界 17 / 20 = 85%")]
        case "E105": return [
            units("半池下注","面对半池的十次里弃了两次。",[("弃牌",2),("继续",8)],"弃牌率 20%"),
            units("满池下注","面对满池的十次里弃了七次。",[("弃牌",7),("继续",3)],"弃牌率 70%"),
            units("合并会丢掉尺度信息","二十次合在一起得到 45%，无法代表面对任一个尺寸时的实际倾向。",[("弃牌",9),("继续",11)],"合计 9 / 20 = 45%")]
        case "E106": return [
            units("观察记录","10 次符合条件的机会，记下 6 次弃牌。它描述的是已经发生的事。",[("弃牌",6),("继续",4)],"观察到 60%"),
            branches("固定一个模型","先假定今后在同一节点仍弃牌 60%。这是待检验的假设。","假设甲",[percent("弃牌",0.6),percent("继续",0.4)],0),
            branches("换一个假设","即使真实概率为 50%，十次中也可能恰好弃六次。对照两个模型再行动。","假设乙",[percent("弃牌",0.5),percent("继续",0.5)],1)]
        case "E107": return [
            units("先验 Beta(2, 2)","用两个弃牌和两个继续的等效计数表达初始判断。",[("弃",2),("继续",2)],"均值 2 / 4 = 50%"),
            units("加入 4 次弃牌","更新为 Beta(6, 2)。四次全弃的样本仍与原先的判断共同决定后验。",[("弃",6),("继续",2)],"均值 6 / 8 = 75%"),
            units("又观察到 2 次继续","把新数据加到对应的一侧。后验变为 Beta(6, 4)。",[("弃",6),("继续",4)],"均值 6 / 10 = 60%")]
        case "E201","E207": return jointFolds()
        case "E202": return [
            chips("已经付出的盲注","全弃到小盲。小盲 0.5 与大盲 1 都在底池里。",[("已付",0.5),("大盲",1),("新投入",0)],0,"当前底池 1.5 BB"),
            chips("从 0.5 加到 3","只追加 2.5 BB。以此刻弃牌为零点，赢下原池可多得 1.5 BB。",[("已付",0.5),("大盲",1),("新投入",2.5)],2,"风险 3 − 0.5 = 2.5 BB"),
            decision("只靠弃牌获利","假设对手继续时你净损失新投入。需获弃 2.5 ÷ (1.5 + 2.5) 才保本。",0.7,0.625,"大盲弃牌率 / 门槛","净收益 "+signed(MathModel.bluff(1.5,2.5,0.7)))]
        case "E203": return [
            units("先找开池者","20 次开池中，只有 5 次面对再加注。",[("遇 3-bet",5),("其余",15)],"有效机会 5 次"),
            units("观察后续回应","3 次弃牌、1 次跟注、1 次 4-bet。两种继续方式都不计入分子。",[("弃牌",3),("跟注",1),("再加",1)],"面对 3-bet 弃牌率 60%")]
        case "E204","E208":
            let isSqueeze = level == "E204"
            return [0.05,0.2,0.45].map { f in
                let gain = (1-f)*0.8, loss = -2.5*f
                return branches((isSqueeze ? "遭挤压 " : "遭过牌加注 ")+pct(f),"简化示例。未遇反击平均赚 0.8 BB，遇到就放弃并损失 2.5 BB。图中为加权贡献。","EV "+signed(gain+loss),[pay("正常继续",gain),pay("遭反击",loss)],gain+loss>=0 ? 0:1)
            }
        case "E205":
            return [10.0,20,40].map { b in
                let rate = 0.4
                return decision("下注 "+bb(b),"假设不论尺度，对手都弃 40%。被跟必输时，所冒风险会随下注增大。",rate,b/(40+b),"固定弃牌率 / 门槛","原池 40  ·  收益 "+signed(MathModel.bluff(40,b,rate)))
            }
        case "E206","E306": return thinValue()
        case "E301": return bluffPrices(40,24,[0.25,0.375,0.55])
        case "E302": return posterior("翻牌跟注",0.9,0.3)
        case "E303": return bluffPrices(60,30,[0.2,1.0/3,0.5])
        case "E304": return catchBluff()
        case "E305": return try suitBlocker()
        case "E307": return twoStreets(optimal:true)
        case "E308": return [
            decision("先前的观察","河牌向 60 下 30，被跟必输。起初对手弃得多，纯诈唬有利。",0.55,1.0/3,"弃牌率 / 门槛","收益 "+signed(MathModel.bluff(60,30,0.55))),
            decision("对手增加跟注","新一批同类机会中，弃牌率降到 20%。继续沿用旧假设会高估诈唬。",0.2,1.0/3,"弃牌率 / 门槛","收益 "+signed(MathModel.bluff(60,30,0.2))),
            bars("重新比较行动","若新模型成立且过牌收益为零，减少这类纯诈唬。先检查样本和位置是否可比。",[pay("过牌",0),pay("下注",MathModel.bluff(60,30,0.2))],0,"当前模型")]
        default: throw LabError("未识别的对手模型图解")
        }
    }
    func jointFolds() -> [Beat] {
        [units("第一人弃牌","从 20 条等权路径开始。甲在 12 条中弃牌。",[("甲弃",12),("甲继续",8)],"12 / 20 = 60%"),
         units("再看第二人","只在甲已弃的 12 条路径里，乙有 9 条也弃牌。这个条件不能漏掉。",[("乙弃",9),("乙继续",3)],"9 / 12 = 75%"),
         units("两人都弃牌","联合弃牌率是 60% × 75%。只有在同一条件下独立，才能直接乘两个边际弃牌率。",[("都弃",9),("至少一人继续",11)],"9 / 20 = 45%")]
    }
    func suitBlocker() throws -> [Beat] {
        let board = "Ks 9s 8d 4c 2h", known = try Cards.parse(board)
        let value = Cards.combos("99",excluding:known)+Cards.combos("88",excluding:known)
        let air = try ["Qs Js","Qs Ts","As Js"].map { s -> Combo in
            let pair = try Cards.parse(s)
            return Combo(pair[0],pair[1])
        }
        var scenes = [Beat]()
        for hand in ["Kh Qh","Kh Qs"] {
            let h = try Cards.parse(hand)
            let count = air.filter { !$0.conflicts(h+known) }.count
            let equity = try Odds.calculate(OddsInput(hero:h,board:known,range:(value+air).filter { !$0.conflicts(h) })).equity
            let p = Price(pot:60,bet:30,equity:equity)
            scenes.append(Beat(Cards.show(h),hand == "Kh Qh" ? "假设等权下注范围中有 99、88 共六手价值牌，另有三手黑桃诈唬。" : "把红桃 Q 换成黑桃 Q。你仍是一对 K，却挡掉了两手可能的诈唬。",try holding(hand,board,Cards.show([h[1]]),"同一河牌  ·  原池 60  /  下注 30")))
            scenes.append(Beat("保留 \(count) 手诈唬","只赢诈唬。跟注门槛 \(pct(p.threshold))，此时权益 \(pct(equity))，跟注 EV 为 \(signed(p.ev))。",.combos(hands:air,blocked:h,focus:"诈唬候选")))
        }
        return scenes
    }
}
