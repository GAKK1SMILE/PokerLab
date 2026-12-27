import PokerCore

extension Workshop {
    mutating func reportSkills() throws {
        let source = "PokerLab 本地教学报告 v1.0 · 仅供本模型读表"
        switch id {
        case "D301":
            let board = cards(4)
            q.board = Array(board.prefix(3))
            let stack = r.pick([60.0,75,100,125]), o = amount(4...7)/2
            let actual = o+(v ? 0.5 : 0)
            let node = "BTN 开到 \(bb(actual))，BB 跟，SB 与前位弃牌。BB 翻牌过牌。"
            q.condition = "\(source)。目标为六人桌 0.5/1，无前注、无抽水，有效 \(bb(stack))，\(node)范围 A 对 B，下注树仅 33% 与 75%。"
            let labels = ["甲","乙","丙","丁","戊"]
            let changes = r.shuffle([t ? 5 : 0,1,2,3,4])
            var matches = [String]()
            q.columns = ["报告","开池 BB","与目标的其他差异"]
            let differences = ["无","第三张改为 "+Cards.label(board[3]),"抽水改为 5%","有效改为 "+bb(stack-10),"范围改为 A 对 C","下注树缺少 75%"]
            for i in labels.indices {
                let k = changes[i]
                if k == 0 && o == actual { matches.append(labels[i]) }
                q.rows.append([labels[i],fmt(o),differences[k]])
            }
            q.pick("精准匹配全部元数据的报告",labels,matches)
            q.explain("逐项核对树、历史、范围、牌面与筹码","只要街道位置相同就能直接套用","小幅尺度差异不会改变节点",[
                "先核对开池 \(bb(actual))，再排除差异列中的非同一节点。",matches.isEmpty ? "没有完全匹配项，不能移用报告。" : "仅 \(matches.joined()) 匹配。"
            ])
        case "D302":
            let name = r.pick(Cards.grid.filter { $0.hasSuffix("s") || $0.count == 2 })
            let pool = Cards.combos(name)
            let blocker = r.pick(pool).a
            let weights = pool.map { _ in amount(1...6) }, raise = pool.map { _ in rate(0...15) }
            let call = pool.map { _ in t ? rate(0...5) : 0 }
            q.dead = v ? [blocker] : []
            let legal = pool.indices.filter { !pool[$0].conflicts(q.dead) }
            let sum = legal.reduce(0.0) { $0+weights[$1] }
            let ratio = legal.reduce(0.0) { $0+weights[$1]*raise[$1] }/sum
            q.condition = "\(source)。BTN 面对 CO 开到 2.5 BB，100 BB，无抽水。只考虑 \(name) 内部的合法组合。再加到 8 BB。"
            q.columns = ["手牌","到达","再加","跟注","弃牌"]
            q.rows = pool.indices.map { i in [pool[i].text,fmt(weights[i]),pct(raise[i]),pct(call[i]),pct(1-raise[i]-call[i])] }
            q.pick("保留合法组合",pool.map(\.text),legal.map { pool[$0].text })
            q.slider("重建这一格的再加注频率",ratio*100,100)
            q.explain("按合法到达权重汇总每个组合的行动频率","格内组合一律等权","频率条宽度等于 EV 损失",[
                "剔除冲突后，分母为 \(fmt(sum))。再加注权重 \(fmt(sum*ratio,5))。",
                "行动条再加注段占 \(pct(ratio,5))。没有行动收益列，不能据此推断损失。"
            ])
        case "D303":
            let p = amount()*2, b = amount(), f = rate(), check = t ? p*rate() : 0
            let ev = MathModel.bluff(p,b,f)
            let values = [check,ev], best = values.max()!, omit = values.firstIndex(of:best)!
            let selected = r.index(2), names = ["过牌","下注"]
            q.condition = "\(source)。单挑河牌底池 \(bb(p))，可过牌或下 \(bb(b))，已选\(names[selected])。不提供对手响应。仅依据报告核对该行为损失。"
            q.columns = ["行动","推荐频率","净 EV"]
            let rate = self.rate()
            q.rows = values.indices.map { i in [names[i],pct(i == 0 ? rate : 1-rate),v && i == omit ? "缺失" : bb(values[i])] }
            q.choose("是否可以计算损失",["可以","信息不足"],v ? "信息不足" : "可以")
            if !v { q.number("相对最佳行动的净损失",best-values[selected]) }
            q.explain("需要同一节点所有合法行动的 EV","最常见动作的 EV 一定最高","缺失的 EV 按零计",[
                v ? "有一行动价值缺失，无法确认最大值或所选行动的价值。" : "最佳 \(bb(best)) 减所选 \(bb(values[selected]))，损失 \(bb(best-values[selected]))。",
                "频率列只说明如何分配行动，不能代替行动收益。"
            ])
        case "D304":
            let group = r.pick(["彩虹","两同花"])
            q.condition = "\(source)。BTN 单加注池，BB 过牌。求\(group)翻牌的总体下注频率，剔除其他结构。"
            q.columns = ["翻牌","联合到达权重","下注率"]
            let empty = t && r.index(3) == 0
            var total = 0.0, bet = 0.0
            for i in 0..<6 {
                let ranks = r.sample(Array(0..<13),3), s = r.shuffle([0,1,2,3])
                let board = [ranks[0]+13*s[0],ranks[1]+13*s[1],ranks[2]+13*s[i%2 == 0 ? 2 : 1]]
                let included = (i%2 == 0) == (group == "彩虹")
                let weight = amount(1...10)
                let w = (empty && included ? 0 : weight)+(v && included && i < 2 ? 3 : 0)
                let f = rate()
                q.rows.append([Cards.show(board),fmt(w),pct(f)])
                if included { total += w; bet += w*f }
            }
            q.number("本组总到达权重",total,"份")
            if total > 0 { q.percent("加权下注率",bet/total) }
            else { q.choose("聚合结果",["0%","无定义"],"无定义") }
            q.explain("只把匹配组的到达权重乘行动率后加总","各板面的百分数直接求平均","零到达代表下注率为零",[
                "目标组到达合计 \(fmt(total))。加权下注合计 \(fmt(bet))。",
                total == 0 ? "没有可达样本，比例无定义。" : "两者相除为 \(pct(bet/total,5))。"
            ])
        case "D305":
            let sizes = [0.2,0.25,0.33,0.5,0.66,0.75,1,1.25,1.5]
            let chosen = r.pick(sizes), others = r.sample(sizes.filter { $0 != chosen },4)
            let use = rate(2...16)
            q.condition = "\(source)。河牌底池 \(bb(amount(6...40)))，后手 100 BB。查找 \(pct(chosen)) 底池下注的频率。表内只列已建模下注动作，余量过牌。"
            q.columns = ["树","其他已建模动作","目标尺度"]
            let labels = ["甲","乙","丙","丁"], values: [Double?] = [v ? 0.0 : nil,0,use,nil]
            let order = r.shuffle(Array(labels.indices))
            var active = [String](), zero = [String](), missing = [String]()
            for i in labels.indices {
                let x = values[order[i]]
                q.rows.append([labels[i],pct(others[i])+" 下注率 10%",x.map { pct(chosen)+" 下注率 "+pct($0) } ?? "未列出"])
                if x == nil { missing.append(labels[i]) }
                else if x == 0 { zero.append(labels[i]) } else { active.append(labels[i]) }
            }
            q.pick("已建模且实际使用",labels,active); q.pick("已建模但零频率",labels,zero)
            q.pick("树内没有这个动作",labels,missing)
            q.explain("先看可行动作集合，再看频率列","没建模的动作频率就是 0%","相邻尺寸可以直接替代目标",[
                "可查询目标尺度的是 "+(active+zero).joined(separator:"、")+"。","其余树不含目标节点。即使最近的尺度仅差几个百分点，也不提供目标动作的 EV。"
            ])
        case "D306":
            let game = try crossingGame(), x = game.optimum.x, y = game.minimizer
            let dx = t ? max(0.0,x-0.07) : x, dy = t ? min(1.0,y+0.03) : y
            let result = game.deviations(dx,dy)
            let factor = v ? amount(2...8) : 1.0
            let unit = v ? "BB" : "池"
            matrix(game,"零和教学矩阵，单位为\(unit)。行方取上 \(pct(dx,8))，列方取左 \(pct(dy,8))。只算各方单独变化，报告两项之和。",scale:factor)
            q.number("行方偏离增益",result.row*factor,unit)
            q.number("列方偏离增益",result.column*factor,unit)
            q.number("增益之和",factor*(result.row+result.column),unit)
            q.explain("行方取最大行值减当前值，列方取当前值减最小列值","把两方同时优化后的收益相减","将增益之和直接称作每方平均损失",[
                "当前行方收益 \(fmt(result.ev*factor,6)) \(unit)。固定列策略时，最优纯行可增加 \(fmt(result.row*factor,5)) \(unit)。",
                "固定行策略时列方可增加 \(fmt(result.column*factor,5)) \(unit)。两者直接相加，不除以二。"
            ])
        case "D307": try simplifyTree()
        case "D308":
            let p = amount(5...32)*2, b = amount(3...30)
            let g = Polar(pot:p,bet:b,value:amount(2...7),air:10)
            let locked = rate()
            let call = v ? g.callRate : locked
            let ev = MathModel.bluff(p,b,1-call)
            q.condition = "极化小树。价值权重 \(fmt(g.value)) 必下必赢，10 份空气过牌零收益、被跟必输。底池 \(bb(p))，唯一下注 \(bb(b))。"
            q.frames = [Frame("基准","先求使空气牌无差异的防守跟注率。"),Frame("受限节点",v ? "取消锁定，防守方恢复均衡。求空气牌的条件最佳回应，等值任选。" : "只锁定防守者跟注率为 \(pct(locked))，保留其他规则，重算空气牌最佳回应。")]
            q.percent("原均衡跟注率",g.callRate)
            q.number("当前空气牌下注收益",ev)
            q.action("空气牌条件最佳回应",["下注","过牌"],[ev,0],model:"河牌纯诈唬")
            q.explain("只在受限节点代入新概率，其他规则保持","锁定一次就变成新的无约束均衡","对手固定后双方仍必须维持原频率",[
                "均衡跟注 P/(P+B) = \(pct(g.callRate,5))。所需诈唬 \(fmt(g.required,4)) 份，可行。",
                "当前跟注率 \(pct(call,5))，诈唬期望 (1−c)P−cB = \(signed(ev))。比较过牌的 0。"
            ])
        default: throw LabError(id)
        }
    }

