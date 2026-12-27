import SwiftUI
import PokerCore
import Training

/// Four mathematical statements, each with its own worked substitution.
/// All amounts are relative to the same pre-call decision.
enum FormulaStep: Int, CaseIterable, Identifiable {
    case equity, finalPot, threshold, call
    var id: Int { rawValue }
    var title: String { ["摊牌权益","跟后底池","保本权益","跟注期望"][rawValue] }
    var definition: String {
        ["赢一份，平分得半份","原底池加双方投入","跟注成本占最终底池的比例","平均分得的筹码减去成本"][rawValue]
    }
    var spoken: String {
        ["获胜权重加一半平局权重，除以总权重","下注前底池加两倍有效下注","待跟金额除以跟后底池","权益乘跟后底池，再减去跟注成本"][rawValue]
    }
}

struct FormulaValues {
    let odds: Odds
    let p: Price
    func count(_ x: Double) -> String {
        x == x.rounded() && x < Double(Int.max) ? Int(x).formatted() : fmt(x,5)
    }
    var wins: String { count(odds.counts.win) }
    var ties: String { count(odds.counts.tie) }
    var losses: String { count(odds.counts.loss) }
    var total: String { count(odds.counts.total) }
    func result(_ step: FormulaStep) -> String {
        switch step {
        case .equity: return pct(odds.equity)
        case .finalPot: return bb(p.final)
        case .threshold: return pct(p.threshold)
        case .call: return signed(p.ev)
        }
    }
    func components(_ step: FormulaStep) -> [(String,String)] {
        switch step {
        case .equity: return [("胜",wins),("平",ties),("负",losses),("总计",total)]
        case .finalPot: return [("原底池",bb(p.pot)),("对手投入",bb(p.bet)),("你补入",bb(p.cost))]
        case .threshold: return [("待跟",bb(p.cost)),("可争夺",bb(p.final)),("保本",pct(p.threshold))]
        case .call: return [("平均分得",bb(p.equity*p.final)),("跟注成本",bb(p.cost)),("净收益",signed(p.ev))]
        }
    }
}

/// These columns belong to the sheet, not to an individual equation. No
/// expression is positioned by its intrinsic width or by the number of digits.
enum FormulaMetrics {
    static let label: CGFloat = 90
    static let symbol: CGFloat = 46
    static let gap: CGFloat = 8
    static let equals: CGFloat = 11
    static let inset: CGFloat = 10
    static let height: CGFloat = 92
}

private struct MathText: View {
    let s: String
    let size: CGFloat
    @AppStorage("PL.zoom") private var zoom = 1.0
    init(_ s: String,_ size: CGFloat = 16) { self.s = s; self.size = size }
    var body: some View {
        Text(verbatim:s).font(.system(size:size*zoom,weight:.regular,design:.monospaced))
            .foregroundStyle(Color.ink).lineLimit(1).fixedSize()
    }
}

private struct Fraction: View {
    let numerator: String, denominator: String
    var size: CGFloat = 16
    var body: some View {
        VStack(spacing:2) {
            MathText(numerator,size).padding(.horizontal,4)
            Rectangle().fill(Color.ink).frame(height:0.8)
            MathText(denominator,size).padding(.horizontal,4)
        }.fixedSize()
    }
}

private struct EquationPrefix: View {
    let step: FormulaStep
    @AppStorage("PL.zoom") private var zoom = 1.0
    @ViewBuilder var symbol: some View {
        switch step {
        case .equity: MathText("q")
        case .finalPot: MathText("P′")
        case .threshold: HStack(spacing:0) { MathText("q"); MathText("0",11).offset(y:5*zoom) }
        case .call: HStack(spacing:0) { MathText("EV"); MathText("CALL",10).offset(y:5*zoom) }
        }
    }
    var body: some View {
        HStack(spacing:FormulaMetrics.gap*zoom) {
            symbol.frame(width:FormulaMetrics.symbol*zoom,alignment:.leading)
            MathText("=").frame(width:FormulaMetrics.equals*zoom,alignment:.leading)
        }.fixedSize()
    }
}

private struct Expression: View {
    let step: FormulaStep, values: FormulaValues
    let substitute: Bool
    var size: CGFloat = 14
    var p: Price { values.p }
    @ViewBuilder var body: some View {
        if substitute {
            switch step {
            case .equity: Fraction(numerator:values.wins+" + "+values.ties+"/2",denominator:values.total,size:size)
            case .finalPot: MathText(fmt(p.pot)+" + "+fmt(p.bet)+" + "+fmt(p.cost),size)
            case .threshold: Fraction(numerator:fmt(p.cost),denominator:fmt(p.final),size:size)
            case .call: MathText(pct(p.equity,4)+" × "+fmt(p.final)+" − "+fmt(p.cost),size)
            }
        } else {
            switch step {
            case .equity: Fraction(numerator:"W + T/2",denominator:"N")
            case .finalPot: MathText("P + 2B")
            case .threshold: Fraction(numerator:"B",denominator:"P + 2B")
            case .call: MathText("q × P′ − B")
            }
        }
    }
}

