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
        Rail(width) {
            VStack(alignment:.leading,spacing:22) {
                HStack {
                    Caption("极化河牌  /  限定博弈")
                    Spacer()
                    BarAction("换一组参数","arrow.clockwise") { table.polar = .random(); table.solved = false; response = nil }
                }
                Heading("价值牌该配多少诈唬？")
                Text("价值牌总下注且必胜。空气牌过牌得零，被跟必输。对手只能用纯抓诈牌跟注或弃牌。").reading()
                HStack(spacing:22) {
                    metric("底池",bb(g.pot)); metric("下注",bb(g.bet))
                    metric("价值组合",fmt(g.value)); metric("空气候选",fmt(g.air))
                }
                Hairline()
                HStack(spacing:22) {
                    Button("固定对手") { observe = false }.block(observe ? .muted : .active)
                    Button("只看历史样本") { observe = true; response = nil }.block(observe ? .active : .muted)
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
            } else {
            VStack(alignment:.leading,spacing:17) {
                Subhead("当前策略")
                LineItem("下注中诈唬占比",pct(g.share))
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
        }.onChange(of:g.pot) { _,_ in response = nil }
         .onChange(of:g.foldRate) { _,_ in response = nil }
    }
    func metric(_ label: String,_ value: String) -> some View {
        VStack(alignment:.leading,spacing:6) { Caption(label); Text(value).rolling(value).type(20,.semibold) }.frameLeft()
    }
    func rate(_ label: String, _ binding: Binding<Double>) -> some View {
        VStack(alignment:.leading,spacing:8) {
            LineItem(label,pct(binding.wrappedValue))
            Slider(value:binding,in:0...1,step:0.005).accessibilityLabel(label)
        }
    }
}

struct HandGrid: View {
    var eligible: Set<String> = Set(Cards.grid)
    var chosen: Set<String> = []
    var weights: [String:Double] = [:]
    var hints: Set<String> = []
    var focus = ""
    var inspector: MatrixInspection? = nil
    var width: CGFloat
    var select: (String)->Void
    var body: some View {
        let layout = HandGridLayout(width:width)
        if let inspector {
            grid(layout)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point): inspector.hover(layout.name(at:point))
                    case .ended: inspector.hover(nil)
                    }
                }
                .overlay { MatrixCursor(inspector:inspector,layout:layout).allowsHitTesting(false) }
                .onDisappear { inspector.hover(nil) }
        } else { grid(layout) }
    }
    private func grid(_ layout:HandGridLayout) -> some View {
        let cell = layout.cell
        return LazyVGrid(columns:Array(repeating:GridItem(.fixed(cell),spacing:HandGridLayout.gap),count:13),spacing:HandGridLayout.gap) {
            ForEach(Cards.grid,id:\.self) { name in
                let on = chosen.contains(name), active = eligible.contains(name), fraction = weights[name] ?? 0
                Button { select(name) } label: {
                    ZStack(alignment:.bottomLeading) {
                        Rectangle().fill(on ? Color.ink : active ? Color.wash : Color.paper)
                        if !on && fraction > 0 { Rectangle().fill(Color.ink.opacity(0.17)).frame(width:cell*fraction) }
                        Text(name).font(layout.font)
                            .foregroundStyle(on ? Color.paper : active ? Color.ink : Color.quiet.opacity(0.45))
                            .frame(width:cell,height:layout.row)
                        if on { Rectangle().fill(Color.paper).frame(width:4,height:2).padding(2).entrance(.marker) }
                        if hints.contains(name) { Image(systemName:"plus").font(.system(size:8,weight:.bold)).padding(1) }
                    }.frame(width:cell,height:layout.row)
                    .overlay(Rectangle().strokeBorder(focus == name ? Color.ink : Color.clear,lineWidth:1.5))
                }.responsive(.cell).disabled(!active)
                    .accessibilityLabel(inspector != nil ? name+"，点击固定或解除固定" : name+"，"+(active ? on ? "已选" : "未选" : "无数据"))
                    .help(active ? "\(name)  ·  \(Cards.classes[name]?.count ?? 0) 个实体组合" : "当前节点未知")
            }
        }.frame(width:width)
    }
}
struct MatrixView: View {
    @AppStorage("PL.zoom") private var zoom = 1.0
    @EnvironmentObject var app: Workspace
    var width: CGFloat
    @State private var selected = Set<String>()
    @State private var focus = ""
    @State private var editing = false; @State private var useTable = false; @State private var hidden = false; @State private var compared = false
    @State private var target = Set<String>()
    @State private var useImported = false
    @State private var column = 0
    var table: TeachingTable { useImported ? app.user.imported ?? .button : .button }
    var active: Set<String> { useTable ? Set(table.rows.keys) : Set(Cards.grid) }
    var original: Set<String> { Set(table.rows.filter { $0.value.indices.contains(column) && $0.value[column] > 0 }.keys) }
    var weights: [String:Double] {
        useTable && !hidden ? table.rows.mapValues { $0.indices.contains(column) ? $0[column] : 0 } : [:]
    }
    private var browsing: Bool { !editing && !useTable }
    private var current: String { focus.isEmpty ? app.matrix.selection.draw.name : focus }
    private var stackAt: CGFloat { browsing ? 565:890 }
    var count: Int { selected.reduce(0) { $0+Cards.combos($1).count } }
    var body: some View {
        Rail(width,portion:0.41,stackAt:stackAt) {
            VStack(alignment:.leading,spacing:15) {
                Flow(spacing:20) {
                    Button("查看组合") { reset(); editing = false; useTable = false }.block(!editing && !useTable ? .active : .muted)
                    Button("描画范围") { reset(); editing = true; useTable = false }.block(editing && !useTable ? .active : .muted)
                    Button("教学表") { reset(); useTable = true; editing = false }.block(useTable ? .active : .muted)
                }
                HandGrid(eligible:active,chosen:selected,weights:weights,hints:compared ? target.subtracting(selected) : [],
                         focus:browsing ? "":current,inspector:browsing ? app.matrix:nil,
                         width:min(width < stackAt*zoom ? width-8 : width*0.59-32,630)) { name in
                    if browsing { app.matrix.toggle(name); return }
                    focus = name
                    if editing || hidden {
                        if !selected.insert(name).inserted { selected.remove(name) }
                        compared = false
                    }
                }
                Caption("对子在对角线  ·  上三角同花 s  ·  下三角非同花 o")
            }
        } side: {
            if browsing {
                MatrixReadout(inspector:app.matrix,available:width*0.41-30)
            } else { strategyDetails }
        }
    }
    private var strategyDetails: some View {
        VStack(alignment:.leading,spacing:18) {
            if useTable {
                if app.user.imported != nil {
                    Picker("数据源",selection:$useImported) {
                        Text("内置 BTN").tag(false); Text("已导入").tag(true)
                    }.onChange(of:useImported) { _,_ in reset() }
                }
                Text(table.source).type(14,.medium)
                Text(table.context).captionPL().lineSpacing(4)
                Picker("动作",selection:$column) {
                    ForEach(table.actions.indices,id:\.self) { Text(table.actions[$0]).tag($0) }
                }.onChange(of:column) { _,_ in hidden = false; selected = []; compared = false }
                if !hidden {
                    let known = active.reduce(0) { $0+Cards.combos($1).count }
                    let w = table.weight(column)
                    LineItem("已知范围内的行动占比",pct(w/Double(known)))
                    Caption("\(fmt(w)) / \(known) 个加权组合。淡字格未知，按频率填充。")
                    Button("隐藏并复原正频率格") { target = original; selected = []; hidden = true }.block()
                }
                Button("导入授权范围表…") { app.readTable() }.block(.link)
            }
            if editing || hidden {
                LineItem("已选 \(selected.count) 格","\(count) 组合 · \(pct(Double(count)/1326))")
                Flow {
                    if hidden {
                        Button("比对") { compared = true }.block(.dark)
                        Button("恢复原范围") { selected = useTable ? [] : target; hidden = false; compared = false }.block()
                    } else {
                        Button("隐藏并复原") { target = selected; selected = []; hidden = true }.block(.dark).disabled(selected.isEmpty)
                    }
                    Button("清空选择") { selected = []; compared = false }.block()
                }
                if compared {
                    Text("漏选　"+list(target.subtracting(selected))+"\n多选　"+list(selected.subtracting(target))).type(14).lineSpacing(4)
                }
            }
            Hairline()
            Heading(current).entrance(.frame).id(current)
            if useTable && !hidden {
                if let f = table.rows[current] {
                    ForEach(table.actions.indices,id:\.self) { i in LineItem(table.actions[i],pct(f[i])) }
                } else { Caption("此格未知") }
            }
            let combos = Cards.combos(current)
            Caption("\(combos.count) 个实体组合  /  全部 1,326 组中的 \(pct(Double(combos.count)/1326,3))")
            Flow(spacing:18) { ForEach(combos,id:\.key) { c in Text(c.text).type(15,mono:true) } }
            Button("去练开池频率 ↗") { app.go(.level("B104")) }.block(.link)
        }
    }
    func reset() { app.matrix.reset(); selected = []; hidden = false; compared = false; column = 0; focus = "" }
    func list(_ names: Set<String>) -> String { names.isEmpty ? "无" : names.sorted().joined(separator:"、") }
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
