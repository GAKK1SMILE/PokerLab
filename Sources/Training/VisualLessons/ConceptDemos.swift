import PokerCore
extension DemoSource {
    func specializedConcept() throws -> [Beat]? {
        if let seats = try openingConcept() { return seats }
        if let street = try streetConcept() { return street }
        if let strategy = strategyConcept() { return strategy }
        switch concept {
        case "K221":
            return [0.25,0.5,1.0].map { f in
                let b = 40*f, ratio = 1+2*f
                return chips("双方各投 "+pct(f)+" 池","原池 40。只有一人跟注，双方各付 "+bb(b)+"，新底池就是原池的 "+fmt(ratio)+" 倍。",[("原池",40),("下注",b),("跟注",b)],2,"1 + 2 × "+pct(f)+" = "+fmt(ratio))
            }
        case "K226":
            return [40.0,60,100].map { pot in
                let uncapped = pot*0.05, fee = MathModel.rake(pot,rate:0.05,cap:3)
                return bars("底池 "+bb(pot),"按 5% 计算，最多收 3 BB。封顶后即使底池再增大，实扣也不再增加。",[Measure("按比例",uncapped,bb(uncapped)),Measure("实际扣除",fee,bb(fee))],1,"扣除上限 3 BB",limit:3)
            }
        case "K227":
            return [chips("翻前全弃给按钮","假设本桌采用未见翻牌免抽水。按钮开到 2.5，双盲弃牌，没有发出翻牌。",[("小盲",0.5),("大盲",1),("抽水",0)],2,"按钮净赢 1.5 BB"),
                    chips("若翻牌后才结束","换一手已发翻牌的底池。假设底池 40，按 5% 且未封顶，需扣 2 BB。",[("原池",40),("可分配",38),("抽水",2)],2,"40 × 5% = 2 BB")]
        case "K228","K229","K230":
            return try desk([.init("HJ",.raise,"2.5","HJ 开池。"),.init("BTN",.call,"按钮跟入。"),.init("BB",.call,"大盲跟注。三人看翻牌。"),.init("BB",.bet,"3","大盲先下注 3 BB。HJ 夹在下注者和按钮之间。"),.init("HJ",.call,"HJ 跟注后身后还有人，不能保证能按这个价格看转牌。"),.init("BTN",.raise,"12","按钮加到 12。行动重新回到大盲，之后才轮到 HJ。")])
        case "K233": return Array(try complexPots().prefix(2))
        case "K234": return Array(try complexPots().prefix(3))
        case "K236":
            let split = try Payout(invested:[5,5,5],scores:[2,2,1],first:0)
            return [units("三人各投入 5 枚","甲乙并列第一，丙落败。最小筹码是一枚，不能把 15 枚平均切成两份。",[("甲",5),("乙",5),("丙",5)],"主池共 15 枚"),
                    units("先均分整枚","每人先分 7 枚，多出 1 枚。",[("甲",7),("乙",7),("余",1)],"15 = 7 × 2 + 1"),
                    units("再按约定次序分配","假设本桌按指定顺序从甲开始分配零头。甲多拿一枚。",[("甲",Double(split.awards[0])),("乙",Double(split.awards[1]))],"合计 15 枚")]
        case "K244","K245": return try outcome()
        case "K246":
            return [units("全下锁定权益","假设可分配底池 100 BB，你有 70% 权益。按全下时的权益计算长期平均毛份额。",[("你的份额",70),("对手",30)],"调整后毛份额 70 BB"),
                    chips("当次结果可能不同","假设这次没有平分且你输了。实际拿回零，但在全下时的权益基准仍是 70 BB。",[("实际",0),("调整后",70)],1,"单手结果与权益分开记录")]
        case "K250":
            return [5.0,25,100].map { behind in
                chips("跟注前后手 "+bb(behind),"眼前只需付 5 BB。跟注后双方还能继续投入最多 "+bb(behind-5)+"，未来风险随有效深度变化。",[("跟注前",behind),("待跟",5),("跟注后",behind-5)],2,"最多再付 "+bb(behind-5))
            }
        case "K255":
            return [units("回看十个决策","先按同一判分口径筛出 4 道误判题。",[("误判",4),("正确",6)],"共 10 题"),
                    units("按错因重排","其中三题都少扣了跟注成本。这类重复出现的问题可以安排同类复测。",[("漏扣成本",3),("其他",1)],"3 次同类错误")]
        case "K078","K217","K218": return try DemoSource(level:"F101",concept:"").complexPots()
        case "K286":
            return [units("先记录正常流程","假设连续 5 次决策都先核对价格，再作答。",[("已核对",5),("跳过",0)],"前 5 手"),
                    units("发现行为改变","连续输牌后，又做了 5 次决策，其中 4 次没有核对价格。先暂停并标记这段牌谱。",[("已核对",1),("跳过",4)],"后 5 手"),
                    units("遮住输赢再复盘","仅凭输赢不能判断情绪是否影响了决策。重看这 4 次，逐一核对当时的信息。",[("逐手复盘",4),("其余",1)],"先复盘，再恢复练习")]
        case "K287":
            return [(100,4.0),(200,6),(500,10)].map { n,result in
                let rate = 100*result/Double(n)
                return bars("累计 \(n) 手","净赢 "+bb(result)+"。总收益除以总手数，再乘 100，才是每百手大盲数。",[Measure("每百手",rate,bb(rate)),Measure("累计",result,bb(result))],0,fmt(result)+" ÷ "+String(n)+" × 100 = "+fmt(rate))
            }
        case "K288":
            return [bars("两种等可能结果","每手等可能赢 3 BB 或输 1 BB。平均每手赚 1 BB。",[pay("赢",3),pay("输",-1)],-1,"均值 +1 BB",limit:1),
                    bars("离均值有多远","两个结果分别偏离均值 +2 和 −2。先平方，两个结果都得到 4。",[pay("高于均值",2),pay("低于均值",-2)],-1,"方差 4 BB²"),
                    bars("回到原单位","方差开平方，标准差为 2 BB。它衡量波动大小，与均值不同。",[Measure("均值",1,"1 BB"),Measure("标准差",2,"2 BB")],1,"√4 = 2 BB")]
        default: return nil
        }
    }
}
