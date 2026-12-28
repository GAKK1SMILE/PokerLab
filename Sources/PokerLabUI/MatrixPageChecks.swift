#if DEBUG
import SwiftUI
import PokerCore
import Training

@MainActor enum MatrixPageChecks {
    static func run(_ app:Workspace,capture:(String,Int,Int) async throws->Void) async throws {
        let defaults = UserDefaults.standard
        let old = defaults.object(forKey:"PL.zoom")
        defer { defaults.set(old,forKey:"PL.zoom") }
        defaults.set(1.0,forKey:"PL.zoom")
        let inspector = app.matrix, state = inspector.ranges
        let chart = TeachingTable.button, original = app.user.imported
        defer {
            state.finish()
            state.clear()
            state.source(imported:false)
            state.drawing = false
            inspector.reset()
            app.user.imported = original
        }
        inspector.load(seed:172)
        inspector.toggle("AKo")
        guard inspector.selection.isPinned else { throw LabError("矩阵无法固定") }
        try await capture("matrix-unified",1232,800)
        let layout = HandGridLayout(width:599)
        let path = layout.path(from:CGPoint(x:layout.frame(0).midX,y:layout.frame(0).midY),
                               to:CGPoint(x:layout.frame(12).midX,y:layout.frame(12).midY))
        guard path == Array(Cards.grid.prefix(13)) else { throw LabError("快速描画漏格") }
        state.drawing = true
        inspector.reset()
        state.mark(path,true)
        state.mark(["AKo"],true)
        state.mark(["AA"],false)
        let draft = state.marks
        guard draft.count == 13 && state.count == 60 else { throw LabError("自绘组合数不一致") }
        state.begin(.drawing,table:chart)
        state.mark(["AKo","KK"],true)
        state.compare()
        guard state.missing.count == 12 && state.extras == ["KK"] else { throw LabError("自绘比对不准确") }
        try await capture("matrix-compare",1232,800)
        state.finish()
        state.drawing = false
        let test = TeachingTable(source:"混合频率示例",node:chart.node,actions:["加注","跟注","弃牌"],
                                  rows:["AA":[1,0,0],"JTs":[0.5,0.25,0.25],"72o":[0,0,1]])
        try test.validate()
        app.user.imported = test
        try await Task.sleep(for:.milliseconds(150))
        guard state.imported && state.draft == draft else { throw LabError("切换教学表时丢失自绘范围") }
        state.selectColumn(1)
        inspector.toggle("JTs")
        try await capture("matrix-imported",1232,800)
        state.begin(.table,table:test)
        state.mark(["JTs"],true)
        state.compare()
        guard state.missing.isEmpty && state.extras.isEmpty else { throw LabError("正频率复原错误") }
        state.finish()
        state.source(imported:false)
        guard state.column == 0 && state.marks == draft else { throw LabError("教学表练习覆盖自绘范围") }
        print("UNIFIED MATRIX CHECK COMPLETE")
    }
}
#endif
