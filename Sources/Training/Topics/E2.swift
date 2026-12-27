import PokerCore

extension Workshop {
    mutating func exploitFlop() throws {
        let size = amount(4...9)/2
        switch id {
        case "E201","E202","E203":
            let p = id == "E203" ? 1.5+size : 1.5
            let risk = id == "E201" ? size : id == "E202" ? size-0.5 : size*3+amount(0...4)
            let floor = risk/(risk+p)
            let near = max(0.04,min(0.94,(floor*100).rounded()/100+Double(r.int(-13...13))/100))
            let first = id == "E201" ? rate(12...19) : 1
            let last = change(near,by:0.16)
            let fold = first*last, ev = MathModel.bluff(p,risk,fold)
            q.condition = "盲注 0.5/1，无前注。题设对手响应固定，所有反击都使你立即放弃。比较直接弃牌的增量收益。"
            if id == "E201" {
                q.frames = [Frame("按钮位","全弃到你，计划开到 \(bb(size))。"),Frame("两盲响应","SB 弃牌率 \(pct(first))。给定 SB 已弃，BB 防守率 \(pct(1-last))。")]
                q.percent("两家全弃的联合概率",fold)
            } else if id == "E202" {
                q.lines = ["全弃到你（SB），开到 \(bb(size))。BB 以 \(pct(last)) 弃牌，否则反加。"]
                q.number("新增风险",risk)
            } else {
                q.lines = ["CO 开到 \(bb(size))，你在 BTN 考虑反加到 \(bb(risk))。双盲必弃。CO 面对反加弃 \(pct(last))，否则 4-bet。"]
            }
            q.percent("保本所需的总弃牌率",floor)
            q.number("进取行动 EV",ev)
            q.action("仅比较本题两项",["进取","弃牌"],[ev,0],model:"遇抵抗放弃")
            q.explain("保留死钱，只以新增投入计风险，联合概率按条件相乘","把多个对手的弃牌概率相加","从起始筹码重新扣一次已付盲注",[
                "可赢原池 \(bb(p))，新增风险 \(bb(risk))，保本率为 \(pct(floor,5))。",
                "总弃牌率 \(pct(fold,5))。收益 = \(pct(fold,4)) × \(fmt(p)) − \(pct(1-fold,4)) × \(fmt(risk)) = \(signed(ev))。"
            ])
        case "E204":
            let f = rate(1...10)+(v ? 0.25 : 0)
            let names = candidates(t ? 7 : 5,upper:42)
            let outcomes = names.map { _ in amount(1...30)/10 }
            let values = outcomes.map { (1-f)*$0-f*size }
            q.condition = "CO 开到 \(bb(size))，你在 BTN，任一盲位挤压的合计概率 \(pct(f))。跟注后遭挤压必弃。各分支净额已计入跟注成本。"
            q.columns = ["起手牌","未挤压净额","被挤压净额"]
            q.rows = names.indices.map { [names[$0],bb(outcomes[$0]),bb(-size)] }
            q.pick("只选跟注严格优于弃牌的格子",names,names.indices.filter { values[$0] > 1e-9 }.map { names[$0] },kind:.matrix)
            q.explain("按两支概率直接加权净额，不能再扣跟注成本","跟注额应在末尾再减一次","未被挤压时盈利就可以无条件跟入",
                      ["EV = (1−挤压率) × 未挤压净额 − 挤压率 × 已付跟注。"]+names.indices.map { names[$0]+"　"+signed(values[$0]) })
        case "E205":
            q.board = cards(3)
            let p = 4*amount(2...11), small = p/4, large = p*0.75
            let sf = rate(1...15), lf = rate(1...15)+(v ? 0.2 : 0)
            let a = MathModel.bluff(p,small,sf), b = MathModel.bluff(p,large,lf)
            q.condition = "翻牌池 \(bb(p))，被跟后必输且无后续加注。放弃 EV 为零。小注 \(bb(small)) 对手弃 \(pct(sf))，大注 \(bb(large)) 对手弃 \(pct(lf))。"
            q.number("小注净收益",a); q.number("大注净收益",b)
            q.action("哪种行动收益最高",["小注","大注","放弃"],[a,b,0],model:"翻牌纯诈唬")
            q.explain("每个尺寸都要使用它自己的弃牌率与风险","用弃牌率最高的尺度","纯诈唬一定比放弃差",[
                "小注 \(pct(sf)) × \(fmt(p)) − \(pct(1-sf)) × \(fmt(small)) = \(signed(a))。",
                "大注 \(pct(lf)) × \(fmt(p)) − \(pct(1-lf)) × \(fmt(large)) = \(signed(b))。另与 0 比较。"
            ])
        case "E206":
            let d = unpaired(4), board = Array(d.prefix(3)), high = board.max(by:{ $0%13 < $1%13 })!
            q.board = board; q.hero = [(high+13)%52,d[3]]
            let range = weightRange(t ? 6 : 4,excluding:q.board+q.hero)
            let p = amount(4...13)*3, small = p/3, big = p
            let ratesS = range.map { _ in rate(10...20) }, ratesB = range.map { _ in rate(4...16) }
            let equities = try range.map { try Odds.calculate(.init(hero:q.hero,board:board,range:[$0])).equity }
            let largeRates = range.indices.map { v && equities[$0] >= min(0.5,equities.max()!) ? ratesB[$0]*0.25 : ratesB[$0] }
            let a = try ResponseTree(pot:p,size:small,equity:equities,weights:range.map(\.weight),calls:ratesS)
            let z = try ResponseTree(pot:p,size:big,equity:equities,weights:range.map(\.weight),calls:largeRates)
            q.condition = "翻牌顶对，底池 \(bb(p))。小注 \(bb(small))，大注 \(bb(big))，对手只跟弃，后续均过牌。表中是逐组合枚举的权益。"
            q.columns = ["组合","权重","跟小注","跟大注","你权益"]
            q.rows = range.indices.map { [range[$0].text,fmt(range[$0].weight),pct(ratesS[$0]),pct(largeRates[$0]),pct(equities[$0],6)] }
            q.number("大注收益",z.bet)
            q.action("哪条线收益最高",["过牌","小注","大注"],[a.check,a.bet,z.bet],model:"翻牌终局跟弃树")
            q.explain("各档分别按实际跟注组合权重计算被跟权益","顶对要永远取最大尺寸","不同尺度可以沿用同一被跟权益",["小注"]+treeSteps(a)+["大注"]+treeSteps(z))
        case "E207":
            let p = amount(6...30), a = rate(1...20), second = rate(1...20), bet = amount(3...26)
            let b = v ? 0 : second
            let ev = MathModel.bluff(p,bet,a*b)
            q.condition = "三人翻牌纯诈唬。两家独立响应，任何一家继续就放弃，净输本次下注。"
            q.frames = [Frame("翻牌","底池 \(bb(p))，你先下注 \(bb(bet))。",cards(3))]
            q.lines = ["甲弃牌率 \(pct(a))，乙弃牌率 \(pct(b))。"]
            q.percent("两家都弃",a*b); q.number("纯诈唬 EV",ev)
            q.explain("只有两家全弃才获池，独立时相乘","赢到任一对手弃牌就算赢池","两家分别弃牌的概率直接相加",[
                "联合概率 = \(pct(a)) × \(pct(b)) = \(pct(a*b))。",
                "EV = \(pct(a*b)) × \(fmt(p)) − \(pct(1-a*b)) × \(fmt(bet)) = \(signed(ev))。"
            ])
        case "E208":
            let s = r.shuffle([0,1,2,3]), ranks = r.shuffle([0,2,4,7,10])
            q.hero = [ranks[0]+13*s[0],ranks[1]+13*s[0]]
            q.board = [ranks[2]+13*s[0],ranks[3]+13*s[1],ranks[4]+13*s[2]]
            let p = 2*amount(), b = p/2, fold = rate(2...9), raise = rate(1...4)+(v ? 0.15 : 0)
            let call = 1-fold-raise, e = rate(1...10), raw = rate(1...12)
            let tree = try ResponseTree(pot:p,size:b,equity:[e],weights:[1],calls:[call],raises:[raise])
            q.condition = "翻牌后门听牌。底池 \(bb(p))，对手过牌。你可以过牌到底（权益 \(pct(raw))），或下注 \(bb(b))。遇加注你弃牌。"
            q.columns = ["对手","概率","你的分支净收益"]
            q.rows = [["弃牌",pct(fold),bb(p)],["跟注",pct(call),bb(Price(pot:p,bet:b,equity:e).ev)],["加注",pct(raise),bb(-b)]]
            q.number("三支合计下注 EV",tree.bet)
            q.action("你的行动",["下注","过牌"],[tree.bet,p*raw],model:"翻牌反加模型")
            q.explain("分支净额已含下注成本，直接乘概率求和","被加注弃牌的成本是两份下注","过牌后未成牌的价值总是零",[
                "弃牌、跟注、加注贡献分别为 \(signed(tree.foldContribution))、\(signed(tree.callContribution))、\(signed(tree.raiseContribution))。",
                "下注 \(signed(tree.bet))，过牌保留 \(bb(p*raw))。"
            ])
        default: throw LabError(id)
        }
    }
}
