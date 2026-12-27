import PokerCore
import Foundation

extension DemoSource {
    func mathematics() throws -> [Beat] {
        switch level {
        case "A101": return try best("Ks Kh","Kd 8c 8h 2s 8d","两组三条只取较大的 K 作三条，另一组取两张。")
        case "A102": return try unknowns()
        case "A103": return try union()
        case "A104","A107":
            let o = 9, n = 47, first = Double(o)/Double(n)
            let two = 1-Double(Cards.choose(n-o,2))/Double(Cards.choose(n,2))
            return [
                bars("只发一张","9 张目标牌，剩余 47 张。每张机会相同。",[percent("精确",first),percent("乘二",0.18)],0,"9 ÷ 47"),
                bars("连发两张","无放回。先算两张都不中的概率，再用 1 减去它。",[percent("精确",two),percent("乘四",0.36)],0,"1 − 38/47 × 37/46"),
                bars("命中机会","两张内至少一次命中约 \(pct(two))。乘四会高估 \(fmt(36-100*two)) 个百分点。",[percent("下一张",first),percent("两张内",two)],1,"固定 9 张目标")]
        case "A105":
            return [
                Beat("你在听花","手里两张黑桃，加上两张黑桃公牌。对手亮出 A♥ A♣，已有三条。",try holding("9s 8s","As 4s Kd","9s 8s As 4s","还差一张黑桃")),
                Beat("你补成同花","转牌 K♠ 给了你第五张黑桃，也让公共牌多出一对 K。",try holding("9s 8s","As 4s Kd Ks","9s 8s As 4s Ks","你的牌 · A 高同花")),
                Beat("对手同时升级","看对手的五张。三张 A 加一对 K，葫芦击败同花。这张 K♠ 不能当作干净补牌。",try holding("Ah Ac","As 4s Kd Ks","Ah Ac As Kd Ks","对手 · A 满 K"))]
        case "A106":
            return [
                Beat("翻牌时共有三张黑桃","手里两张黑桃，公牌上一张。只补一张黑桃还不够。",try holding("9s 8s","2s 7d Kh","9s 8s 2s","3 / 5 张黑桃")),
                Beat("转牌连上第一张","T♠ 先把后门听花变成直接听花。",try holding("9s 8s","2s 7d Kh Ts","9s 8s 2s Ts","4 / 5 张黑桃")),
                Beat("河牌再中一次","6♠ 让黑桃凑满五张。若任一街不是黑桃，这条成花路径就会中断。",try holding("9s 8s","2s 7d Kh Ts 6s","9s 8s 2s Ts 6s","5 / 5 张黑桃"))]
        case "A108":
            return [
                Beat("原始牌局","口袋 8，河牌发完已有四张黑桃公牌。黑桃 8 组成同花。",try holding("8s 8h","Qs Js 4s 2d 6s","8s Qs Js 4s 6s","Q 高同花")),
                Beat("全桌交换花色","把所有黑桃与梅花互换，原先的同花仍然成立。",try holding("8c 8h","Qc Jc 4c 2d 6c","8c Qc Jc 4c 6c","Q 高同花")),
                Beat("只换一张底牌","保持公牌不变，只把 8♣ 换成 8♦。现在少一张梅花，只剩一对。",try holding("8d 8h","Qc Jc 4c 2d 6c","8d 8h","一对 8"))]
        case "A201": return [
            chips("双盲入池","小盲 0.5、大盲 1，开局已有 1.5 BB。",[("小盲",0.5),("大盲",1),("按钮",0)],1,"底池 1.5 BB"),
            chips("按钮开到 3","小盲弃牌，已付的 0.5 仍留在底池中。",[("小盲",0.5),("大盲",1),("按钮",3)],2,"底池 4.5 BB"),
            chips("大盲补 2","大盲已经投入 1，只再加 2 就能匹配。双方各 3，加小盲 0.5。",[("小盲",0.5),("大盲",3),("按钮",3)],1,"底池 6.5 BB")]
        case "A202": return potOdds()
        case "A203": return [
            units("分成十份","十种等可能结果，赢 2 次、平 1 次、输 7 次。",[("胜",2),("平",1),("负",7)],"胜率 20%"),
            units("平分计半份","先收下两份胜局，再加平局分到的半份。",[("独赢",2),("平分",0.5),("未获得",7.5)],"2 + 0.5 = 2.5 份"),
            decision("平均底池份额","每局平均分得 2.5 / 10。权益比只数独赢多 5 个百分点。",0.25,0.20,"权益 / 独赢率","25% − 20% = 5 个百分点")]
        case "A204": return priceChange()
        case "A205": return bluffPrices(60,30,[0.2,1.0/3,0.5])
        case "A206":
            let called = Price(pot:40,bet:20,equity:0.20).ev
            return [0.0,0.20,0.4].map { f in
                let value = MathModel.bet(40,20,fold:f,called:0.20)
                return branches("对手弃牌 \(pct(f))","底池 40，推 20。被跟仍有 20% 权益。按各分支出现的概率计净额。","EV "+signed(value),[pay("获弃贡献",40*f),pay("被跟贡献",(1-f)*called)],f == 0 ? 1 : 0)
            }
        case "A207":
            let chance = 1-Double(Cards.choose(48,3))/Double(Cards.choose(50,3))
            return [
                Beat("手中已有一对","剩余 50 张中只有两张 8。翻牌至少出现一张 8 的概率为 \(pct(chance))。",try holding("8s 8h","","8s 8h","命中三条或四条")),
                branches("把命中和落空分开","假设不中净输 3 BB，命中时净赚 X。约八成八的未中局都要交成本。","跟入 3 BB",[percent("命中",chance),percent("未中",1-chance)],1),
                bars("反求命中时的净赢额","若命中必胜，保本需要 (1−h)×3÷h。再检查对手是否有足够筹码。",[Measure("所需",(1-chance)*3/chance,bb((1-chance)*3/chance)),Measure("可赢上限",15,"15 BB")],0,"题设可赢上限不足")]
        case "A208": return valueBranches("命中同花",[(0.95,12,-80),(0.85,12,-80),(0.70,12,-80)],"赢小池、输大池")
        case "A301": return combinations()
        case "A302": return try removal()
        case "A303":
            return [1.0,0.5,0.25].map { f in
                let w = Double(Cards.combos("AKo").count)*f
                return units("入池率 \(pct(f))","AKo 一格有 12 个组合。按参与频率折算，它贡献 \(fmt(w)) 个等效组合。",[("入池",w),("其余",12-w)],"12 × "+pct(f)+" = "+fmt(w))
            }
        case "A304":
            return [
                Beat("只看一手","你持 KQ，公牌中有 K。面对 KJ 可以靠更大的踢脚获胜。",try holding("Ks Qh","Kd 9c 4s 3d 2c","Ks Kd Qh","KQ 对 KJ")),
                units("展开对手范围","范围里 2 份 KJ、3 份 KQ、5 份 AK。它们分别是胜、平、负。",[("赢",2),("平",3),("输",5)],"十份合法权重"),
                units("按权重归一","权益为 (2 + 3/2) ÷ 10 = 35%。打赢一手不代表能打赢整段范围。",[("独赢",2),("平分",1.5),("未获得",6.5)],"摊牌权益 35%")]
        case "A305": return posterior("下注",0.8,0.2)
        case "A306":
            return [
                Beat("甲方先持 A♠K♥","对方的候选里不能再出现这两张实体牌。",try holding("As Kh","","","甲方底牌")),
                Beat("过滤乙方范围","乙方四手 AQs 中，A♠Q♠ 与甲冲突，要先剔除。",.combos(hands:Cards.combos("AQs"),blocked:try Cards.parse("As Kh"),focus:"AQs")),
                units("按相容对重新加权","若甲另有一手不挡 AQs 的底牌，两手甲牌先验等权，相容配对数分别为 3 和 4。",[("甲一",3),("甲二",4)],"分母为 7 个相容配对")]
        case "A307": return [15.0,20.0,24.0].map { value in
            bars("兑现率 \(pct(value/20))","原池 40 BB，原始权益 50%，直接摊牌期望 20 BB。以行动树净收益除以这个基准。",[Measure("基准份额",20,"20 BB"),Measure("计划收益",value,bb(value))],1,"EQR = "+fmt(value)+" ÷ 20")
        }
        case "A308": return trajectory()
        default: throw LabError("没有数学图解")
        }
    }
    func combinations() -> [Beat] {
        [("AA","对子","四张 A 选两张，不区分先后。"),("AKs","同花","两张共用一个花色，每种花色一组。"),("AKo","非同花","A 有四个花色，每张 A 可以搭配三个不同花色的 K。")].map { name,kind,note in
            Beat(kind+" · "+name,note,.combos(hands:Cards.combos(name),blocked:[],focus:name))
        }
    }
    func removal() throws -> [Beat] {
        let ace = try Cards.parse("As")
        let more = try Cards.parse("As Ah")
        return [Beat("AA 有六种配法","每个小格代表一种真实底牌组合。",.combos(hands:Cards.combos("AA"),blocked:[],focus:"AA")),
                Beat("已知一张 A♠","删除所有含 A♠ 的组合。六种配法中有三种被挡住。",.combos(hands:Cards.combos("AA"),blocked:ace,focus:"AA")),
                Beat("再亮出 A♥","对方能持有的 AA 只剩 A♦A♣。",.combos(hands:Cards.combos("AA"),blocked:more,focus:"AA"))]
    }
    func potOdds() -> [Beat] {
        let model = Price(pot:40,bet:20,equity:0.25)
        return [
            chips("先看原底池","从对手下注前的时点开始，原池 40 BB。",[("原池",40),("对手",0),("你",0)],0,"40 BB"),
            chips("对手下注半池","对手放入 20 BB。现在有 60 BB，你还没有付本次跟注。",[("原池",40),("对手",20),("你",0)],1,"40 + 20 = 60 BB"),
            chips("跟注后再算分母","你也补 20 BB。要保本，平均至少拿回 \(pct(model.threshold)) 的最终底池。",[("原池",40),("对手",20),("你",20)],2,"20 ÷ "+fmt(model.final)+" = "+pct(model.threshold))]
    }
    func priceChange() -> [Beat] {
        [20.0,30,40].map { b in
            let p = Price(pot:40,bet:b,equity:0.30)
            return decision("面对 "+bb(b),"原底池 40 BB。冻结 30% 权益，只调价格。"+p.action.headline+"。",p.equity,p.threshold,"权益 / 保本线","跟注 EV  "+signed(p.ev))
        }
    }
    func bluffPrices(_ p:Double,_ b:Double,_ rates:[Double]) -> [Beat] {
        rates.map { f in
            let ev = f == b/(p+b) ? 0 : MathModel.bluff(p,b,f)
            return decision("弃牌率 "+pct(f),"向 \(bb(p)) 下注 \(bb(b))，被跟必败。实际弃牌率与门槛的相对位置决定净收益。",f,b/(p+b),"实际弃牌率 / 门槛","诈唬 EV  "+signed(ev))
        }
    }
    func posterior(_ action:String,_ first:Double,_ second:Double) -> [Beat] {
        let x = 0.5*first, y = 0.5*second
        return [
            bars("行动前","甲乙两组组合初始权重相同。",[percent("甲",0.5),percent("乙",0.5)],-1,"先验"),
            bars("观察到"+action,"甲以 \(pct(first))、乙以 \(pct(second)) 的频率这样做。先验乘行动概率。",[percent("甲",x),percent("乙",y)],0,"未归一权重"),
            bars("更新后的范围","用新的总权重作分母，两组所占的比例重新加到 100%。",[percent("甲",x/(x+y)),percent("乙",y/(x+y))],1,"条件范围")]
    }
    func valueBranches(_ name:String,_ parameters:[(Double,Double,Double)],_ label:String) -> [Beat] {
        parameters.map { f,a,b in
            let ev = f*a+(1-f)*b
            return branches(name+" · "+pct(1-f)+" 不利分支",label+"。按概率加权，合计净收益为 "+signed(ev)+"。","EV "+signed(ev),[pay(pct(f),a),pay(pct(1-f),b)],ev > 0 ? 0 : 1)
        }
    }
    func trajectory() -> [Beat] {
        var rng = DealRandom(82), sum = 0.0
        let values = (1...72).map { i -> Double in
            sum += rng.unit() < 0.5 ? 4 : -2
            return sum/Double(i)
        }
        return [1,12,72].map { n in Beat("第 \(n) 手","各半概率赢 4 或输 2 BB。样本均值 \(signed(values[n-1]))，理论均值始终为 +1 BB。",.series(values:values,count:n,baseline:1)) }
    }
}
