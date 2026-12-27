import Foundation
import PokerCore

extension DemoSource {
    func games() throws -> [Beat] {
        switch level {
        case "D101":
            return [Beat("世界一","你只能看见对手的牌背和公共下注，不能按真实底牌选择。",try holding("As Ah","","","对手底牌不可见  ·  下注 10",hidden:2)),
                    Beat("世界二","对手换成空气，若公开历史相同，决策者仍在同一信息集。",try holding("7c 2d","","","仍然只能看见下注 10",hidden:2)),
                    Beat("公开动作改变","下注从 10 变成 20。现在两段公开历史可以区分。",try holding("7c 2d","","","新信息集  ·  下注 20",hidden:2))]
        case "D102":
            let top = [40.0,-20], bottom = [0.0,0]
            return [Beat("空气过牌","行方为空气牌。上行下注 20，下行过牌。原底池 40。",.game(top:top,bottom:bottom,row:1,column:-1,note:"过牌净额 0 BB")),
                    Beat("下注，守方弃牌","左列为弃，右列为跟。下注获弃时进攻方拿到原池。",.game(top:top,bottom:bottom,row:0,column:0,note:"进攻 +40  /  防守 0")),
                    Beat("下注，守方跟注","被跟时输掉新增的 20。两方的净额之和一直是原池 40。",.game(top:top,bottom:bottom,row:0,column:1,note:"进攻 −20  /  防守 +60"))]
        case "D103","D104","D105","D106","D107","D306":
            let game = try ZeroSum([2,-2],[-2,2])
            let focus: [(Double,Double)]
            switch level {
            case "D104","D306": focus = [(0.75,0.25),(0.50,0.25),(0.5,0.5)]
            case "D106": focus = [(0.05,0.5),(0.75,0.5),(0.50,0.50)]
            case "D107": focus = [(1,0.5),(0.7,0.5),(0.5,0.5)]
            default: focus = [(0.5,0.20),(0.5,0.8),(0.5,0.50)]
            }
            return focus.map { x,y in
                let values = game.rows(at:y)
                let dev = game.deviations(x,y)
                let row = abs(values[0]-values[1]) < 1e-10 ? -1 : (values[0]>values[1] ? 0 : 1)
                let note:String, title:String, caption:String
                switch level {
                case "D104","D306":
                    title = "取上 "+pct(x)+" · 取左 "+pct(y)
                    note = "行方单改可增加 \(bb(dev.row))，列方单改可增加 \(bb(dev.column))。两项都为零才是均衡。"
                    caption = "偏离增益之和  "+bb(dev.row+dev.column)
                case "D107":
                    title = "上行动 "+pct(x)
                    let c = game.columns(at:x)
                    note = "对手选左时你获得 \(signed(c[0]))，选右获得 \(signed(c[1]))。取两者中较低的一个。"
                    caption = "保证值 "+signed(game.guarantee(x))
                case "D106":
                    title = "上行动 "+pct(x)
                    note = "当列方固定各半时，上下两项收益等值。频率差本身无法证明有 EV 损失。"
                    caption = "上、下行动 EV 都是 0"
                default:
                    title = "对手选左 "+pct(y)
                    note = row < 0 ? "两行的期望相同，任一行都是最佳回应。" : "固定列方概率，比较行内的加权收益。高亮行为最佳回应。"
                    caption = "上 "+signed(values[0])+"  /  下 "+signed(values[1])
                }
                return Beat(title,note,.game(top:game.top,bottom:game.bottom,row:row,column:-1,note:caption))
            }
        case "D108":
            let game = try ZeroSum([1,-1],[-1,1]), history = [0,1,1,0]
            return (1...4).map { i in
                let result = game.regret(history:Array(history.prefix(i)))
                return bars("第 \(i) 轮 · 对手选"+(history[i-1] == 0 ? "左" : "右"),
                     "列出累计遗憾，只归一化正值。已执行各轮的平均取上率为 \(pct(result.mean))。",
                     [Measure("上行动",result.totals[0]),Measure("下行动",result.totals[1])],-1,"下一轮取上 "+pct(result.next))
            }
        case "D201":
            return [Beat("纯抓诈牌","这手 KQ 只赢落空的诈唬，假设对手的价值牌全是三条。",try holding("Kh Qd","Ks 9s 8d 4c 2h","Kh Ks","守方示例 · 一对 K")),
                    Beat("进攻者的价值牌","99 在同一牌面组成暗三条，击败 KQ。",try holding("9d 9c","Ks 9s 8d 4c 2h","9d 9c 9s","必胜 · 三条 9")),
                    Beat("换成空气牌","Q♠J♠ 没有补成顺或花，摊牌输给这手 KQ。",try holding("Qs Js","Ks 9s 8d 4c 2h","Qs Js","必败 · K 高"))]
        case "D202","D203","D204","D205","D206","D207": return polarStudy()
        case "D208": return twoStreets(optimal:false)
        case "D301":
            return [
                units("先核对局面","示例报告有四个匹配项，还有范围和下注树没有核对。",[("匹配",4),("待查",2)],"位置、深度、牌面、抽水"),
                units("范围相同","双方起始范围也匹配，再核对允许的下注尺度。",[("匹配",5),("待查",1)],"还差下注树"),
                units("缺少目标动作","报告不允许目标超池下注。即使另外五项都相同，也不能直接套用。",[("匹配",5),("不符",1)],"目标节点不匹配")]
        case "D302":
            return [
                units("观察四手同花牌","四个组合机会相同，前两手总下注，后两手总过牌。",[("下注",2),("过牌",2)],"本格下注 50%"),
                units("移除一手下注牌","已知牌挡掉前两手中的一手，剩余三手仍然等权。",[("下注",1),("过牌",2)],"本格下注 33.33%"),
                units("改变剩余到达权重","只让唯一下注组合的权重翻倍。频率条重新按 2 比 2 汇总。",[("下注",2),("过牌",2)],"本格下注 50%")]
        case "D303":
            return [bars("只有行动频率","两个动作分别占 90% 和 10%。到此还不知道损失。",[percent("过牌",0.9),percent("下注",0.1)],1,"缺少行动 EV"),
                    bars("补齐同节点 EV","若过牌和下注都能净得 3 BB，选低频下注的损失为零。",[pay("过牌",3),pay("下注",3)],1,"3 − 3 = 0 BB"),
                    bars("换一份收益报告","保持频率相同，若下注只有 2 BB，损失才是 1 BB。",[pay("过牌",3),pay("下注",2)],1,"3 − 2 = 1 BB")]
        case "D304":
            return [units("甲组到达 10 次","甲组下注率 80%，对应 8 次下注。",[("下注",8),("过牌",2)],"8 / 10"),
                    units("乙组到达 90 次","乙组下注率 20%，对应 18 次下注。",[("下注",18),("过牌",72)],"18 / 90"),
                    units("合计 100 次","合计 26 次下注。直接平均两个百分数会得到错误的 50%。",[("下注",26),("过牌",74)],"加权下注率 26%")]
        case "D305":
            return [
                branches("原树未建模","只有半池与满池两个尺寸，没有 75% 这一项。","下注树",[Measure("半池",0.6,"60%"),Measure("满池",0.4,"40%")],-1),
                branches("加入 75% 尺寸","增加这个动作后，即使频率为零，它也已经是树中的合法项。","下注树",[Measure("半池",0.6,"60%"),Measure("75% 池",0,"0%"),Measure("满池",0.4,"40%")],1)]
        case "D307":
            return [bars("固定对手","给定同一响应，原策略和简化后的净额相差 0.2 BB。",[pay("多尺度",6.2),pay("单尺度",6.0)],1,"固定响应代价 0.20 BB"),
                    bars("放开反制","允许对手分别最佳回应，最坏收益差可能增大。这里的数值只作示意。",[pay("多尺度",5.8),pay("单尺度",4.6)],1,"反制后相差 1.20 BB")]
        case "D308": return bluffPrices(60,30,[1.0/3,0.55,1.0/3])
        default: throw LabError("未知博弈图解")
        }
    }
    func polarStudy() -> [Beat] {
        let g = Polar(pot:60,bet:30,value:6,air:6)
        switch level {
        case "D204":
            return [0.40,g.callRate,0.85].map { c in
                decision("跟注频率 "+pct(c),"底池 60，下注 30，被跟必输。跟注越多，空气牌下注越不划算。",c,g.callRate,"实际跟注 / 临界跟注","诈唬 EV  "+signed(c == g.callRate ? 0:MathModel.bluff(60,30,1-c)))
            }
        case "D205":
            return [0.0,2,4].map { x in
                let a = (6+x)*60/12, b = (6*90-x*30)/12
                return bars("空气下注 \(fmt(x)) 份","6 份价值、6 份空气。对手可选让你拿得更少的回应。",[pay("全弃",a),pay("全跟",b)],a<b ? 0:1,"收益下限 "+bb(min(a,b)))
            }
        case "D206":
            return [3.0,2,1].map { a in
                bars("候选上限 \(fmt(a)) 份","原池 60、下注 30、价值 6 份。"+(a < 2 ? "空气全下也不足，纯抓诈牌应全弃。" : a == 2 ? "恰好够用，全部候选都要下注。" : "候选充足，可以部分下注。"),[Measure("所需",2),Measure("候选",a)],1,"目标 2 份")
            }
        case "D207":
            return [0.0,6,15].map { x in
                let c = (60-x)/90
                return decision("过牌值 "+bb(x),"对手若跟注，你净输 30。要让下注与过牌等值，解 60 − 90c = "+fmt(x)+"。",c,2.0/3,"新防守率 / 零价值基准","等值跟注率 "+pct(c))
            }
        default:
            return [
                units("可用候选","半池下注。6 份价值总下注，另有 6 份空气可供选择。",[("价值",6),("空气",6)],"候选共 12 份"),
                units("选择 2 份诈唬","令抓诈跟弃等值需 6 × 30 ÷ 90 = 2 份诈唬，空气平均下注率为三分之一。",[("价值",6),("诈唬",g.required),("过牌",4)],"诈唬 : 价值 = 1 : 3"),
                units("只看已经下注的牌","分母变为 8。诈唬占全部下注的四分之一，正好等于跟注门槛。",[("价值",6),("诈唬",g.required)],"2 / 8 = "+pct(g.solution.share))]
        }
    }
    func twoStreets(optimal:Bool) -> [Beat] {
        let a = MathModel.bluff(80,40,0.5), b = MathModel.bluff(80,40,0.2)
        let next = 0.5*a+0.5*(optimal ? max(0,b) : b)
        let ev = 0.3*40+0.7*(next-20)
        return [
            branches("从末端倒推","转牌下注 20 获跟后，河牌池 80。两类河牌等可能，各下 40 时对手弃 50% 和 20%。","河牌下注",[pay("甲类",a),pay("乙类",b)],0),
            branches("合并河牌路线",optimal ? "乙类下注亏损，可以放弃。先分别选优，再按概率加权。" : "题设两类河牌都继续开火，必须计入亏损分支。","均值 "+bb(next),[pay("甲类",a),pay("乙类",optimal ? 0 : b)],1),
            branches("回到转牌","转牌直接获弃 30% 时赢 40，否则在河牌平均值里扣掉 20 的成本。","EV "+signed(ev),[pay("获弃贡献",12),pay("被跟贡献",0.7*(next-20))],-1)]
    }
}