struct FormulaRow: View {
    let step: FormulaStep
    let values: FormulaValues
    let revealed: Bool
    let pinned: Bool
    @Environment(\.pokerMotion) private var motion
    @AppStorage("PL.zoom") private var zoom = 1.0
    var body: some View {
        VStack(alignment:.leading,spacing:7*zoom) {
            HStack(alignment:.center,spacing:0) {
                HStack(spacing:6) {
                    Text(step.title).type(14,.medium)
                    if pinned { Image(systemName:"pin.fill").font(.system(size:10)).foregroundStyle(Color.quiet) }
                }.frame(width:FormulaMetrics.label*zoom,alignment:.leading)
                EquationPrefix(step:step).padding(.trailing,FormulaMetrics.gap*zoom)
                ZStack(alignment:.leading) {
                    Expression(step:step,values:values,substitute:false).opacity(revealed ? 0 : 1)
                    substituted.opacity(revealed ? 1 : 0).offset(y:revealed || !motion ? 0 : 3)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            ZStack(alignment:.leading) {
                Text(step.definition).type(12).foregroundStyle(Color.quiet).opacity(revealed ? 0 : 1)
                breakdown.opacity(revealed ? 1 : 0)
            }.padding(.leading,FormulaMetrics.label*zoom)
        }
        .padding(.horizontal,FormulaMetrics.inset*zoom)
        .padding(.vertical,10*zoom)
        .frame(maxWidth:.infinity,minHeight:FormulaMetrics.height*zoom,alignment:.leading)
        .background(Color.wash.opacity(revealed ? 1 : 0))
        .contentShape(Rectangle())
        .animation(motion ? .easeOut(duration:0.16) : nil,value:revealed)
    }
    private var substituted: some View {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:9*zoom) {
                Expression(step:step,values:values,substitute:true)
                answer
            }.fixedSize()
            HStack(spacing:6*zoom) {
                Expression(step:step,values:values,substitute:true,size:12)
                answer
            }.fixedSize()
            VStack(alignment:.leading,spacing:4) {
                Expression(step:step,values:values,substitute:true,size:12)
                answer
            }
        }
    }
    private var answer: some View {
        HStack(spacing:7*zoom) {
            MathText(step == .finalPot ? "=" : "≈",14)
            Text(values.result(step)).type(15,.medium,mono:true).rolling(values.result(step)).fixedSize()
        }
    }
    private var breakdown: some View {
        let parts = values.components(step)
        return Flow(spacing:14*zoom,line:5*zoom) {
            ForEach(parts.indices,id:\.self) { i in
                HStack(alignment:.firstTextBaseline,spacing:5) {
                    Text(parts[i].0).type(12).foregroundStyle(Color.quiet)
                    Text(parts[i].1).type(12,.regular,mono:true).rolling(parts[i].1)
                }.fixedSize()
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct FormulaSheet: View {
    let values: FormulaValues
    @State private var hovered: FormulaStep?
    @State private var pinned: Set<FormulaStep> = []
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("悬停查看代入过程，点击固定").captionPL()
                Spacer()
                Button(pinned.isEmpty ? "全部代入" : "还原公式") {
                    pinned = pinned.isEmpty ? Set(FormulaStep.allCases) : []
                }.block(.link,small:true)
            }
            VStack(spacing:0) {
                ForEach(FormulaStep.allCases) { step in
                    if step != .equity { Hairline() }
                    formulaButton(step)
                }
            }
        }
    }
    private func readout(_ step: FormulaStep) -> String {
        let parts = values.components(step).map { label,number in label + " " + number }
        return parts.joined(separator:"，") + "，结果 " + values.result(step)
    }
    private func formulaButton(_ step: FormulaStep) -> some View {
        let selected = pinned.contains(step)
        let on = hovered == step || selected
        let label = step.title + "，" + step.spoken
        let description = on ? readout(step) : "显示公式"
        let help = selected ? "取消固定" : "显示并固定本手数值"
        return Button {
            if selected { pinned.remove(step) }
            else { pinned.insert(step) }
        } label: {
            FormulaRow(step:step,values:values,revealed:on,pinned:selected)
                .accessibilityElement(children:.ignore)
        }
        .responsive(.row)
        .onHover { active in
            if active { hovered = step }
            else if hovered == step { hovered = nil }
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(description))
        .accessibilityHint(Text(help))
    }
}
