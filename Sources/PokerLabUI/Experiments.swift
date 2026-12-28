import SwiftUI
import PokerCore
import Training
import UniformTypeIdentifiers

struct PolarView: View {
    @EnvironmentObject var table: TableModel
    @EnvironmentObject var app: Workspace
    let width: CGFloat
    var g: Polar { table.polar }
    @State private var observe = false
    @State private var n = 25
    @State private var trialSeed = DealRandom().state
    @State private var response: FoldStudy.Evidence?
    var study: FoldStudy? { g.history(n:n,seed:trialSeed) }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            Hairline()
            HStack(spacing:15) {
                Text("攻防模型").type(21,.semibold).accessibilityAddTraits(.isHeader)
                Caption("河牌 · 极化范围")
                Spacer()
                BarAction("回到发牌","arrow.up") { app.scrollToStart() }
            }
            if table.concealed {
                Caption("完成本手判断或选择「看计算」后，可在这里比较诈唬与抓诈策略。")
            } else { experiment }
        }.onChange(of:g.pot) { _,_ in response = nil }
         .onChange(of:g.bet) { _,_ in response = nil }
         .onChange(of:g.foldRate) { _,_ in response = nil }
    }
    private var experiment: some View {
        Rail(width,portion:0.43) {
            VStack(alignment:.leading,spacing:22) {
                HStack(spacing:20) {
                    TextTab("本手金额",active:table.followsDeal) { table.useDealPrice(true); response = nil }
                    TextTab("独立参数",active:!table.followsDeal) { table.useDealPrice(false); response = nil }
                    Spacer()
                    BarAction(table.followsDeal ? "换组合与频率" : "换一组参数","arrow.clockwise") {
                        table.shufflePolar()
                        trialSeed = DealRandom().state
                        response = nil
                    }
                }
                VStack(alignment:.leading,spacing:9) {
                    Subhead("价值牌该配多少诈唬？")
                    Text(table.followsDeal ? "只沿用上方已应用的底池和下注额。以下牌型与频率另作假设。" :
                         "底池和下注额独立设置，换牌或修改上方金额不会改变这组参数。")
                        .captionPL().lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                }
                HStack(spacing:14) {
                    metric("底池",bb(g.pot)); metric("下注",bb(g.bet))
                    metric("价值组合",fmt(g.value)); metric("空气候选",fmt(g.air))
                }
                Text("价值牌总下注且必胜。空气牌过牌得零，被跟必输。对手只能用纯抓诈牌跟注或弃牌。").reading()
                Hairline()
                HStack(spacing:22) {
                    TextTab("固定对手",active:!observe) { observe = false }
                    TextTab("只看历史样本",active:observe) { observe = true; response = nil }
                }
                if !observe {
                    rate("空气牌下注率",$table.polar.airRate)
                    rate("对手弃牌率",$table.polar.foldRate)
                    Flow(spacing:16) {
                        Button(table.solved ? "收起求解" : "检验并求解") { table.solved.toggle() }.block(.dark)
                        Button("让对手最佳回应") { table.polar = g.counter }.block()
                        Button("分配诈唬权重 ↗") { app.go(.level("D203")) }.block(.link)
                    }
                } else if let study {
                    Text("把同一对手的响应参数藏起来。仅根据实际观察，判断纯诈唬 EV 在整个区间内的符号。").reading()
                    Picker("有效机会",selection:$n) {
                        ForEach([5,25,100,500],id:\.self) { Text("\($0) 次").tag($0) }
                    }.pickerStyle(.segmented).onChange(of:n) { _,_ in response = nil }
                    LineItem("观察到的弃牌",String(study.folds)+" / "+String(study.n))
                    Flow {
                        ForEach(FoldStudy.Evidence.allCases,id:\.self) { answer in
                            Button(answer.rawValue) { response = answer }.block(response == answer ? .dark : .edge)
                        }
                    }
                    Button("按原模型重新取样") { trialSeed = DealRandom().state; response = nil }.block(.link)
                }
            }
        } side: {
            if observe, let study {
                VStack(alignment:.leading,spacing:18) {
                    Subhead("样本与不确定性")
                    LineItem("样本弃牌率",pct(Double(study.folds)/Double(study.n)))
                    LineItem("95% Wilson 区间",pct(study.interval.lowerBound)+" – "+pct(study.interval.upperBound))
                    LineItem("纯诈唬保本线",pct(study.threshold))
                    Hairline()
                    if let response {
                        Subhead(response == study.evidence ? "判断正确" : "再看区间端点").entrance(.feedback)
                        LineItem("收益下界",signed(study.ev.lowerBound))
                        LineItem("收益上界",signed(study.ev.upperBound))
                        Text("本次结论为“"+study.evidence.rawValue+"”。若区间跨越或接触保本线，观察还不足以确认稳定方向。").reading()
                    }
                    Caption("抽样种子 \(trialSeed)  ·  固定参数、独立机会")
                    Button("去练证据判断 ↗") { app.go(.level("E108")) }.block(.link)
                }
            } else { strategy }
        }
    }
    private var strategy: some View {
        VStack(alignment:.leading,spacing:17) {
            Subhead("当前策略")
            gauge("下注中诈唬占比",value:g.share,threshold:g.bet/(g.pot+2*g.bet),target:"抓诈跟注保本线")
            gauge("对手弃牌率",value:g.foldRate,threshold:g.bet/(g.pot+g.bet),target:"纯诈唬保本线")
            LineItem("空气下注 EV",signed(g.bluffEV))
            LineItem("抓诈跟注 EV",signed(g.catchEV))
            Hairline()
            LineItem("进攻方平均收益",signed(g.attacker))
            LineItem("防守方平均收益",signed(g.defender))
            Text("两方从决策点计净额，合计为当前底池。若空气牌有过牌价值或允许再加注，需要重建模型。").captionPL().lineSpacing(4)
            if table.solved {
                Hairline()
                Subhead(g.feasible ? "无差异条件可行" : "候选不足，使用边界解").entrance(.feedback)
                Text("所需空气权重 VB/(P+B) = \(fmt(g.required,4))，候选池为 \(fmt(g.air))。").reading()
                if !g.feasible { Text("即使所有空气都下注，诈唬占比仍过低。防守方全弃，空气全部下注。").reading() }
                LineItem("空气牌下注率",pct(g.optimalRate))
                LineItem("对手跟注率",pct(g.callRate))
                LineItem("进攻方保证收益",bb(g.solution.attacker))
                Button("应用这组策略") { table.polar = g.solution }.block()
            }
        }
    }
    private func gauge(_ title:String,value:Double,threshold:Double,target:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            LineItem(title,pct(value))
            GeometryReader { area in
                ZStack(alignment:.leading) {
                    Rectangle().fill(Color.rule).frame(height:5)
                    Rectangle().fill(Color.ink).frame(width:area.size.width*value,height:5)
                    Rectangle().fill(Color.pip).frame(width:2,height:13)
                        .offset(x:max(0,area.size.width-2)*threshold)
                }
            }.frame(height:13).accessibilityHidden(true)
            Caption("刻线 · \(target) \(pct(threshold))")
        }
    }
    func metric(_ label: String,_ value: String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Caption(label)
            Text(value).rolling(value).type(18,.semibold).lineLimit(1).minimumScaleFactor(0.64)
        }.frameLeft()
    }
    func rate(_ label: String, _ binding: Binding<Double>) -> some View {
        VStack(alignment:.leading,spacing:8) {
            LineItem(label,pct(binding.wrappedValue))
            Slider(value:Binding(get:{ binding.wrappedValue },set:{ binding.wrappedValue = ($0*200).rounded()/200 }))
                .accessibilityLabel(label).accessibilityValue(pct(binding.wrappedValue))
        }
    }
}

extension Workspace {
    func readTable() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "选择有权使用的 PokerLab 策略表"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let t = try JSONDecoder().decode(TeachingTable.self,from:Data(contentsOf:url))
                try t.validate()
                importTable = t; self.panel = .table
            } catch { self.error = error.localizedDescription }
        }
    }
}
