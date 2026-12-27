import SwiftUI
import PokerCore
import Training

/// Only the cursor and inspector observe this state. Moving from one hand
/// to another must not rebuild 169 buttons or modify a practice selection.
@MainActor final class MatrixInspection: ObservableObject {
    @Published private(set) var selection = StartingHandSelection()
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
            Group {
                if state.isPinned {
                    Text(name).font(layout.font).foregroundStyle(Color.paper)
                        .frame(width:rect.width,height:rect.height).background(Color.ink)
                } else {
                    Rectangle().strokeBorder(Color.ink,lineWidth:1.5)
                        .frame(width:rect.width,height:rect.height)
                }
            }
            .position(x:rect.midX,y:rect.midY)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct MatrixReadout: View {
    @EnvironmentObject private var app: Workspace
    @ObservedObject var inspector: MatrixInspection
    @AppStorage("PL.zoom") private var zoom = 1.0
    let available: CGFloat
    var body:some View {
        let state = inspector.selection, hand = state.hand
        let combos = Cards.classes[hand.name] ?? []
        let compact = available/zoom < 325
        let size:CGFloat = compact ? 60:73
        VStack(alignment:.leading,spacing:compact ? 12:18) {
            HStack(spacing:compact ? 17:24) {
                // Update both faces and the label in the same transaction.
                // A delayed deal animation would trail a fast pointer.
                HStack(spacing:7) {
                    ForEach(hand.displayCards.indices,id:\.self) { i in
                        CardFace(index:hand.displayCards[i],w:size)
                    }
                }
                VStack(alignment:.leading,spacing:8) {
                    Text(hand.name).type(compact ? 25:30,.semibold,mono:true).fixedSize()
                    status(state).type(12,.medium).foregroundStyle(Color.quiet).fixedSize()
                }
            }
            HStack(spacing:14) {
                Button("重新抽牌") { inspector.redraw() }.block(.dark,small:compact)
                if state.isPinned {
                    Button("解除固定") { inspector.reset() }.block(.link,small:compact)
                }
            }
            Text(state.isPinned ? "点其他格换牌，再点本格解除。" : "悬停预览，点击固定，移出还原。")
                .captionPL().lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            Hairline()
            HStack(alignment:.firstTextBaseline,spacing:12) {
                Text("\(combos.count) 个实体组合").type(16,.medium)
                Spacer(minLength:0)
                let share = pct(Double(combos.count)/1326,3)
                Text(compact ? share:"占 1,326 组的 "+share).captionPL(true).fixedSize()
                    .accessibilityLabel("占全部起手牌的 "+share)
            }
            Flow(spacing:compact ? 6:10,line:compact ? 6:9) {
                ForEach(combos,id:\.key) { combo in
                    let chosen = combo == hand
                    Button { inspector.pin(combo) } label: {
                        HStack(spacing:compact ? 3:5) {
                            ForEach(combo.displayCards,id:\.self) { c in
                                Text(Cards.label(c)).type(compact ? 14:15,.medium,mono:true)
                                    .foregroundStyle([1,2].contains(c/13) ? Color.pip:Color.ink)
                            }
                        }.fixedSize().padding(.horizontal,compact ? 4:6).padding(.vertical,6)
                            .overlay { Rectangle().strokeBorder(chosen ? Color.ink:Color.clear,lineWidth:1) }
                            .contentShape(Rectangle())
                    }.responsive(.cell).help("固定 "+Cards.show(combo.displayCards))
                        .accessibilityAddTraits(chosen ? .isSelected:[])
                }
            }
            Button("去练开池频率 ↗") { app.go(.level("B104")) }.block(.link)
        }.frameLeft()
    }
    @ViewBuilder private func status(_ state:StartingHandSelection) -> some View {
        switch state.display {
        case .drawn: Text("随机抽牌")
        case .preview: Text("预览")
        case .pinned: Label("已固定",systemImage:"pin.fill")
        }
    }
}
