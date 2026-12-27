import PokerCore

extension DemoSource {
    func texture() throws -> [Beat] {
        let examples: [(String,String,String)] = [
            ("彩虹面","Ks 7d 2c","三张三色，彼此的点数间隔较远。两张底牌还不能直接成花。"),
            ("两同花面","Ts 9s 8d","两张黑桃加上相邻点数，顺子听牌和同花听牌都可能出现。"),
            ("单色面","Ts 9s 8s","三个相同花色。持两张黑桃可以直接成花。")]
        let target = ["K081":0,"K083":0,"K082":1,"K084":1,"K085":2][concept]
        let order = target.map { n in examples.indices.filter { $0 != n }+[n] } ?? Array(examples.indices)
        return try order.map { i in
            let e = examples[i]
            return Beat(e.0,e.2,try holding("",e.1,i == 1 ? "Ts 9s" : "",e.0))
        }
    }
    func drawStreet(_ card:String,_ description:String,_ label:String) throws -> [Beat] {
        [Beat("翻牌","手牌 J♠T♠，翻牌出现两张黑桃。K、8 可以成顺，黑桃可以成花。",
              try holding("Js Ts","Qs 9s 3h","Js Ts Qs 9s","翻牌 · 两头顺与同花听牌")),
         Beat("转牌 "+Cards.label(try Cards.parse(card)[0]),description,
              try holding("Js Ts","Qs 9s 3h "+card,card,label))]
    }
    func postflop() throws -> [Beat] {
        let open = TeachingMove("BTN",.raise,"2.5","前位全弃，BTN 开到 2.5 BB。")
        let match = TeachingMove("BB",.call,"SB 弃牌，BB 跟注。带着 5.5 BB 的底池看翻牌。")
        let pass = TeachingMove("BB",.check,"翻牌，BB 先过牌。")
        let cbet = TeachingMove("BTN",.bet,"2","翻前最后进攻者 BTN 再次下注，属于持续下注。")
        let call = TeachingMove("BB",.call,"BB 补 2 BB，转牌底池变成 9.5 BB。")
        let back = TeachingMove("BTN",.check,"按钮也过牌，翻牌没有新投入。")
        let turn = TeachingMove("BB",.check,"转牌，BB 继续过牌。")
        switch level {
        case "C101": return try texture()
        case "C102":
            return [
                Beat("仅看公共牌","翻牌 9♠8♠7♠。先从完整牌堆找能组成的最强五张。",try holding("","9s 8s 7s","","翻牌")),
                Beat("补齐最高两张","J♠T♠ 与翻牌连成同花顺。任何其他相容底牌都不能超过它。",try holding("Js Ts","9s 8s 7s","Js Ts 9s 8s 7s","绝对坚果 · J 高同花顺")),
                Beat("检查实际范围","若候选没有 J♠T♠，即使持有 A♠K♠ 的坚果同花，仍输给这手同花顺。",try holding("As Ks","9s 8s 7s","As Ks","A 高同花"))]
        case "C103": return [
            Beat("顶对","手里的 K 和翻牌最高牌配成一对。",try holding("Ks Qh","Kd 8c 3s","Ks Kd","顶对")),
            Beat("超对","把底牌换为 AA，两张都比翻牌最高点大。",try holding("As Ah","Kd 8c 3s","As Ah","超对")),
            Beat("排除两对","K8 同时与两张公牌配对，不能再记作顶对。",try holding("Ks 8d","Kd 8c 3s","Ks Kd 8d 8c","两对"))]
        case "C104","C105":
            return [
                bars("平均权益","假设甲方整体摊牌权益为 56%，高于乙方。",[percent("甲",0.56),percent("乙",0.44)],0,"给定两组范围 · 平均权益"),
                bars("顶端密度","若达到指定强牌线的比例为甲 9%、乙 18%，乙在这一项占优。",[percent("甲",0.09),percent("乙",0.18)],1,"指定门槛 · 强牌占比"),
                bars("分开作答","提高强牌门槛后重新计数。平均权益并不会随这条分类线改变。",[percent("甲",0.03),percent("乙",0.08)],1,"提高门槛后的示意")]
        case "C106": return [
            Beat("公对三条","公牌两张 8，再持一张 8。",try holding("8s Qc","8d 8c Kh","8d 8c 8s","三条 8")),
            Beat("葫芦","把 Q 换为 K。手牌与公牌又组成了一对 K。",try holding("8s Kc","8d 8c Kh","8d 8c 8s Kc Kh","8 满 K")),
            Beat("四条","最后两张 8 都在底牌里，只剩这一组配法。",try holding("8s 8h","8d 8c Kh","8d 8c 8s 8h","四条 8"))]
        case "C107": return try [
            Beat("过牌看转牌","三张红桃，还需转河连中才能成花。",holding("Ah 3h","Jh 8c 2d","Ah 3h Jh","后门同花")),
            Beat("保留后门机会","转牌来了 6♥，现在只差一张。",holding("Ah 3h","Jh 8c 2d 6h","Ah 3h Jh 6h","直接听花")),
            Beat("看完河牌","Q♥ 完成同花。比较下注时要把过牌的摊牌份额一起算入。",holding("Ah 3h","Jh 8c 2d 6h Qh","Ah 3h Jh 6h Qh","A 高同花"))]
        case "C108": return [
            rangeChart("BTN","同一张低翻牌，先看按钮位的首入范围。","AA"),
            Beat("改为再加注池","下面只取一个较窄的示例范围。大量低端组合退出后，高对的占比会变化。",
                 .range(.init(names:Dictionary(uniqueKeysWithValues:["AA","KK","QQ","JJ","TT","AKs","AQs","AKo"].map { ($0,1) }),focused:"AA",label:"示例 3-bet 范围")))]
        case "C201": return try desk([open,match,pass,cbet])
        case "C202": return sizing()
        case "C203": return posterior("随后过牌",0.25,0.75)
        case "C204":
            return try desk([open,match,pass,cbet,.init("BB",.raise,"8","BB 过牌后加到 8。BTN 只需再跟 6，完整再加注至少到 14。")])
        case "C205": return try desk([open,match,pass,cbet,.init("BB",.allIn,"BB 将剩余筹码一次推出。被跟后不再需要任何未来下注假设。")])
        case "C206": return try desk([open,match,.init("BB",.bet,"2","BB 未先过牌，在翻前进攻者之前主动下注。")])
        case "C207": return try desk([.init("CO",.raise,"2.5","CO 先开池。"),.init("BTN",.raise,"8","BTN 选择在有位置时再加注。"),.init("CO",.call,"两盲弃牌，CO 跟至 8，底池为 17.5。"),.init("CO",.check,"翻牌 CO 先过。"),.init("BTN",.bet,"5","BTN 下注 5 BB。"),.init("CO",.call,"转牌池为 27.5 BB，双方各余 87 BB。")])
        case "C208": return try desk([open,.init("SB",.raise,"10","SB 做 3-bet，留在无位置一侧。"),.init("BTN",.call,"BB 弃牌，按钮跟入。"),.init("SB",.check,"翻前进攻者选择过牌。"),.init("BTN",.bet,"7","BTN 可以利用位置下注。这次首注来自跟注方。")])
        case "C301": return try drawStreet("Ks","一张 K♠ 同时补顺、补花。最好的五张是 K 高同花顺。","K 高同花顺")
        case "C302": return try desk([open,match,pass,back,.init("BB",.bet,"3","翻牌双方过牌，BB 在转牌首先下注，这是转牌试探。")])
        case "C303": return try desk([open,match,pass,back,turn,.init("BTN",.bet,"3","按钮错过翻牌后第一次在转牌下注，属于延迟持续下注。")])
        case "C304": return try desk([open,match,pass,cbet,call,turn,.init("BTN",.bet,"6","同一进攻者在转牌再次下注。计算时要改用跟过翻牌的子范围。")])
        case "C305": return geometric()
        case "C306": return try [
            Beat("转牌面对全下","你有 4 张同花色牌。若已知对手两张底牌，河牌有 44 种可能。",holding("As Ks","7s 6s 2d Qh","As Ks 7s 6s","听花 · 转牌")),
            Beat("可能的河牌一","J♠ 完成同花。这里只是其中一条路径。",holding("As Ks","7s 6s 2d Qh Js","Js","河牌 · 命中")),
            Beat("可能的河牌二","改发 J♦ 就没中。跟注时应使用所有合法河牌的加权结果。",holding("As Ks","7s 6s 2d Qh Jd","Jd","河牌 · 未命中"))]
        case "C307": return [
            chips("原注与加到额","你先下 6，对方加到 18。已投入的 6 仍在本街账上。",[("你",6),("对手",18)],1,"还需补 12 BB"),
            chips("只跟注","把自己的本街总额补到 18。若双方仍有后手，河牌还可能继续下注。",[("你",18),("对手",18)],0,"6 + 12 = 18 BB"),
            chips("改为最小再加","另一路线是按 12 的完整增量加到 30。本次实际需追加 24。",[("你",30),("对手",18)],0,"18 + 12 = 30 BB")]
        case "C308": return posterior("转牌过牌",0.3,0.7)
        case "C401": return thinValue()
        case "C402": return catchBluff()
        case "C403":
            return [0.50,0.40,0.25].map { f in decision("阻断后弃牌率 "+pct(f),"同样下半池，若挡住对手原本会弃的手牌，诈唬价值可能下降。",f,1.0/3,"弃牌率 / 门槛","纯诈唬  "+signed(MathModel.bluff(60,30,f))) }
        case "C404": return try [
            Beat("转牌仍有机会","河牌还能补黑桃，或等到 8、K 成顺。",holding("Js Ts","Qs 9s 3d 2c","Js Ts Qs 9s","听顺与听花")),
            Beat("两种目标都错过","4♥ 没补顺或花。J 高可能只赢极少数更弱的落空牌。",holding("Js Ts","Qs 9s 3d 2c 4h","4h","河牌 · 落空")),
            Beat("另一张河牌","若换成 T♥，获得一对。过牌可能赢池，不能直接按零价值定价。",holding("Js Ts","Qs 9s 3d 2c Th","Ts Th","河牌 · 一对"))]
        case "C405": return sizing(nuts:true)
        case "C406":
            return [chips("先下小注","原池 40，你下注 5。",[("原池",40),("你",5),("对手",0)],1,"底池 45 BB"),
                    chips("对手加到 20","现在底池 65。你已下 5，待跟差额只有 15。",[("原池",40),("你",5),("对手",20)],2,"20 − 5 = 15 BB"),
                    chips("匹配到 20","双方投入相等，最终池 80 BB。保本只需 15 ÷ 80。",[("原池",40),("你",20),("对手",20)],1,"跟注门槛 18.75%")]
        case "C407":
            return [0.1,0.3,0.6].map { f in
                bars("诱导下注率 "+pct(f),"示例只看对方的弱牌。你总能赢，主动下 10 获跟 40%，或先过牌诱导对方下 15。",[pay("主动下",4),pay("过牌跟",15*f)],15*f>4 ? 1 : 0,"相对直接摊牌的额外收入")
            }
        case "C408": return try desk([open,match,pass,cbet,call,turn,.init("BTN",.bet,"6","转牌再下注。"),.init("BB",.call,"只保留能跟两次的组合。"),.init("BB",.check,"河牌先过。"),.init("BTN",.bet,"16","连续三次下注。只按当时可见的组合评估最后决策。")])
        default: throw LabError("未识别的翻后示例")
        }
    }
    func sizing(nuts:Bool = false) -> [Beat] {
        let amounts = [10.0,20,40], rates = [0.8,0.55,0.20]
        return amounts.indices.map { i in
            let f = rates[i]
            let label = nuts ? "坚果牌 · 额外收入" : "给定跟弃树 · 总收益"
            let values = amounts.indices.map { j in
                pay("下注 "+fmt(amounts[j]),nuts ? amounts[j]*rates[j] : MathModel.bet(40,amounts[j],fold:1-rates[j],called:0.35))
            }
            return bars("下注 "+bb(amounts[i]),"向 40 BB 底池下注，假设该档跟注率 \(pct(f))。"+(nuts ? "必胜时，额外收益是金额乘跟注率。" : "被跟权益固定 35%，其余直接获池。"),values,i,label)
        }
    }
    func geometric() -> [Beat] {
        let plan = MathModel.geometric(20,30,streets:2)
        return [chips("剩两街","原池 20，各余 30。若每街都获跟，按半池下注可恰好打光。",[("甲后手",30),("底池",20),("乙后手",30)],1,"有效后手 30 BB"),
                chips("转牌各投入 "+bb(plan.bets[0]),"首次各付 10，底池翻倍为 40，双方各剩 20。",[("甲后手",20),("底池",40),("乙后手",20)],1,"40 BB × 50% = 20 BB"),
                chips("河牌各投入 "+bb(plan.bets[1]),"最后两份 20 都进池，双方后手归零。",[("甲后手",0),("底池",plan.final),("乙后手",0)],1,"最终底池 "+bb(plan.final))]
    }
    func thinValue() -> [Beat] {
        [0.8,0.5,0.2].map { weaker in
            let delta = 0.7*weaker*10-0.3*10
            return bars("弱牌跟注率 "+pct(weaker),"假设七成弱牌、三成强牌。下 10 BB，强牌必跟。两条分支相加是相对过牌的增量。",[pay("弱牌多付",7*weaker),pay("强牌损失",-3),pay("净变化",delta)],2,"下注相对过牌")
        }
    }
    func catchBluff() -> [Beat] {
        [0.15,0.25,0.4].map { f in
            let p = Price(pot:60,bet:30,equity:f)
            return decision("诈唬占 "+pct(f),"原池 60，下注 30。纯抓诈牌只赢诈唬，跟注权益等于诈唬占比。",f,p.threshold,"诈唬占比 / 保本线","跟注 EV  "+signed(p.ev))
        }
    }
}
