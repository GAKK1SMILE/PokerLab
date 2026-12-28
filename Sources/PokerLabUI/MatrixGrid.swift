import SwiftUI
import PokerCore

struct HandGrid: View {
    var eligible: Set<String> = Set(Cards.grid)
    var chosen: Set<String> = []
    var weights: [String:Double] = [:]
    var hints: Set<String> = []
    var extras: Set<String> = []
    var inspector: MatrixInspection? = nil
    var paint: (([String],Bool) -> Void)? = nil
    var width: CGFloat
    var select: (String)->Void

    var body: some View {
        let layout = HandGridLayout(width:width)
        if let inspector {
            grid(layout)
                .overlay {
                    if let paint {
                        MatrixBrush(layout:layout,chosen:chosen,eligible:eligible,inspector:inspector,paint:paint)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    #if DEBUG
                    if Self.scriptedPointer { return }
                    #endif
                    switch phase {
                    case .active(let point): inspector.hover(layout.name(at:point))
                    case .ended: inspector.hover(nil)
                    }
                }
                .overlay { MatrixCursor(inspector:inspector,layout:layout).allowsHitTesting(false) }
                .onDisappear { inspector.hover(nil) }
        } else { grid(layout) }
    }

    #if DEBUG
    /// The scripted test drives MatrixInspection itself. A stationary OS
    /// pointer can otherwise replace the requested cell on window resize.
    private static let scriptedPointer = CommandLine.arguments.contains("--inspect-ui") &&
        ProcessInfo.processInfo.environment["POKERLAB_MATRIX_CHECK"] == "1"
    #endif

    private func grid(_ layout:HandGridLayout) -> some View {
        let cell = layout.cell
        return LazyVGrid(columns:Array(repeating:GridItem(.fixed(cell),spacing:HandGridLayout.gap),count:13),spacing:HandGridLayout.gap) {
            ForEach(Cards.grid,id:\.self) { name in
                let on = chosen.contains(name), active = eligible.contains(name)
                let unknown = !weights.isEmpty && weights[name] == nil
                let missed = hints.contains(name), extra = extras.contains(name)
                Button { select(name) } label: {
                    ZStack(alignment:.bottomLeading) {
                        Rectangle().fill(on ? Color.ink : active ? Color.wash : Color.paper)
                        if !on, let fraction = weights[name], fraction > 0 {
                            Rectangle().fill(Color.ink.opacity(0.18)).frame(width:cell*min(1,fraction))
                        }
                        Text(name).font(layout.font)
                            .foregroundStyle(on ? Color.paper : !active ? Color.quiet.opacity(0.45) : unknown ? Color.quiet : Color.ink)
                            .frame(width:cell,height:layout.row)
                        if missed || extra {
                            Image(systemName:missed ? "plus" : "minus")
                                .font(.system(size:9,weight:.bold))
                                .foregroundStyle(on ? Color.paper : Color.pip).padding(1)
                        } else if on {
                            Rectangle().fill(Color.paper).frame(width:5,height:2).padding(2).entrance(.marker)
                        }
                    }.frame(width:cell,height:layout.row)
                }.responsive(.cell).disabled(!active)
                    .accessibilityLabel(description(name,active:active,on:on))
                    .help(active ? "\(name)  ·  \(Cards.classes[name]?.count ?? 0) 个实体组合" : "当前节点未收录")
            }
        }.frame(width:width)
    }

    private func description(_ name:String,active:Bool,on:Bool) -> String {
        if !active { return name+"，未收录" }
        if inspector != nil && paint == nil { return name+"，点击固定或解除固定" }
        return name+(on ? "，已选" : "，未选")+(hints.contains(name) ? "，漏选" : extras.contains(name) ? "，多选" : "")
    }
}

/// A drag has a single polarity, decided by the first cell. Interpolate
/// across missed pointer samples so a fast sweep leaves no gaps.
private struct MatrixBrush: View {
    let layout: HandGridLayout
    let chosen: Set<String>
    let eligible: Set<String>
    let inspector: MatrixInspection
    let paint: ([String],Bool) -> Void
    @State private var selecting: Bool?
    @State private var previous: CGPoint?

    var body: some View {
        Rectangle().fill(Color.clear).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.local)
                .onChanged { event in
                    guard let name = layout.name(at:event.location), eligible.contains(name) else {
                        previous = nil
                        return
                    }
                    let marking = selecting ?? !chosen.contains(name)
                    if selecting == nil {
                        selecting = marking
                        if inspector.selection.isPinned { inspector.reset() }
                    }
                    let origin = previous ?? event.location
                    if previous != nil && layout.name(at:origin) == name { return }
                    previous = event.location
                    inspector.hover(name)
                    let path = layout.path(from:origin,to:event.location).filter { eligible.contains($0) }
                    paint(path,marking)
                }
                .onEnded { _ in selecting = nil; previous = nil })
    }
}
