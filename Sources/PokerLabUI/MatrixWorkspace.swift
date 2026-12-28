import SwiftUI
import PokerCore
import Training

/// The draft and the recall answer are independent. Starting a table quiz,
/// changing action columns or importing a new chart never erases the draft.
@MainActor final class MatrixRanges: ObservableObject {
    enum Recall { case drawing, table }
    @Published var drawing = false
    @Published var overlay = true
    @Published private(set) var draft = Set<String>()
    @Published private(set) var recall: Recall?
    @Published private(set) var compared = false
    @Published private(set) var imported = false
    @Published private(set) var column = 0
    private var target = Set<String>()
    @Published private var answer = Set<String>()

    var editing: Bool { drawing || recall != nil }
    var marks: Set<String> { recall == nil ? draft : answer }
    var count: Int { marks.reduce(0) { $0 + (Cards.classes[$1]?.count ?? 0) } }
    var missing: Set<String> { compared ? target.subtracting(answer) : [] }
    var extras: Set<String> { compared ? answer.subtracting(target) : [] }

    func mark(_ names:[String],_ adding:Bool) {
        var next = marks
        if adding { next.formUnion(names) } else { next.subtract(names) }
        guard next != marks else { return }
        if recall == nil { draft = next }
        else { answer = next; compared = false }
    }
    func clear() {
        if recall == nil { draft = [] }
        else { answer = []; compared = false }
    }
    func begin(_ type:Recall,table:TeachingTable) {
        let reference: Set<String>
        switch type {
        case .drawing: reference = draft
        case .table:
            reference = Set(table.rows.compactMap { name,frequencies in
                frequencies.indices.contains(column) && frequencies[column] > 0 ? name : nil
            })
        }
        guard !reference.isEmpty else { return }
        target = reference
        answer = []
        compared = false
        recall = type
    }
    func compare() { if recall != nil { compared = true } }
    func finish() {
        if recall == .table { overlay = true }
        target = []
        answer = []
        recall = nil
        compared = false
    }
    func source(imported: Bool) {
        if recall == .table { finish() }
        self.imported = imported
        column = 0
        overlay = true
    }
    func selectColumn(_ value:Int) {
        guard recall == nil else { return }
        column = value
        overlay = true
    }
}

struct MatrixView: View {
    @EnvironmentObject private var app: Workspace
    let width: CGFloat
    var body: some View {
        MatrixWorkspace(width:width,ranges:app.matrix.ranges,inspector:app.matrix)
    }
}

private struct MatrixWorkspace: View {
    @EnvironmentObject private var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat
    @ObservedObject var ranges: MatrixRanges
    let inspector: MatrixInspection
    @State private var showSource = false

    private var table: TeachingTable { ranges.imported ? app.user.imported ?? .button : .button }
    private var compact: Bool { width/zoom < 915 }
    private var active: Set<String> { ranges.recall == .table ? Set(table.rows.keys) : Set(Cards.grid) }
    private var weights: [String:Double] {
        guard ranges.overlay, ranges.recall == nil else { return [:] }
        return table.rows.mapValues { $0.indices.contains(ranges.column) ? $0[ranges.column] : 0 }
    }
    private var brush: (([String],Bool)->Void)? {
        guard ranges.editing else { return nil }
        return ranges.mark
    }

    var body: some View {
        let part = min(0.45,max(0.41,1-655/width))
        let side = width * part - 30
        let size = min(630,width*(1-part)-32)
        Rail(width,portion:part,pinTable:true,stackAt:540) {
            VStack(alignment:.leading,spacing:12) {
                drawingTools
                HandGrid(eligible:active,chosen:ranges.marks,weights:weights,
                         hints:ranges.missing,extras:ranges.extras,inspector:inspector,
                         paint:brush,width:size) { name in
                    if ranges.editing { ranges.mark([name],!ranges.marks.contains(name)) }
                    else { inspector.toggle(name) }
                }
                guide
                if ranges.compared { comparison }
            }.frame(width:size,alignment:.leading)
        } side: {
            VStack(alignment:.leading,spacing:16) {
                MatrixReadout(inspector:inspector,available:side,editing:ranges.editing)
                Hairline()
                teachingTools
            }
        }
        .onChange(of:app.user.imported) { _,chart in
            ranges.source(imported:chart != nil)
        }
    }

    private var drawingTools: some View {
        Flow(spacing:14,line:5) {
            if let recall = ranges.recall {
                Text(recall == .table ? "复原教学表" : "复原自绘范围").type(14,.semibold)
                selectionCount
                Button("比对") { ranges.compare() }.block(.dark,small:true)
                Button("重画") { ranges.clear() }.block(.link,small:true)
                Button(compact ? "结束" : "恢复原范围") { ranges.finish() }
                    .block(.link,small:true).help("结束练习并恢复原范围")
            } else {
                Button {
                    inspector.reset()
                    ranges.drawing.toggle()
                } label: {
                    Label(ranges.drawing ? "完成描画" : "描画范围",systemImage:ranges.drawing ? "checkmark" : "pencil")
                }.block(ranges.drawing ? .dark : .edge,small:true)
                if ranges.draft.isEmpty {
                    Caption(ranges.drawing ? "点按或拖动选牌" : "169 类手牌 · 1,326 组")
                } else {
                    selectionCount
                    Button(compact ? "复原" : "隐藏复原") { start(.drawing) }.block(.link,small:true)
                        .help("隐藏自己描画的范围，再凭记忆选出对应手牌")
                    Button("清空") { ranges.clear() }.block(.muted,small:true)
                }
            }
        }
    }

