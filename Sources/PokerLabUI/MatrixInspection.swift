import SwiftUI
import PokerCore
import Training

/// Only the cursor and inspector observe this state. Moving from one hand
/// to another must not rebuild 169 buttons or modify a practice selection.
@MainActor final class MatrixInspection: ObservableObject {
    @Published private(set) var selection = StartingHandSelection()
    let ranges = MatrixRanges()
    func hover(_ name:String?) {
        guard !selection.isPinned else { return }
        if case .preview(let pair) = selection.display, pair.name == name { return }
        if selection.display == .drawn && name == nil { return }
        selection.hover(name)
    }
    func toggle(_ name:String) { selection.toggle(name) }
    func pin(_ pair:Combo) { selection.pin(pair) }
    func reset() { selection.reset() }
    func redraw() { selection = StartingHandSelection() }
    #if DEBUG
    func load(seed:UInt32) { selection = StartingHandSelection(seed:seed) }
    #endif
}

struct HandGridLayout {
    let width: CGFloat
    static let gap: CGFloat = 2
    var cell: CGFloat { (width-12*Self.gap)/13 }
    var row: CGFloat { cell*0.88 }
    var height: CGFloat { row*13+12*Self.gap }
    var font: Font { .system(size:min(14,cell*0.33),weight:.medium,design:.monospaced) }
    func name(at point:CGPoint) -> String? {
        guard point.x>=0, point.y>=0, point.x<width, point.y<height else { return nil }
        // Split the narrow gutter at its midpoint to avoid flashing the
        // original hand each time the pointer crosses between cells.
        let x = Int((point.x+Self.gap/2)/(cell+Self.gap))
        let y = Int((point.y+Self.gap/2)/(row+Self.gap))
        return Cards.grid[y*13+x]
    }
    func path(from start:CGPoint,to end:CGPoint) -> [String] {
        let dx = end.x-start.x, dy = end.y-start.y
        let steps = max(1,Int(ceil(max(abs(dx),abs(dy))*2/row)))
        var names = [String]()
        for i in 0...steps {
            let t = CGFloat(i)/CGFloat(steps)
            let point = CGPoint(x:start.x+dx*t,y:start.y+dy*t)
            if let name = name(at:point), names.last != name { names.append(name) }
        }
        return names
    }
    func frame(_ index:Int) -> CGRect {
        CGRect(x:CGFloat(index%13)*(cell+Self.gap),y:CGFloat(index/13)*(row+Self.gap),
               width:cell,height:row)
    }
}

struct MatrixCursor: View {
    @ObservedObject var inspector: MatrixInspection
    let layout: HandGridLayout
    var body:some View {
        let state = inspector.selection
        let name = state.hand.name
        if let i = Cards.grid.firstIndex(of:name) {
            let rect = layout.frame(i)
            Rectangle().strokeBorder(Color.ink,lineWidth:state.isPinned ? 2.5:1.5)
                .overlay { Rectangle().strokeBorder(Color.paper,lineWidth:1).padding(state.isPinned ? 2.5:1.5) }
                .frame(width:rect.width,height:rect.height)
            .position(x:rect.midX,y:rect.midY)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct MatrixReadout: View {
    @ObservedObject var inspector: MatrixInspection
    @AppStorage("PL.zoom") private var zoom = 1.0
    let available: CGFloat
    let editing: Bool
    var body:some View {
        let state = inspector.selection, hand = state.hand
        let combos = Cards.classes[hand.name] ?? []
        let compact = available/zoom < 325
        let size = compact ? min(55,available*0.16) : 67
        // Reserve the largest class (12 combinations) so the teaching
        // controls do not move as the pointer crosses the diagonal.
        let columns = available/zoom < 202 ? 3 : 4
        let lines = CGFloat(12/columns)
        let comboHeight = lines * (ceil((compact ? 13 : 15)*zoom*1.3)+14)-4
        VStack(alignment:.leading,spacing:compact ? 8 : 12) {
            HStack(spacing:compact ? 10:18) {
                // Keep the suit pair and hand label in the same transaction.
                HStack(spacing:6) {
                    ForEach(hand.displayCards.indices,id:\.self) { i in
                        CardFace(index:hand.displayCards[i],w:size)
                    }
                }
                VStack(alignment:.leading,spacing:5) {
                    Text(hand.name).type(compact ? 23:27,.semibold,mono:true).fixedSize()
                    status(state).type(12,.medium).foregroundStyle(Color.quiet).fixedSize()
                }
                Spacer(minLength:0)
                if compact {
                    Tool("arrow.clockwise","重新抽牌") { inspector.redraw() }
                } else {
                    Button("重新抽牌") { inspector.redraw() }.block(.edge,small:true)
                }
            }
            HStack(spacing:8) {
                Text("\(combos.count) 个实体组合").type(14,.medium)
                Spacer(minLength:0)
                let share = pct(Double(combos.count)/1326,3)
                Text(compact ? share:"占 1,326 组的 "+share).captionPL(true).fixedSize()
                    .accessibilityLabel("占全部起手牌的 "+share)
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:0),spacing:4),count:columns),spacing:4) {
                ForEach(combos,id:\.key) { combo in
                    let chosen = combo == hand
                    Button { inspector.pin(combo) } label: {
                        HStack(spacing:compact ? 3:5) {
                            ForEach(combo.displayCards,id:\.self) { c in
                                Text(Cards.label(c)).type(compact ? 13:15,.medium,mono:true)
                                    .foregroundStyle([1,2].contains(c/13) ? Color.pip:Color.ink)
                            }
                        }.lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth:.infinity).padding(.vertical,5)
                            .overlay { Rectangle().strokeBorder(chosen ? Color.ink:Color.clear,lineWidth:1) }
                            .contentShape(Rectangle())
                    }.responsive(.cell).help("固定 "+Cards.show(combo.displayCards))
                        .accessibilityAddTraits(chosen ? .isSelected:[])
                }
            }.frame(minHeight:comboHeight,alignment:.top)
            Text(editing ? "悬停看牌 · 点按或拖动修改范围" :
                 state.isPinned ? "再点本格或按 Esc 解除固定" : "悬停预览 · 点格子或组合固定花色")
                .captionPL().lineSpacing(3).fixedSize(horizontal:false,vertical:true)
        }.frameLeft()
    }

    @ViewBuilder private func status(_ state:StartingHandSelection) -> some View {
        switch state.display {
        case .drawn: Text("随机抽牌")
        case .preview: Text("预览")
        case .pinned:
            Button { inspector.reset() } label: {
                Label("解除固定",systemImage:"pin.slash")
            }.responsive(.link)
        }
    }
}
