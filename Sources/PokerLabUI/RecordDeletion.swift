import SwiftUI
import Training

struct RecordDeletion: Identifiable {
    enum Target { case rounds(Set<String>), deals(Set<String>), hands(Set<String>) }
    let id = UUID()
    let title: String
    let detail: String
    let target: Target

    static func rounds(_ items:[Session]) -> Self {
        let n = items.reduce(0) { $0 + $1.recordIDs.count }
        let label = items.count == 1 ? items[0].mode.displayName+" · "+items[0].created.formatted() : "\(items.count) 轮已完成的训练"
        return Self(title:n == 1 ? "删除这条复盘？" : "删除 \(n) 条训练记录？",
                    detail:"\(label)\n将删除整轮作答和相关复习项，并按剩余记录更新进度和星级。未答完的练习、笔记和个人牌谱会保留。",
                    target:.rounds(Set(items.map(\.id))))
    }
}

extension Workspace {
    func removeRecords(_ request:RecordDeletion) {
        var updated = user
        do {
            switch request.target {
            case .rounds(let ids): try updated.deleteRounds(ids)
            case .deals(let ids): updated.lab.removeAll { ids.contains($0.id) }
            case .hands(let ids): updated.hands = updated.hands.filter { !ids.contains($0.key) }
            }
            try updated.validate(catalog:catalog)
            try store.save(updated)
            user = updated
            pages.removeAll { page in
                switch page {
                case .record(let id): return updated.attempts[id] == nil
                case .report(let id),.play(let id): return updated.sessions[id] == nil
                default: return false
                }
            }
            if let linked = historyFilter.linked {
                let kept = linked.intersection(updated.attempts.keys)
                historyFilter.linked = kept.isEmpty ? nil : kept
            }
            toast("已删除")
        } catch { self.error = error.localizedDescription }
    }
}

struct DeleteRecordSheet: View {
    @EnvironmentObject var app:Workspace
    let request:RecordDeletion
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Subhead(request.title)
            Text(request.detail).type(14).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
            Caption("删除后无法撤销。已有的备份文件不受影响。")
            Hairline()
            HStack {
                Button("取消") { app.deletion = nil }.block(.link).keyboardShortcut(.cancelAction)
                Spacer()
                Button("确认删除") {
                    app.deletion = nil
                    app.removeRecords(request)
                }.block(.dark)
            }
        }.padding(24).frame(width:432).foregroundStyle(Color.ink).background(Color.paper)
    }
}

struct HistoryCleanup: View {
    @EnvironmentObject var app:Workspace
    var body:some View {
        let rounds = app.user.sessions.values.filter { $0.mayDeleteRecords && !$0.recordIDs.isEmpty }
        let deals = app.user.lab, hands = app.user.hands
        VStack(alignment:.leading,spacing:10) {
            Subhead("清理记录")
            Text("保留未答完的练习、收藏和笔记。可先导出备份。").captionPL()
            Flow(spacing:16) {
                Button("清理训练复盘") { app.deletion = .rounds(rounds) }
                    .disabled(rounds.isEmpty)
                Button("清空随机牌局") {
                    app.deletion = RecordDeletion(title:"删除全部 \(deals.count) 条随机牌局？",detail:"仅删除随机训练的标记和作答。",target:.deals(Set(deals.map(\.id))))
                }.disabled(deals.isEmpty)
                Button("清空个人牌谱") {
                    app.deletion = RecordDeletion(title:"删除全部 \(hands.count) 份个人牌谱？",detail:"将同时删除牌谱内的行动记录和笔记。",target:.hands(Set(hands.keys)))
                }.disabled(hands.isEmpty)
            }.block(.edge,small:true)
        }
    }
}