    mutating func simplifyTree() throws {
        let p = amount(5...26)*2, small = p/2, big = p
        let value = amount(3...9), air = amount(3...10)
        let valueSmall = rate(2...15), airSmall = rate(2...15)
        let callS = rate(), callB = rate()
        let all = value+air
        func aggregate(_ sv: Double,_ sa: Double,_ c1: Double,_ c2: Double) -> Double {
            let left = value*sv*(p+c1*small)+air*sa*MathModel.bluff(p,small,1-c1)
            let right = value*(1-sv)*(p+c2*big)+air*(1-sa)*MathModel.bluff(p,big,1-c2)
            return (left+right)/all
        }
        let target = t ? 0.0 : 1.0
        func pay(_ sv: Double,_ sa: Double) -> Double {
            if !v { return aggregate(sv,sa,callS,callB) }
            return [aggregate(sv,sa,0,0),aggregate(sv,sa,0,1),aggregate(sv,sa,1,0),aggregate(sv,sa,1,1)].min()!
        }
        let before = pay(valueSmall,airSmall), after = pay(target,target)
        q.condition = "河牌小树，原池 \(bb(p))，价值 \(fmt(value)) 份必胜、空气 \(fmt(air)) 份被跟必败。原策略都下注，小注 \(bb(small))，大注 \(bb(big))。"
        q.lines = ["价值牌小注 \(pct(valueSmall))，空气牌小注 \(pct(airSmall))，余量大注。简化为一律\(t ? "大注" : "小注")。",
                   v ? "对手分别对两种策略作最佳回应，可根据下注大小选择全跟或全弃，看不到具体牌型。" : "对手固定面对小注跟 \(pct(callS))、大注跟 \(pct(callB))。"]
        q.number("原策略平均收益",before); q.number("简化策略平均收益",after); q.number("简化代价（原减新，可为负）",before-after)
        q.explain("先对组合和尺度联合加权，再按指定对手比较","各尺度和各手牌类别直接等权","固定响应损失总等于被最佳回应时的损失",[
            "对每个尺寸，下注价值牌净得 P + cB，空气牌净得 (1−c)P−cB。",
            v ? "枚举两尺寸跟弃的四种策略，分别取进攻方最小值。" : "代入固定的两档跟注率，再除以 \(fmt(all)) 份。",
            "原 \(signed(before))，新 \(signed(after))，差 \(signed(before-after))。"
        ])
    }
}
