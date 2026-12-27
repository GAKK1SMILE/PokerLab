import PokerCore

extension DemoSource {
    /// One deal per hand category. The final five are evaluated by PokerCore.
    func handConcept() throws -> [Beat]? {
        let entries: [String:(String,String,String)] = [
            "K001":("As 8h","Ad 8c 3h 5d Kc","两对之外，K 是最大的第五张。"),
            "K002":("As Jh","Kd 9c 5h 7d 2c","没有成对、顺子或同花，保留最大的五张。"),
            "K003":("As Kh","Ad 9c 4h 7d 2c","两张 A 配上 K、9、7 三张踢脚。"),
            "K004":("As 8h","Ad 8c 4h 7d Qc","两对先比大对，再比小对，最后比较踢脚 Q。"),
            "K005":("8s 8h","8d Jc 2h 5s Ac","三张 8 以外，选 A 和 J。"),
            "K006":("As 4h","2d 3c 9h 5s Kc","A 可以在这里当作 1。这条顺子的最大点数是 5。"),
            "K007":("As 4s","Ts 7d 9s 5s Kc","五张同花色组成同花，依次比较它们的点数。"),
            "K008":("Ks Kh","Kd 8c 8h 2s 8d","两组三条同时出现，保留较大的三条 K 和一对 8。"),
            "K009":("Ts Th","Td 8c 2h Tc Ac","四张 T 之后只留一张 A 作踢脚。"),
            "K010":("9s 8s","Ts 2c 6s 7s Qd","同一花色内 6 到 T 连续，构成 T 高同花顺。"),
            "K011":("As Kh","Ad 8c 8h 3s 2c","公共牌两张 8。你用 K 为两对补上最后一张。"),
            "K094":("8s 8h","8d Jc 2h","手中一对 8，翻牌再来一张 8，构成暗三条。"),
            "K095":("8s Kh","8d 8c 2h","公牌有一对 8，手里一张 8 组成公对三条。"),
            "K265":("4s 3c","Ah Kh Qh Jh Th","公牌已经是最大同花顺，所有到达摊牌的人平分。")
        ]
        if let e = entries[concept] { return try best(e.0,e.1,e.2) }
        let openings: [String:(String,String,String)] = [
            "K048":("Js Ts","同花连张","点数相邻，两个花色符号也相同。"),
            "K049":("Jh Ts","非同花","点数仍相邻，但这次花色不同，共 12 种组合。"),
            "K270":("8d 8s","口袋对子","两张 8 从四种花色里选两种，共 6 种配法。"),
            "K271":("Jh 9h","同花隔张","J 和 9 中间隔着 T，且两张都是红桃。")
        ]
        if let e = openings[concept] {
            let pair = try Cards.parse(e.0)
            let name = Cards.handClass(pair[0],pair[1])
            return [Beat("观察点数和花色",e.2,try holding(e.0,"","",name)),
                    Beat(e.1,"把 \(name) 展开，可以逐一检查所有花色配法。",
                         .combos(hands:Cards.combos(name),blocked:[],focus:name))]
        }
        switch concept {
        case "K012","K013": return try unknowns()
        case "K014","K015": return try union()
        case "K240": return try draw("8s 7c","6h 5d Kc","两头顺听牌","4 和 9 都能补出五连张。")
        case "K241": return try draw("8s 7c","5h 4d Kc","卡顺听牌","只有中间的 6 能补上缺口。")
        case "K087": return try pairType("Ks Qh","Kd 8c 3s","Ks Kd","顶对")
        case "K088": return try pairType("As Ah","Kd 8c 3s","As Ah","超对")
        case "K268": return try pairType("8s Ah","Kd 8c 3s","8s 8c","中对")
        case "K269": return try pairType("3c Ah","Kd 8c 3s","3c 3s","底对")
        case "K267": return try pairType("As Qh","Td 8c 3s","As Qh","两张高牌")
        case "K272": return [
            Beat("两边都拿到 A","A9 和 AK 都能击中 A，踢脚不同。",try holding("As 9h","Ad 7c 2d","As Ad","A9 · 顶对")),
            Beat("更高的踢脚","换到对手的视角，K 踢脚压过 9。双方都只成一对时，9 处于下风。",try holding("Ah Ks","Ad 7c 2d","Ks","AK · K 踢脚"))]
        case "K266":
            let h = "Ah 7h", b = "Kh 8h 2c"
            let cards = try Rank.outs(Cards.parse(h+" "+b)).flush.sorted()
            return [
                Beat("四张红桃","手里两张加公牌两张，下一张红桃能完成同花。",try holding(h,b,"Ah 7h Kh 8h","还差一张红桃")),
                Beat("逐张数补牌","一门花色共 13 张，减去已知 4 张，还剩 9 张红桃。",.outs(straight:[],flush:cards,phase:0)),
                Beat("转牌命中","T♥ 到来，A♥ 领衔五张红桃。",try holding(h,b+" Th","Ah 7h Kh 8h Th","A 高同花"))]
        case "K262": return Array(try runout().prefix(2))
        case "K263": return Array(try runout().prefix(3))
        case "K264","K144": return try runout()
        default: return nil
        }
    }
    func best(_ hero:String,_ board:String,_ detail:String) throws -> [Beat] {
        let hand = try Cards.parse(hero), community = try Cards.parse(board)
        let cards = hand+community, best = try Rank.bestFive(cards)[0]
        let name = Cards.categories[try Rank.evaluate(cards)/1_000_000]
        let total = Cards.choose(cards.count,5)
        return [
            Beat("先看底牌","你有两张底牌。摊牌时可以用零张、一张或两张。",try holding(hero,"","","你的底牌")),
            Beat("加入公共牌","当前共 \(cards.count) 张牌，有 \(total) 种五张选法。",try holding(hero,board,"","底牌与公共牌")),
            Beat(name,detail,.cards(.init(hand,community,best,"最佳五张  /  "+name)))
        ]
    }
    func pairType(_ h:String,_ b:String,_ key:String,_ title:String) throws -> [Beat] {
        [Beat("先看牌面","翻牌最高点数决定了对子之间的相对位置。",try holding(h,b,"","手牌 + 翻牌")),
         Beat(title,"对照高亮的牌，再看它们和公共牌最高点数的关系。",try holding(h,b,key,title))]
    }
    func runout() throws -> [Beat] {
        [Beat("翻前","只有两张自己的底牌。",try holding("9h 8h","","","2 张底牌")),
         Beat("翻牌","一次发出三张公牌，出现两头顺听牌。",try holding("9h 8h","7s 6c Qd","7s 6c Qd","3 张公共牌")),
         Beat("转牌","第四张公牌 T 补成顺子。",try holding("9h 8h","7s 6c Qd Ts","Ts","4 张公共牌")),
         Beat("河牌","最后一张公牌发出。亮起的五张组成 T 高顺。",try holding("9h 8h","7s 6c Qd Ts 2d","9h 8h 7s 6c Ts","5 张公共牌"))]
    }
    func unknowns() throws -> [Beat] {
        [Beat("只看手牌","整副 52 张，扣掉两张可见底牌。",try holding("As 9d","","","52 − 2 = 50 张未知")),
         Beat("翻牌发出","再移除三张公共牌。未亮出的对手牌也属于未知集合。",try holding("As 9d","8s 7h 2d","8s 7h 2d","50 − 3 = 47 张未知")),
         Beat("额外两张明牌","假设对手此时亮出 K♣ 和 Q♣，从可用集合中再扣两张。",try holding("As 9d","8s 7h 2d Kc Qc","Kc Qc","47 − 2 = 45 张未知"))]
    }
    func draw(_ h:String,_ b:String,_ name:String,_ note:String) throws -> [Beat] {
        let visible = try Cards.parse(h+" "+b), out = try Rank.outs(visible)
        return [Beat(name,"比对已有的点数，找出能连成五张的缺口。",try holding(h,b,"",name)),
                Beat("逐张展开",note,.outs(straight:out.straight.sorted(),flush:[],phase:0))]
    }
    func union() throws -> [Beat] {
        let h = "8s 7s", b = "6s 5s Kd"
        let outs = try Rank.outs(Cards.parse(h+" "+b))
        let s = outs.straight.sorted(), f = outs.flush.sorted()
        let common = outs.straight.intersection(outs.flush).count
        let total = outs.straight.union(outs.flush).count
        return [
            Beat("两种听牌","手里有黑桃 8 和 7，牌面上有黑桃 6 和 5。还差一张成顺或成花。",try holding(h,b,"8s 7s 6s 5s","组合听牌")),
            Beat("先数顺子","任意花色的 4 或 9 都能完成顺子，共 \(s.count) 张。",.outs(straight:s,flush:f,phase:0)),
            Beat("再数同花","还有 \(f.count) 张黑桃。注意两行中同时出现的 4♠ 和 9♠。",.outs(straight:s,flush:f,phase:1)),
            Beat("重叠只算一次","移除 \(common) 张重复项，共 \(total) 张补牌。下一张命中率为 \(pct(Double(total)/47))。",.outs(straight:s,flush:f,phase:2))]
    }
}