    private var selectionCount: some View {
        let n = ranges.count
        let prefix = compact ? "" : "\(ranges.marks.count) 格 · "
        return Text(prefix+"\(n) 组 · "+pct(Double(n)/1326))
            .type(12,.medium,mono:true).fixedSize()
            .accessibilityLabel("已选 \(ranges.marks.count) 格，\(n) 个组合，占全部手牌的 " + pct(Double(n)/1326))
    }

    @ViewBuilder private var guide: some View {
        if ranges.editing {
            Caption("点按或拖动选牌，从已选格开始拖动可擦除。")
        } else {
            Caption("对角线是对子 · 上方同花 s · 下方非同花 o")
        }
    }

    @ViewBuilder private var comparison: some View {
        if ranges.missing.isEmpty && ranges.extras.isEmpty {
            Label("全部正确",systemImage:"checkmark").type(14,.semibold).entrance(.feedback)
        } else {
            VStack(alignment:.leading,spacing:6) {
                annotation("＋ 漏选",ranges.missing)
                annotation("− 多选",ranges.extras)
            }.entrance(.feedback)
        }
    }

    private func annotation(_ title:String,_ names:Set<String>) -> some View {
        Text(title+" \(names.count)　"+Cards.grid.filter { names.contains($0) }.joined(separator:"、"))
            .type(13,mono:true).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
    }

    private var teachingTools: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:10) {
                Text("教学表").type(16,.semibold).fixedSize()
                if app.user.imported != nil {
                    Menu(ranges.imported ? "已导入" : "内置 BTN") {
                        Button("内置 BTN") { ranges.source(imported:false) }
                        Button("已导入") { ranges.source(imported:true) }
                    }.menuStyle(.borderlessButton).fixedSize().disabled(ranges.recall != nil)
                } else { Caption("BTN") }
                Button { showSource.toggle() } label: {
                    Image(systemName:"info.circle").frame(width:20,height:26)
                }.responsive(.icon).accessibilityLabel("查看教学表来源和局面")
                    .popover(isPresented:$showSource) {
                        VStack(alignment:.leading,spacing:12) {
                            Text(ranges.imported ? table.source : "PokerLab · 按钮位开池教学表").type(14,.medium)
                            Text(table.context).captionPL().lineSpacing(4)
                        }.fixedSize(horizontal:false,vertical:true).frame(width:315).padding(20)
                    }
                Spacer(minLength:0)
                Button("导入…") { app.readTable() }.block(.link,small:true)
                    .disabled(ranges.recall != nil).help("导入授权范围表")
            }
            if let recall = ranges.recall {
                if recall == .table, table.actions.indices.contains(ranges.column) {
                    Text(table.actions[ranges.column]).type(15,.semibold)
                    Caption("选出该动作频率大于 0 的格子。淡字格未收录，不参与比对。")
                } else { Caption("请复原刚才描画的范围。教学频率暂时隐藏。") }
            } else {
                MatrixFrequencies(inspector:inspector,table:table,column:ranges.column,select:ranges.selectColumn)
                let known = table.rows.keys.reduce(0) { $0 + (Cards.classes[$1]?.count ?? 0) }
                let weight = table.weight(ranges.column)
                Caption("已知组合中　\(fmt(weight)) / \(known)　\(pct(weight/Double(max(known,1))))")
                Flow(spacing:16,line:5) {
                    Button(ranges.overlay ? "收起频率" : "叠加频率") { ranges.overlay.toggle() }
                        .block(.link,small:true)
                    Button("复原教学表") { start(.table) }.block(.link,small:true).disabled(weight == 0)
                        .help("凭记忆选出当前动作频率大于 0 的手牌")
                    Button("去练开池 ↗") { app.go(.level("B104")) }.block(.muted,small:true)
                }
            }
        }
    }

    private func start(_ type:MatrixRanges.Recall) {
        inspector.reset()
        ranges.begin(type,table:table)
    }
}

private struct MatrixFrequencies: View {
    @ObservedObject var inspector: MatrixInspection
    let table: TeachingTable
    let column: Int
    let select: (Int) -> Void

    var body: some View {
        let name = inspector.selection.hand.name
        let values = table.rows[name]
        VStack(alignment:.leading,spacing:6) {
            Text(values == nil ? name+" 未收录，灰色文字表示未知" : name+" · 点击动作查看整张表的频率")
                .captionPL().fixedSize(horizontal:false,vertical:true)
            ForEach(table.actions.indices,id:\.self) { i in
                let value = values.flatMap { $0.indices.contains(i) ? $0[i] : nil }
                let selected = column == i
                Button { select(i) } label: {
                    HStack(spacing:10) {
                        Circle().fill(selected ? Color.ink : Color.clear)
                            .overlay(Circle().stroke(Color.quiet,lineWidth:1)).frame(width:7,height:7)
                        Text(table.actions[i]).type(14,selected ? .semibold : .regular)
                            .fixedSize(horizontal:false,vertical:true).layoutPriority(1)
                        Spacer(minLength:2)
                        Rectangle().fill(Color.rule)
                            .overlay(alignment:.leading) {
                                Rectangle().fill(selected ? Color.ink : Color.quiet)
                                    .scaleEffect(x:value ?? 0,y:1,anchor:.leading)
                            }.frame(minWidth:30,maxWidth:125).frame(height:4)
                        Text(value.map { pct($0) } ?? "—").type(13,.medium,mono:true)
                            .fixedSize().frame(minWidth:55,alignment:.trailing)
                    }.padding(.vertical,4).contentShape(Rectangle())
                }.responsive(.link).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
