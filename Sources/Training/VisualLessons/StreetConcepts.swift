import PokerCore

extension DemoSource {
    func streetConcept() throws -> [Beat]? {
        let open = TeachingMove("BTN",.raise,"2.5","翻前按钮位率先加注。")
        let big = TeachingMove("BB",.call,"大盲跟注，小盲弃牌。底池 5.5 BB。")
        let pass = TeachingMove("BB",.check,"大盲在翻牌先过牌。")
        let back = TeachingMove("BTN",.check,"有位置的按钮也过牌，本街没有新的投入。")
        let reraise = TeachingMove("SB",.raise,"10","小盲加到 10 BB，成为翻前最后进攻者。")
        let call = TeachingMove("BTN",.call,"大盲弃牌，按钮跟到 10 BB。翻牌底池 21 BB。")
        switch concept {
        case "K090": return try [
            Beat("干燥且相对静态","假设对手拿 A♥Q♥。你和对手都有顶对，你用 K 踢脚领先。",holding("As Ks","Ac 7h 2d","As Ac Ks","AK 领先 AQ")),
            Beat("大部分低张不改变先后","转牌 3♣ 后，原先的比较结果不变。",holding("As Ks","Ac 7h 2d 3c","As Ac Ks","AK 仍领先")),
            Beat("也有例外","若改发 Q♦，对手就会有两对。静态只描述相对稳定程度。",holding("Ah Qh","Ac 7h 2d Qd","Ah Ac Qh Qd","对手反超 · 两对"))]
        case "K091": return try [
            Beat("顺子与同花都可能变化","持 J♠T♠，面对连接紧密的两同花翻牌。",holding("Js Ts","9s 8s 6d","Js Ts 9s 8s","两种听牌")),
            Beat("转牌出现 7","点数相连，组成 J 高顺。",holding("Js Ts","9s 8s 6d 7h","Js Ts 9s 8s 7h","顺子")),
            Beat("转牌换成黑桃 2","花色补齐，组成 J 高同花。不同转牌能显著改变牌力结构。",holding("Js Ts","9s 8s 6d 2s","Js Ts 9s 8s 2s","同花"))]
        case "K097": return try desk([open,big])
        case "K098": return try desk([open,reraise,call])
        case "K100": return [
            units("整段范围","假设到达翻牌的 10 份等权组合中有强牌、中牌和弱牌。",[("强",3),("中",4),("弱",3)],"共 10 份"),
            units("统一下注","题设让每一手都下四分之一池。十份全部下注，过牌权重为零。",[("下注",10),("过牌",0)],"范围下注率 100%")]
        case "K101": return [
            units("保留两种行动","一个简化策略只允许过牌和下小注。",[("过牌",5),("小注",5)],"10 份等权手牌"),
            units("加入大注","原先的五份下注分为三份小注和两份大注。总下注频率不变，尺度分布改变了。",[("过牌",5),("小注",3),("大注",2)],"总下注率 50%")]
        case "K102","K118": return try desk([open,big,pass,back])
        case "K103","K128","K277":
            let capped = concept == "K128"
            let steps = [
                units("所有强牌都下注","若模型规定 4 份坚果全部下注，6 份普通牌过牌，那么过牌一侧缺少坚果。",[("坚果下注",4),("坚果过牌",0),("其他过牌",6)],"过牌范围封顶"),
                units("留一些坚果过牌","改成只用其中 3 份坚果下注。对手看到过牌后仍要考虑剩下的 1 份坚果。",[("坚果下注",3),("坚果过牌",1),("其他过牌",6)],"过牌中坚果占 1 / 7")]
            return capped ? Array(steps.reversed()) : steps
        case "K105","K208":
            return [bars("行动前","假设弱牌和强牌权重相同。你面对弱牌有 70% 权益，面对强牌只有 20%。",[percent("弱牌",0.5),percent("强牌",0.5)],-1,"整体权益 45%"),
                    bars("下注筛选范围","弱牌只有四分之一跟注，强牌全跟。被跟以后，弱牌权重降到 20%。",[percent("弱牌",0.2),percent("强牌",0.8)],1,"被跟权益 30%"),
                    bars("只剩强牌跟注","若更大的下注把所有弱牌都逼走，被跟时只能对强牌计算权益。",[percent("弱牌",0),percent("强牌",1)],1,"被跟权益 20%")]
        case "K107","K111":
            return try desk([open,reraise,call,.init("SB",.bet,"7","小盲在翻牌率先下注三分之一池。他也是翻前最后进攻者，所以这次是无位置持续下注。")])
        case "K110":
            return try desk([open,reraise,call,.init("SB",.bet,"7","小盲翻牌持续下注。"),.init("BTN",.call,"假设按钮只有两张高牌。先跟注，计划利用转牌的位置优势。"),.init("SB",.check,"转牌小盲过牌。"),.init("BTN",.bet,"14","按钮按先前计划下注，尝试拿下底池。")])
        case "K113": return try drawStreet("2d","2♦ 没有补齐当前两种听牌，原先的最高公牌仍是 Q。","空白转牌")
        case "K114": return try drawStreet("Ks","K♠ 让顺子、同花甚至同花顺都可能出现。手中的 J♠T♠ 已经组成 K 高同花顺。","危险转牌")
        case "K115": return try [
            Beat("翻牌两对","手里 98 与翻牌配成两对，此刻领先对手的 JJ。",holding("9s 8c","Kh 9c 8d","9s 8c 9c 8d","你 · 9 和 8 两对")),
            Beat("转牌公对","再发一张 K。你现在取两张 K 和两张 9，原来的 8 对不再用作第二对。",holding("9s 8c","Kh 9c 8d Ks","Kh Ks 9s 9c","你 · K 和 9 两对")),
            Beat("对手反超","对手用公牌的一对 K 加自己的 JJ。第二对 J 比你的 9 大。",holding("Jh Jd","Kh 9c 8d Ks","Kh Ks Jh Jd","对手 · K 和 J 两对"))]
        case "K120": return try drawStreet("Ah","原先翻牌最高牌是 Q。A♥ 发出后，原先的一对 Q 不再是顶对。","A 高于原翻牌")
        case "K121": return try [
            Beat("翻牌只有卡顺听牌","J♠T♠ 加上 Q 和 8，还差一张 9。此时也有三张黑桃。",holding("Js Ts","Qs 8d 3c","Js Ts Qs 8d","缺 9 成顺")),
            Beat("转牌多出一条路","转牌 2♠ 没有补顺，却让第四张黑桃出现。现在任意一张剩余黑桃也能补花。",holding("Js Ts","Qs 8d 3c 2s","Js Ts Qs 2s","新增同花听牌"))]
        case "K123","K219":
            let table = try Cards.parse("Ac Ad Ks 2h")
            let hero = try Cards.parse("Kh Qc"), opp = try Cards.parse("Ah As")
            let result = try Odds.calculate(OddsInput(hero:hero,board:table,range:[Combo(opp[0],opp[1])]))
            return [
                Beat("转牌已有两对","你持 KQ，牌面提供一对 A，手中的 K 又配成一对。",try holding("Kh Qc","Ac Ad Ks 2h","Ac Ad Ks Kh","你的牌 · 两对")),
                Beat("对手已有四条","对手亮出其余两张 A。剩余 44 种河牌都不能让你胜出或平分。",try holding("Ah As","Ac Ad Ks 2h","Ac Ad Ah As","对手 · 四条 A")),
                decision("再便宜也不能获利","原底池即使有 98 BB，面对最后 1 BB 的下注，跟注仍然会损失 1 BB。",result.equity,0.01,"权益 / 保本线","跟注 EV  −1 BB")]
        case "K124": return try [
            Beat("翻牌领先","口袋 7 在翻牌击中三条。对手 98 还在听顺。",holding("7s 7h","7c 6d 2s","7s 7h 7c","你的牌 · 三条 7")),
            Beat("转牌被反超","对手用 98 和 765 组成顺子。你仍有机会在河牌改善。",holding("9h 8c","7c 6d 2s 5h","9h 8c 7c 6d 5h","对手 · 9 高顺")),
            Beat("河牌再次反超","河牌 2♦ 让公共牌配对。你用三张 7 和两张 2 组成葫芦，反超顺子。",holding("7s 7h","7c 6d 2s 5h 2d","7s 7h 7c 2s 2d","你的牌 · 7 满 2"))]
        case "K125","K126":
            let fold = concept == "K125"
            return [chips("你先下注","转牌原池 20，先下 8，发生加注前这 8 已经在底池里。",[("原池",20),("你",8),("对手",0)],1,"当前 28 BB"),
                    chips("对手加到 24","本街已付 8，待跟金额 16。",[("原池",20),("你",8),("对手",24)],2,"24 − 8 = 16 BB"),
                    chips(fold ? "下注后弃牌" : "下注后跟注",fold ? "你选择弃牌。对手未被跟注的 16 退回，你不再追加筹码。" : "再付 16 后双方都投了 24，河牌开始时底池为 68。",[("原池",20),("你",fold ? 8:24),("对手",fold ? 8:24)],1,fold ? "你本街损失 8 BB":"20 + 24 × 2 = 68 BB")]
        case "K127": return try [
            Beat("翻牌击中暗三条","底牌一对 7，翻牌再来一张 7。你暂时隐藏牌力，随后过牌。",holding("7s 7h","Kd 7d 2c","7s 7h 7d","翻牌 · 暗三条")),
            Beat("让对手先行动","转牌出现 3♣，对手可能主动下注。慢打保留诱导机会，也给听牌免费改善的机会。",holding("7s 7h","Kd 7d 2c 3c","3c","转牌 · 两门同花听牌"))]
        case "K133","K134": return try suitBlocker()
        case "K137","K280":
            return [0.33,1,1.5].map { size in
                let bet = size == 0.33 ? 10 : 30*size
                return chips(size < 1 ? "三分之一池":size == 1 ? "满池":"超池下注","原底池固定为 30 BB。把本次下注额除以下注前的底池。",[("原池",30),("下注",bet)],1,fmt(bet)+" ÷ 30 = "+pct(bet/30))
            }
        case "K140": return try [
            Beat("河牌坚果同花","牌面没有对子，也没有组成同花顺的三张相连黑桃。你手中的 A 高同花是坚果。",holding("As Qs","Ks 8s 2s 4d 6h","As Qs Ks 8s 2s","A 高同花")),
            branches("对手小注后加到 24","对手下注 6。若你加到 24 且更弱的牌愿意跟，相比只跟注多收对手 18 BB。","加到 24",[pay("对手跟注",18),pay("对手弃牌",0)],0)]
        case "K273","K279","K278":
            let polar = concept == "K278"
            return [units("现有范围","假设坚果、中等成牌和空气各有四份。",[("坚果",4),("中等",4),("空气",4)],"共 12 份"),
                    units(polar ? "两端下注":"多档成牌一起下注",polar ? "用坚果和部分空气下注，中等成牌过牌。下注范围分成强弱两端。" : "若对手会拿更弱的牌跟注，强牌和部分中等成牌可以共用小注。",[("坚果",4),("中等",polar ? 0:3),("空气",polar ? 2:0)],polar ? "极化下注范围":"合并价值范围")]
        case "K275","K276": return try [
            Beat("一对暂时领先","你持 99，对手拿 AK。过牌可能给对手免费击中高对的机会。",holding("9s 9c","8d 5c 2h","9s 9c","翻牌 · 超对")),
            Beat("给出免费牌的分支","双方过牌，转牌 A♥。对手此时反超。",holding("As Kh","8d 5c 2h Ah","As Ah","对手 · 顶对")),
            Beat("另一条分支","若翻牌小注让 AK 弃牌，对手就无法再靠后续发牌争取这份权益。",holding("9s 9c","8d 5c 2h","9s 9c","对手弃牌 · 当街获池"))]
        default: return nil
        }
    }
}
