import SwiftUI
import Content
import Training
import PokerCore

struct QuestionBody: View {
    let q: Exercise
    var frame: Int
    var selection: CardSelection? = nil
    var body: some View {
        let current = q.frames.indices.contains(frame) ? q.frames[frame] : nil
        let board = current?.board ?? q.board
        VStack(alignment:.leading,spacing:17) {
            Text(q.condition).reading().textSelection(.enabled)
            if !board.isEmpty { display(board,width:66,slots:5) }
            if !q.hero.isEmpty || !q.other.isEmpty || !q.dead.isEmpty {
                Flow(spacing:20) {
                    if !q.hero.isEmpty { cards("你的手牌",q.hero) }
                    if !q.other.isEmpty { cards("对手明牌",q.other) }
                    if !q.dead.isEmpty { cards("已知死牌",q.dead) }
                }
            }
            if let current {
                ReplayProgress(total:q.frames.count,index:frame)
                if frame > 0 {
                    VStack(alignment:.leading,spacing:8) {
                        ForEach(0..<frame,id:\.self) { i in
                            Text(q.frames[i].title+"　"+q.frames[i].text).type(13).lineSpacing(4).foregroundStyle(Color.quiet)
                        }
                    }
                }
                Caption("回放 \(frame+1) / \(q.frames.count)　\(current.title)")
                Text(current.text).reading().entrance(.frame).id(frame)
            }
            if frame == q.maximumFrame {
                ForEach(q.lines.indices,id:\.self) { i in Text(q.lines[i]).type(15).lineSpacing(5).textSelection(.enabled) }
                if !q.columns.isEmpty { MiniTable(columns:q.columns,rows:q.rows) }
            }
        }.frameLeft()
    }
    @ViewBuilder private func display(_ cards:[Int],width:CGFloat,slots:Int = 0) -> some View {
        if let selection, selection.allows(cards) {
            HStack(spacing:width*0.105) {
                ForEach(cards,id:\.self) { card in selection.button(card,width:width,large:true) }
            }
        } else { CardRow(cards,width,slots:slots) }
    }
    func cards(_ title: String, _ cards: [Int]) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Caption(title)
            if cards.count <= 4 { display(cards,width:50) } else { Text(Cards.show(cards)).type(15,mono:true) }
        }.fixedSize()
    }
}
struct Resolution: View {
    let q: Exercise
    let record: Attempt?
    @State private var reveal = false
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            if let a = record {
                Subhead(a.skipped ? "已跳过" : a.evaluation.correct ? "结论正确" : "再看关键一步")
                if a.draft.hinted { Caption("有提示 · 不计入独立首答") }
            }
            ForEach(q.fields.indices,id:\.self) { i in
                let f = q.fields[i]
                VStack(alignment:.leading,spacing:5) {
                    Text(f.title).type(14,.medium)
                    if let a = record, !a.skipped {
                        let actual = a.draft.input(i)
                        Text("你的答案　"+f.formattedInput(actual))
                            .type(14).foregroundStyle(Color.quiet).textSelection(.enabled)
                    }
                    Text((record.map { !$0.skipped && $0.evaluation.fields[i] ? "✓  " : "核对　" } ?? "")+f.answer)
                        .type(15,.medium).textSelection(.enabled)
                }
            }
            if let a = record, !a.skipped {
                if let good = a.evaluation.reason {
                    Text((good ? "✓  依据正确" : "依据需调整")+"　"+a.draft.reason).type(14).lineSpacing(4)
                } else { Caption("未填依据，不推测错因。") }
            }
            Hairline()
            Text(q.reason).type(16,.semibold).lineSpacing(5)
            ForEach(q.steps.indices,id:\.self) { i in
                HStack(alignment:.firstTextBaseline,spacing:13) {
                    Caption(String(format:"%02d",i+1))
                    Text(q.steps[i]).type(15).lineSpacing(5).textSelection(.enabled).frameLeft()
                }
            }
            if !q.actionEV.isEmpty {
                ForEach(q.actionEV.keys.sorted(),id:\.self) { a in LineItem(a+" EV",signed(q.actionEV[a]!)) }
            }
            Text("常见误判　“"+q.pitfall+"”。").type(14).foregroundStyle(Color.quiet).lineSpacing(4)
            if let text = q.showdown { Fold("返回原牌局看摊牌",open:$reveal) { Text(text).reading() } }
            if let note = record?.draft.note, !note.isEmpty { Text("当时的笔记　"+note).reading() }
            Caption("对照练习  /  "+q.variation)
        }.frameLeft()
    }
}
struct PlayPage: View {
    @EnvironmentObject var app: Workspace
    let s: Session, width: CGFloat
    @State private var hint = false
    @State private var showReason = false
    @State private var notes = false
    @State private var abandon = false
    @State private var extended = false
    @AppStorage("PL.zoom") var zoom = 1.0
    var q: Exercise { s.current }
    var isChallenge: Bool { s.mode == .challenge }
    var requireBasis: Bool { s.requiresReason }
    private var cardSelection:CardSelection? {
        guard !s.feedback,s.draft.frame == q.maximumFrame,
              let i = q.fields.indices.first(where:{ q.fields[$0].kind == .cards && (q.contrast == nil || $0 < q.fields.count-1) }) else { return nil }
        return CardSelection(field:q.entryField(i),input:s.draft.input(i)) {
            app.toggleAnswer($0,field:i,token:s.submissionID)
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:22) {
            HStack(spacing:18) {
                SessionCounter(session:s)
                if q.transfer { Caption("迁移题") }
                if s.draft.hinted { Caption("已看提示"+(isChallenge ? " · 另补新题" : "")) }
                Spacer()
                Tool(s.draft.flagged ? "flag.fill" : "flag",s.draft.flagged ? "已标记，按 M 取消" : "标记  M") { app.mark() }
                Button("暂停") { app.back() }.block(.link)
                if isChallenge { Button("放弃本轮") { abandon = true }.block(.muted) }
                if s.mode.canFinishEarly { Button("结束并复盘") { app.end(s) }.block(.edge,small:true) }
            }
            Hairline()
            Rail(width,portion:0.45,pinTable:true) {
                VStack(alignment:.leading,spacing:19) {
                    Caption("\(q.levelID)  /  \(q.street)  /  \(q.variant ? "变式" : "训练")")
                    Heading(q.title).entrance(.frame)
                    QuestionBody(q:q,frame:s.draft.frame,selection:cardSelection)
                    Hairline()
                    if let note = q.variantNote { Text(note).captionPL() }
                    Text(q.basis).captionPL().lineSpacing(4)
                    if let l = app.catalog.level(q.levelID) {
                        Fold("本关概念\(isChallenge && !s.feedback ? " · 查看将记为有提示" : "")",open:$extended) {
                            LessonTerms(level:l,terms:l.conceptIds.compactMap(app.catalog.concept),concise:true)
                        }
                    }
                    Caption("种子 \(q.seed)")
                }
            } side: {
                if s.feedback {
                    Resolution(q:q,record:s.recordIDs.last.flatMap { app.user.attempts[$0] }).entrance(.feedback).id(ScrollTarget.answers.rawValue)
                } else if s.draft.frame < q.maximumFrame {
                    VStack(alignment:.leading,spacing:14) { Subhead("先还原行动过程"); Text("用左右方向键逐步查看，到达决策点后作答。").reading() }
                } else { form.id(ScrollTarget.answers.rawValue) }
            }
        }.confirmationDialog("放弃本轮挑战？已提交的记录会保留，本轮不计星级。",isPresented:$abandon) {
            Button("放弃本轮",role:.destructive) { app.end(s,abandon:true) }
            Button("继续挑战",role:.cancel) {}
        }
    }
    var form: some View {
        let status = s.readiness
        return VStack(alignment:.leading,spacing:19) {
            HStack {
                Subhead("你的判断")
                if let issue = status.first {
                    Button("还差 \(status.pending.count) 项") { app.locateMissing(s.submissionID) }
                        .block(.muted,small:true).help(issue.message)
                }
                Spacer()
                if s.mode != .ten {
                    Button(hint ? "收起提示" : "看提示") {
                        hint.toggle()
                        if hint { app.draft(\.hinted,true) }
                    }.block(.muted,small:true)
                }
            }
            if hint { Text(q.hint).type(14).lineSpacing(5).padding(12).frameLeft().background(Color.wash).entrance(.feedback) }
            ForEach(q.fields.indices,id:\.self) { i in
                if i == q.fields.count-1, let changed = q.contrast {
                    ContrastView(q:q,changed:changed)
                }
                let board = i == q.fields.count-1 ? q.contrast?.board ?? q.board:q.board
                FieldEditor(f:q.entryField(i),index:i,input:s.draft.input(i),available:width < 890*zoom ? width : width*0.45-30,
                            token:s.submissionID,board:board).id(AnswerTarget.field(i))
            }
            if q.fields.contains(where: { $0.kind == .number || $0.kind == .slider }) {
                Caption(q.fields.contains { $0.unit == "%" } ? "按题面单位填写，百分比可以写 25 或 25%。":"按题面单位填写，计算结果可保留两位小数。")
            }
            Hairline()
            if requireBasis || showReason || !s.draft.reason.isEmpty {
                let required = requireBasis && !q.reasonOptions.contains(s.draft.reason)
                let pointHere = required && app.answerJump?.token == s.submissionID && app.answerJump?.target == .reason
                HStack {
                    Text(requireBasis ? "判断依据 · 必选":"判断依据 · 选填").type(15,.medium)
                    if pointHere { Label("请选一项",systemImage:"exclamationmark.circle").captionPL() }
                    Spacer()
                    if !requireBasis && !s.draft.reason.isEmpty {
                        Button("清空") { app.draft(\.reason,"") }.block(.muted,small:true)
                    }
                }.id(AnswerTarget.reason)
                ForEach(q.reasonOptions,id:\.self) { option in
                    Button { app.draft(\.reason,option) } label: {
                        HStack(alignment:.firstTextBaseline,spacing:9) {
                            Image(systemName:s.draft.reason == option ? "largecircle.fill.circle" : "circle")
                            Text(option).type(14).lineSpacing(3).frameLeft()
                        }.contentShape(Rectangle())
                    }.responsive().accessibilityAddTraits(s.draft.reason == option ? .isSelected:[])
                }
            } else if s.mode != .ten { Button("＋  添加判断依据（选填）") { showReason = true }.block(.link) }
            if s.mode == .ten {
                Caption("只记录本手选择与标记，结束后统一复盘。")
            } else if notes || !s.draft.note.isEmpty || q.transfer || q.routeID != nil {
                TextField("记录前提与自己的思路（选填）",text:Binding(get:{s.draft.note},set:{app.draft(\.note,$0)}),axis:.vertical).lineBox().lineLimit(2...6)
            } else {
                Button { notes = true } label: { Label("添加笔记",systemImage:"square.and.pencil") }.block(.muted,small:true)
            }
        }
    }
}

struct ContrastView: View {
    let q: Exercise, changed: Contrast
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            Hairline()
            Caption("迁移  /  只换一个条件")
            Text(q.variation).type(16,.semibold).lineSpacing(4)
            if changed.condition != q.condition { Text(changed.condition).type(15).lineSpacing(5) }
            let before = q.frames.last?.board ?? q.board
            if changed.board != before { CardRow(changed.board,48) }
            if changed.hero != q.hero { Text("新手牌　"+Cards.show(changed.hero)).type(15,mono:true) }
            if changed.other != q.other { Text("明牌　"+Cards.show(changed.other)).type(15,mono:true) }
            if changed.dead != q.dead { Text("死牌　"+Cards.show(changed.dead)).type(15,mono:true) }
            ForEach(changed.lines.indices,id:\.self) { i in
                if !q.lines.contains(changed.lines[i]) {
                    Text(changed.lines[i]).type(14).lineSpacing(4).textSelection(.enabled)
                }
            }
            if !changed.columns.isEmpty && (changed.rows != q.rows || changed.columns != q.columns) {
                MiniTable(columns:changed.columns,rows:changed.rows)
            }
        }
    }
}
