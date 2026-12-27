import PokerCore

extension DemoSource {
    func complexPots() throws -> [Beat] {
        switch level {
        case "F101":
            return [120.0,65,20].map { stack in
                let effective = min(80,stack)
                return chips("有效后手 "+bb(effective),"双方最多还能各自投入 \(bb(effective))。取较短一方除以当前底池，是否打光还要看牌力和范围。",[("你",80),("底池",20),("对手",stack)],stack < 80 ? 2:0,"SPR = "+fmt(effective)+" ÷ 20 = "+fmt(effective/20))
            }
        case "F102": return geometric()
        case "F103": return valueBranches("小同花",[(0.9,15,-30),(0.9,15,-100),(0.9,15,-200)],"九成赢 15 BB，一成输给大同花并损失全部有效后手")
        case "F104":
            let p = Price(pot:100,bet:50,equity:0.255)
            let rake = MathModel.rake(p.final,rate:0.05,cap:5)
            let net = p.final-rake
            return [
                decision("未扣抽水","底池 100，跟对手 50，摊牌权益 25.5%。跟后总额 200 BB。",p.equity,p.threshold,"权益 / 门槛","跟注 EV  "+signed(p.ev)),
                chips("按 5% 抽水，封顶 5","按比例为 10，触及上限后实扣 5。跟注成本仍然是 50 BB。",[("原池",100),("对手",50),("你",50),("扣除",rake)],3,"可分配 200 − 5 = 195 BB"),
                decision("重新计算门槛","分母变成 195。权益没有变化，跟注净额却由正转负。",p.equity,p.cost/net,"权益 / 扣除后的门槛","跟注 EV  "+signed(p.equity*net-p.cost))]
        case "F105":
            let replies = [percent("末位弃牌",0.5),percent("末位跟注",0.3),percent("末位加注",0.2)]
            return [branches("你在中间跟入","前位下注 10，你跟入 10。末位玩家还可以选择三种不同回应。","跟注 10",replies,0),
                    branches("末位也跟入","假设末位弃牌时你平均赚 4 BB，末位跟入后只赚 1 BB，被加注就弃牌。","条件净额",[pay("弃牌",4),pay("跟注",1),pay("加注",-10)],1),
                    branches("三条路线一起算","每条路线的净额乘出现概率。2 + 0.3 − 2，合计只剩 0.3 BB。","EV +0.3 BB",[pay("弃牌贡献",2),pay("跟注贡献",0.3),pay("加注贡献",-2)],2)]
        case "F106":
            return [(0.50,0.80),(0.625,0.64),(0.80,0.50)].map { a,b in
                bars("至少一人防守 "+pct(1-a*b),"先看甲的弃牌率，再看甲已弃时乙的弃牌率。不同分工也能得到相同的联合防守率。",[percent("甲弃",a),percent("乙条件弃",b),percent("两人都弃",a*b)],2,"联合防守 = 1 − "+pct(a*b))
            }
        case "F107":
            let layers = try MathModel.sidePots([30,60,100])
            guard layers.pots.map(\.amount) == [90,60], layers.refund == [0,0,40] else { throw LabError("边池示例不守恒") }
            return [Beat("三人投入","甲 30、乙 60、丙 100。每枚筹码代表 10 BB。先看三人都能匹配的部分。",.split(stage:0)),
                    Beat("每人先拿出 30","第一层有 90 BB。甲已用完筹码，三人都有资格争夺主池。",.split(stage:1)),
                    Beat("乙和丙各再拿出 30","第二层有 60 BB。只有乙和丙能赢这个边池。",.split(stage:2)),
                    Beat("退回没被跟的 40","丙剩下的 40 没有人匹配，原路退回。主池、边池和退还合计仍为 190 BB。",.split(stage:3))]
        case "F108":
            return try desk([.init("UTG",.raise,"2.5","大盲 1，枪口位加到 2.5。记住完整加注幅度 1.5。"),
                             .init("HJ",.call,"HJ 跟到 2.5，已经行动过。"),
                             .init("CO",.allIn,"CO 仅有 3 BB。全下只增加 0.5，未达到完整加注幅度。"),
                             .init("UTG",.call,"其余玩家弃牌。回到 UTG 时尚差 0.5，并未重开加注权。"),
                             .init("HJ",.call,"HJ 同样只能跟或弃。两人各补 0.5 后结束翻前。")],short:("CO",3))
        case "F201":
            return try [Beat("翻牌听两头顺","按钮开池，大盲跟注。6 或 J 都能补顺。",holding("9s 8d","7h Tc 2c","9s 8d 7h Tc","翻牌 · 8 张补顺牌")),
                        Beat("转牌成顺","大盲跟过翻牌。转牌 6♦ 连成 T 高顺，后续只看继续的组合。",holding("9s 8d","7h Tc 2c 6d","9s 8d 7h Tc 6d","转牌 · T 高顺")),
                        Beat("河牌改变相对牌力","第三张梅花到来。要重新核对对手跟过两街的牌中，有几手同时持两张梅花。",holding("9s 8d","7h Tc 2c 6d Kc","Tc 2c Kc","河牌 · 同花可能完成"))]
        case "F202":
            let h = 1-Double(Cards.choose(48,3))/Double(Cards.choose(50,3))
            return [
                branches("先看能否入池","跟入后，假设身后 20% 会挤压，你遇到挤压就放弃。","口袋对子",[percent("遭挤压",0.2),percent("看翻牌",0.8)],0),
                branches("再看翻牌","已看到翻牌时，至少击中一张同点数的概率约 \(pct(h))。","看到翻牌",[percent("中三或四条",h),percent("不中就弃",1-h)],0),
                branches("合并条件","假定挤压与发牌独立。走到看翻牌且命中的概率为 80% 乘命中率。","从跟入起",[percent("遭挤压",0.2),percent("看到并中",0.8*h),percent("看到未中",0.8*(1-h))],1)]
        case "F203": return try outcome()
        case "F204": return [
            bars("小盲补齐","给定强弱各半。强牌 20% 补齐，弱牌 80% 补齐。观察到补齐后重新归一。",[percent("强牌",0.2),percent("弱牌",0.8)],1,"补齐后的示例范围"),
            bars("改为小盲加注","同一组牌，强牌 80% 加注，弱牌 20% 加注。进入同一翻牌时两套范围已有区别。",[percent("强牌",0.8),percent("弱牌",0.2)],0,"加注后的示例范围")]
        case "F205": return try fourBetPot()
        case "F206": return [
            decision("基准策略","原池 60，半池下注，被跟必输。对手若按临界频率弃牌，打与不打等值。",1.0/3,1.0/3,"弃牌率 / 保本线","诈唬 EV  0 BB"),
            decision("固定对手","若对手始终弃一半，增加纯诈唬可获利。换策略前先验证观察是否可靠。",0.5,1.0/3,"弃牌率 / 保本线","诈唬 EV  "+signed(MathModel.bluff(60,30,0.5))),
            decision("允许反制","若只用空气下注，知道这一点的抓诈牌可以全跟。重新评估策略的最坏收益。",0,1.0/3,"弃牌率 / 保本线","诈唬 EV  −30 BB")]
        case "F207":
            return [chips("逐笔相加","按钮开到 3，小盲弃牌，大盲跟。已下的盲注计入各自总额。",[("按钮",3),("小盲",0.5),("大盲",3)],2,"底池 6.5 BB"),
                    bars("对照牌谱","假设牌谱写的是 7.5 BB。多出的 1 BB 可能来自重复计入大盲。",[Measure("按行动",6.5,"6.5 BB"),Measure("牌谱",7.5,"7.5 BB")],1,"差额 1 BB"),
                    units("区分可修复与未知","能核实双盲和行动时可以重建底池。没亮出的对手底牌仍保持未知。",[("已核实",2),("未知",1)],"盲注  /  行动  /  对手牌")]
        case "F208": return [
            units("先遮住结局","三手牌中，只有甲乙拥有相同模型和单位的行动收益。丙缺少对手范围。",[("可比",2),("待查",1)],"先审证据"),
            bars("比较甲乙","用最佳行动 EV 减实际所选 EV。甲损失 0.4 BB，乙损失 1.3 BB。",[Measure("甲",0.4,"0.4 BB"),Measure("乙",1.3,"1.3 BB")],1,"同模型下的损失"),
            branches("安排复盘","先看损失较大的乙，再看甲。丙等待补充信息，不能按零损失处理。","复盘次序",[Measure("乙",1.3,"第 1"),Measure("甲",0.4,"第 2"),Measure("丙",0,"待查")],0)]
        default: throw LabError("未识别的复盘图解")
        }
    }
    func outcome() throws -> [Beat] {
        let h = "As Ks", b = "7s 6s 2d Qh", opponent = try Cards.parse("Qd Qc")
        let odds = try Odds.calculate(OddsInput(hero:Cards.parse(h),board:Cards.parse(b),range:[Combo(opponent[0],opponent[1])]))
        let p = odds.price(pot:60,bet:10)
        return [
            Beat("锁定转牌信息","对手亮出 Q♦Q♣ 并推入 10，原池 60。你有 \(pct(p.equity)) 权益，门槛 \(pct(p.threshold))。",try holding(h,b,"As Ks 7s 6s","跟注 EV  "+signed(p.ev))),
            Beat("河牌分支一","J♠ 让你补成同花。记录结果，保留原来的跟注评分。",try holding(h,b+" Js","As Ks 7s 6s Js","命中  ·  原 EV "+signed(p.ev))),
            Beat("河牌分支二","J♦ 让你输给三条。换一张河牌不应改变转牌决策当时的价值。",try holding(h,b+" Jd","Jd","未中  ·  原 EV "+signed(p.ev)))]
    }
    func fourBetPot() throws -> [Beat] {
        var scenes = try desk([.init("BTN",.raise,"2.5","按钮开到 2.5。"),.init("SB",.raise,"10","小盲再加到 10。"),
                               .init("BTN",.raise,"25","大盲弃牌，按钮做 4-bet。"),.init("SB",.call,"小盲跟注。底池 51 BB，各自还剩 75 BB。")])
        let ev = MathModel.bet(51,75,fold:0.3,called:0.45)
        scenes.append(bars("翻牌比较","假设推注时对手弃 30%，被跟有 45% 权益。与题设过牌净收益 24 BB 比较。",[pay("过牌",24),pay("全下",ev)],ev > 24 ? 1:0,"SPR = 75 ÷ 51 ≈ 1.47"))
        return scenes
    }
}
