import PokerCore

extension Workshop {
    mutating func polarAllocation() {
        let p = amount()*4, b = p*r.pick(t ? [0.75,1.25,1.5,2] : [0.25,0.5,1])
        let base = amount(2...10), a = Int(((base+1)*b/(p+b)).rounded(.up))+r.int(1...3)
        let game = Polar(pot:p,bet:b,value:base+(v ? 1 : 0),air:Double(a))
        q.condition = "极化河牌，底池 \(bb(p))、下注 \(bb(b))。\(fmt(game.value)) 份价值牌必下且必赢，还有 \(a) 手等价空气牌。对手只跟或弃。"
        q.lines = ["过牌的空气收益为 0，被跟必输。分配各手的下注概率 0 至 1，使对手用纯抓诈牌跟弃等值。"]
        q.fields.append(Field(title:"空气下注权重",kind:.allocation,options:(1...a).map { "A\($0)" },value:game.required,tolerance:0.00501))
        q.explain("令抓诈跟注收益等于 0","让价值与诈唬组合一样多","把空气候选总数当作下注数量",[
            "若下注中诈唬权重为 X，抓诈跟注权益为 X / (\(fmt(game.value)) + X)。",
            "令它等于 B / (P + 2B) = \(pct(b/(p+2*b)))。解得 X = VB / (P + B) = \(fmt(game.required,5))。",
            "X 不超过 \(a)。每手均下 \(pct(game.optimalRate,4)) 或任意合计相同的合法分配都可以。"
        ])
    }

