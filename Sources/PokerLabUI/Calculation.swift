import SwiftUI
import PokerCore
import Training

struct Calculation: View {
    let deal: Deal, odds: Odds
    @State private var limits = false
    @State private var details = false
    var price: Price { odds.price(pot:deal.pot,bet:deal.bet) }
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            FormulaSheet(values:FormulaValues(odds:odds,p:price))
            Hairline()
            VStack(alignment:.leading,spacing:9) {
                Text("单挑、无抽水，跟注后不再投入。弃牌 EV 为 0。")
                    .type(13).foregroundStyle(Color.quiet).lineSpacing(4)
                Fold("临界下注与诈唬门槛",open:$limits) {
                    VStack(alignment:.leading,spacing:12) {
                        EquityRuler(price:price)
                        LineItem("跟注保本下注额",price.breakBet.map(bb) ?? "无有限临界值")
                        Text(price.breakBet == nil ? "固定范围时，权益至少 50%。对手每多下 1 BB，你从新增底池中平均至少拿回 1 BB，原池仍有正价值。" :
                             "固定对手范围时，令跟注 EV 为零，可得 B = qP ÷ (1 − 2q)。")
                            .type(13).lineSpacing(4).foregroundStyle(Color.quiet)
                        LineItem("纯诈唬保本弃牌率",pct(price.bet/(price.pot+price.bet)))
                        Text("从下注方看，若过牌得零、被跟必输，需要 B ÷ (P + B) 的弃牌率才能保本。")
                            .type(13).lineSpacing(4).foregroundStyle(Color.quiet)
                    }.padding(.bottom,6)
                }
                Fold("牌局与计算信息",open:$details) {
                    VStack(spacing:9) {
                        Text("W 是获胜权重，T 是平局权重，N 是全部权重。P 是下注前底池，B 是有效下注，P′ 是跟后底池。q 是摊牌权益，q₀ 是保本权益。").type(13).lineSpacing(4).frameLeft()
                        Hairline()
                        LineItem("对手模型",deal.mode.rawValue)
                        LineItem("可用组合",odds.opponents.formatted())
                        LineItem(odds.exact ? "枚举总数" : "抽样总数",odds.trials.formatted())
                        if !odds.exact {
                            LineItem("约 95% 权益误差","±"+pct(odds.margin,4))
                            LineItem("跟注收益误差","±"+bb(price.error))
                        }
                        LineItem("发牌种子",String(deal.seed))
                        if !odds.exact { LineItem("抽样种子",String(deal.simulation)) }
                        LineItem("生成器版本","v"+String(deal.version))
                        Text("计算使用未舍入数值。只改金额时沿用同一批对局。").captionPL().frameLeft()
                    }.textSelection(.enabled).padding(.bottom,10)
                }
            }
        }.padding(.bottom,6)
    }

}

struct EquityRuler: View {
    let price: Price
    @Environment(\.pokerMotion) var motion
    @State private var presented = false
    var body: some View {
        let difference = price.equity-price.threshold
        let title = price.action == .uncertain ? "区间跨过保本线" : price.action == .equal ? "正好保本" :
                    (difference > 0 ? "高出 " : "低于 ")+fmt(abs(difference)*100)+" 个百分点"
        VStack(alignment:.leading,spacing:10) {
            GeometryReader { proxy in
                let length = max(0,proxy.size.width-10)
                let base = length*price.threshold
                let x = length*((presented || !motion) ? price.equity : price.threshold)
                ZStack(alignment:.leading) {
                    Rectangle().fill(Color.rule).frame(width:length,height:2)
                    Rectangle().fill(Color.ink).frame(width:abs(x-base),height:2.5).offset(x:min(x,base))
                    Rectangle().fill(Color.ink).frame(width:1.5,height:16).offset(x:base-0.75)
                    Circle().fill(Color.ink).frame(width:8,height:8).offset(x:x-4)
                }.padding(.horizontal,5).frame(height:18)
                    .animation(motion ? .easeOut(duration:0.35) : nil,value:x)
                    .animation(motion ? .easeOut(duration:0.22) : nil,value:base)
            }.frame(height:18)
            ViewThatFits(in:.horizontal) {
                HStack(spacing:16) { legend; Spacer(minLength:3); Text(title).type(13,.medium) }
                VStack(alignment:.leading,spacing:7) { legend; Text(title).type(13,.medium) }
            }
        }
        .onAppear { presented = true }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("摊牌权益 \(pct(price.equity))，相对保本线"+title)
    }
    var legend: some View {
        HStack(spacing:6) {
            Circle().fill(Color.ink).frame(width:7,height:7)
            Text("实际权益").captionPL()
            Rectangle().fill(Color.ink).frame(width:1.5,height:11).padding(.leading,7)
            Text("保本线").captionPL()
        }
    }
}