    mutating func polarSkills() throws {
        if id == "D203" { return polarAllocation() }
        let p = amount(5...28)*4, b = p*r.pick([0.25,0.5,0.75,1,1.25,1.5])
        let v0 = amount(3...14)
        let condition = "单挑极化河牌。价值牌必下必赢，空气牌过牌得零、被跟必输，对手只用纯抓诈牌跟或弃。"
        switch id {
        case "D201":
            for _ in 0..<100 {
                let d = cards(23), board = Array(d.prefix(5))
                let hands = (0..<9).map { i in Combo(d[5+2*i],d[6+2*i]) }
                let entries = try hands.map { (hand:$0,score:try Rank.evaluate($0.cards+board)) }.sorted { $0.score < $1.score }
                var ranks = Set<Int>()
                let unique = entries.filter { ranks.insert($0.score).inserted }
                if unique.count < 6 { continue }
                let attack = r.shuffle([unique[0],unique[2],unique[4]])
                var defense = [unique[1],unique[3]]
                if v { defense.append(unique[5]) }
                q.board = board
                q.condition = "检查极化模型的前提。攻击方每手都要与防守方所有类型摊牌。"
                q.lines = ["攻方　"+attack.map(\.hand.text).joined(separator:"　"),"守方　"+defense.map(\.hand.text).joined(separator:"　")]
                let value = attack.filter { a in defense.allSatisfy { a.score > $0.score } }
                let air = attack.filter { a in defense.allSatisfy { a.score < $0.score } }
                let mid = attack.filter { a in !value.contains { $0.hand == a.hand } && !air.contains { $0.hand == a.hand } }
                q.pick("必胜价值",attack.map(\.hand.text),value.map(\.hand.text))
                q.pick("必败空气",attack.map(\.hand.text),air.map(\.hand.text))
                q.pick("违反二分假设的中间牌",attack.map(\.hand.text),mid.map(\.hand.text))
                let catches = defense.filter { d in attack.contains { $0.score > d.score } && attack.contains { $0.score < d.score } }
                q.pick("防守方能赢最弱牌但输给最强牌的组合",defense.map(\.hand.text),catches.map(\.hand.text))
                q.explain("按每一对牌的胜负关系分组","只按牌型名称设定价值和空气","有一手能赢就能作为必胜牌",attack.map { a in
                    a.hand.text+" 依次对守方 "+defense.map { a.score > $0.score ? "胜" : "负" }.joined(separator:"、")+"。"
                }+["中间牌有时赢有时输，必须单独建模。"])
                return
            }
            throw LabError("未构成三类不同强度的进攻牌")
        case "D202","D204":
            let size = b+(v ? p/4 : 0)
            q.condition = condition+"底池 \(bb(p))，下注 \(bb(size))。"
            if id == "D202" {
                let share = size/(p+2*size)
                q.percent("使抓诈跟弃等值的下注中诈唬占比",share)
                q.number("每份价值权重搭配的诈唬权重",size/(p+size),"份")
                q.explain("让抓诈牌的跟注 EV 为零，分母是全部下注","用空气候选总量当分母","抓诈比例就是必需防守频率",[
                    "设下注中诈唬占比 q。跟注期望 q(P+2B)−B = 0，故 q = \(pct(share,5))。",
                    "诈唬与价值比 q/(1−q) = B/(P+B) = \(fmt(size/(p+size),5))。"
                ])
            } else {
                let call = p/(p+size)
                q.slider("让空气牌下注与放弃等值的跟注率",100*call,100)
                q.percent("对应弃牌率",1-call)
                q.explain("用空气下注的两条收益分支求交点","让抓诈牌获利为零可直接求自身跟注率","任何多人底池都使用同一个防守公式",[
                    "设跟注率 c，空气下注 EV = (1−c)P−cB。",
                    "令其为零，c = P/(P+B) = \(pct(call,5))。此式只适用于给定行动结构。"
                ])
            }
        case "D205":
            let air = amount(7...16), cap = v ? air/4 : air
            let model = Polar(pot:p,bet:b,value:v0,air:air)
            let x = min(model.required,cap), total = v0+air
            let actual = rate(1...19)*cap
            func guarantee(_ a: Double) -> Double { min((v0+a)*p,v0*(p+b)-a*b)/total }
            q.condition = condition+"底池 \(bb(p))，下注 \(bb(b))。\(fmt(v0)) 份价值、\(fmt(air)) 份空气，其中至多 \(fmt(cap)) 份可下注。所有类型等权。"
            q.lines = ["候选方案下注 \(fmt(actual,4)) 份空气。收益按发牌前全部 \(fmt(total)) 份计。"]
            q.slider("最大化收益下限的诈唬权重",x,cap,"份")
            q.number("最优保证收益",guarantee(x)); q.number("候选方案相对最优的损失",guarantee(x)-guarantee(actual))
            q.explain("取全弃、全跟两条收益线的较低值，再在可行区间最大化","只比较全跟分支","被限制的候选不进入发牌前分母",[
                "全弃为 (V+X)P/(V+A)，全跟为 [V(P+B)−XB]/(V+A)。",
                "交点 X = \(fmt(model.required,5))，与上限 \(fmt(cap)) 取较小值。最优保证 \(bb(guarantee(x)))，候选保证 \(bb(guarantee(actual)))。"
            ])
        case "D206":
            let original = v0*b/(p+b)
            let air = original*r.pick([0.5,1,1.6]), value = v0-(v ? 1 : 0)
            let model = Polar(pot:p,bet:b,value:value,air:air)
            let delta = air-model.required
            let labels = ["候选充足，有内部混合","恰好贴边，跟注率可不唯一","候选不足，防守方全弃"]
            q.condition = condition+"底池 \(bb(p))，下注 \(bb(b))。价值权重 \(fmt(value))，可诈唬权重 \(fmt(air,8))（按展示精度允许 0.000001 的比较误差）。"
            q.frames = [Frame("可行域","可分配权重在 0 与可用上限之间。"),Frame("检验偏离","先让防守者无差异，再检验进攻者的最佳回应。")]
            q.number("令抓诈等值所需的空气权重",model.required,"份")
            q.choose("均衡边界",labels,labels[abs(delta) < 1e-8 ? 1 : delta > 0 ? 0 : 2])
            q.explain("先比较所需权重和供给，再检验双方最佳回应","候选不足时仍要求保持相同的混合跟注率","任何时候都令双方各半随机",[
                "目标 VB/(P+B) = \(fmt(model.required,6))。可用 \(fmt(air,6))。",
                abs(delta)<1e-8 ? "全部空气下注时防守者等值。防守跟注率在 0 至 \(pct(p/(p+b))) 都可使全下空气为最佳回应。" : delta > 0 ? "空气可部分下注，跟注率 \(pct(model.callRate)) 使空气无差异。" : "全部空气下注仍不足，抓诈跟注为负。全弃时全部空气都应下注。"
            ])
        case "D207":
            let original = amount(1...Int(p-1))
            let passive = v ? 0.0 : original
            let called = t ? r.pick([p,0.5*p,0.25*p]) : -b
            let rate = (p-passive)/(p-called)
            let possible = rate.isFinite && rate >= 0 && rate <= 1
            q.condition = "改写极化模型。底池 \(bb(p))，下注 \(bb(b)) 获弃得原池，被跟时净额为 \(bb(called))，过牌净额为 \(bb(passive))。无加注。"
            q.choose("是否存在等值跟注率",["存在","不存在"],possible ? "存在" : "不存在")
            if possible { q.slider("等值跟注率",rate*100,100) }
            else { q.choose("进攻者应选",["总下注","总过牌"],passive > p ? "总过牌" : "总下注") }
            q.explain("把下注收益与过牌收益相等，并检查两端点","即使过牌有价值也使用零收益公式","超过 100% 的频率可以直接采用",[
                "设跟注率 c，解 (1−c)×\(fmt(p)) + c×\(fmt(called)) = \(fmt(passive))。",
                possible ? "可行解为 \(pct(rate,5))。" : "两个端点下注的收益都高于过牌，无法在合法区间内配平。"
            ])
        case "D208":
            let fold = rate(), riverPot = p+2*b, riverBet = riverPot*r.pick([0.5,1,1.25])
            let chance = rate(), f1 = rate(1...14)+(v ? 0.2 : 0), f2 = rate()
            let first = MathModel.bluff(riverPot,riverBet,1-f1), other = MathModel.bluff(riverPot,riverBet,1-f2)
            let double = fold*p+(1-fold)*(chance*first+(1-chance)*other-b)
            let stop = MathModel.bluff(p,b,fold)
            q.condition = "纯诈唬，转河被跟摊牌均必输。只比较始终双枪和转牌被跟就放弃。"
            q.frames = [Frame("转牌","底池 \(bb(p))，下注 \(bb(b))，对手以 \(pct(fold)) 弃牌。"),
                        Frame("被跟后的河牌","河牌分甲 \(pct(chance))、乙 \(pct(1-chance)) 两类。两类都下 \(bb(riverBet))，对手跟注率分别为 \(pct(f1))、\(pct(f2))。")]
            q.number("双枪的转牌起点 EV",double); q.number("被跟就放弃 EV",stop)
            q.action("比较计划",["始终双枪","被跟就停"],[double,stop],model:"两街纯诈唬")
            q.explain("先算河牌条件收益，再返回转牌扣一次转牌成本","把转牌投入和河牌投入在每街都扣一次","转牌被跟后仍用转牌原池给河牌计价",[
                "河牌底池 \(bb(riverPot))，两类河牌的净额 \(signed(first))、\(signed(other))。",
                "双枪 EV = \(pct(fold))×\(fmt(p)) + \(pct(1-fold))×[河牌加权 EV − \(fmt(b))] = \(signed(double))。放弃路线为 \(signed(stop))。"
            ])
        default: throw LabError(id)
        }
    }
}
