import SwiftUI
import Training

struct SessionCounter: View {
    let session: Session
    @Environment(\.pokerMotion) private var motion
    var body: some View {
        let count = session.problems.count
        HStack(spacing:16) {
            Text(session.mode.displayName).type(15,.medium)
            if count > 1 {
                HStack(spacing:3) {
                    ForEach(0..<min(20,count),id:\.self) { i in
                        Rectangle().fill(i < session.recordIDs.count ? Color.ink : i == session.index ? Color.quiet : Color.rule)
                            .frame(height:3)
                    }
                }.frame(width:min(134,CGFloat(count)*22)).accessibilityHidden(true)
                    .animation(motion ? .easeOut(duration:0.2) : nil,value:session.index)
                Caption("\(session.index+1) / \(count)")
            }
        }.fixedSize().accessibilityElement(children:.combine)
    }
}

/// Keep the action and the progress of a long exercise available while the
/// question and its inputs scroll. The saved draft remains the sole source of truth.
struct SessionBar: View {
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let s: Session
    let width: CGFloat
    private var q: Exercise { s.current }
    private var replaying: Bool { !s.feedback && s.draft.frame < q.maximumFrame }
    private var allowPracticeActions: Bool { s.feedback || [.practice,.quick,.variant,.retry].contains(s.mode) }
    private var narrow:Bool { width/zoom < 925 }
    private var submitTitle:String {
        s.immediate ? "提交并看解析  ↵" : s.index+1 == s.problems.count ? "提交并复盘  ↵" : "提交，下一手  ↵"
    }
    var body: some View {
        let status = s.readiness
        VStack(spacing:0) {
            Hairline()
            if narrow && !replaying && !s.feedback {
                statusLine(status).frameLeft().padding(.top,8)
            }
            HStack(spacing:narrow ? 12:17) {
                if !s.feedback && q.maximumFrame > 0 {
                    Button("← 前一步") { app.draft(\.frame,s.draft.frame-1) }
                        .block(.link,small:true).disabled(s.draft.frame == 0 || app.busy)
                }
                if replaying {
                    Caption("回放 \(s.draft.frame+1) / \(q.frames.count)")
                    Spacer()
                    Button("下一步 →") { app.draft(\.frame,s.draft.frame+1) }.block(.dark)
                } else {
                    if allowPracticeActions { alternatives }
                    else if s.mode == .ten {
                        Toggle("高信心标记",isOn:Binding(get:{s.draft.confidence == .high},set:{app.draft(\.confidence,$0 ? .high : .none)}))
                            .toggleStyle(.checkbox).type(14)
                    }
                    if width/zoom < 890 {
                        Button(s.feedback ? "看解析 ↓" : "去作答 ↓") { app.scroll.send(.answers) }.block(.link,small:true)
                    }
                    Spacer(minLength:0)
                    if !narrow && !s.feedback { statusLine(status) }
                    if !s.feedback && s.mode != .ten { confidence }
                    if s.feedback {
                        if s.hasNextLessonAction {
                            Button("再练本关") { app.next(s.id,repeatLevel:true) }.block(.link,small:narrow)
                            Button(app.nextLabel(s.level)) { app.next(s.id) }.block(.dark,small:narrow)
                                .help(app.course.neighbor(of:s.level,offset:1)?.title ?? "回到图录")
                        } else {
                            Button(s.index+1 == s.problems.count && s.mode.canFinishEarly ? "查看本轮复盘":"下一手 →") {
                                app.next(s.id)
                            }.block(.dark)
                        }
                    } else {
                        Button(app.busy ? "处理中…" : submitTitle) {
                            app.submit(s.submissionID)
                        }.block(status.canSubmit ? .dark:.edge,small:narrow)
                            .fixedSize().disabled(app.busy)
                            .help(status.first.map { "定位未完成项　"+$0.message } ?? "提交当前作答")
                            .accessibilityHint(status.first.map { "跳转至"+$0.message } ?? "提交当前作答")
                    }
                }
            }.padding(.vertical,11)
        }.frame(width:width).background(Color.paper)
    }
    @ViewBuilder private func statusLine(_ status:AnswerReadiness) -> some View {
        if let item = status.first {
            Button { app.locateMissing(s.submissionID) } label: {
                HStack(spacing:8) {
                    Text("还差 \(status.pending.count) 项").type(13,.medium).fixedSize()
                    Text(item.title).captionPL().lineLimit(1).truncationMode(.middle)
                    Text(item.instruction).type(13,.medium).fixedSize()
                    Image(systemName:"scope").font(.system(size:14))
                }.contentShape(Rectangle())
            }.responsive(.link).help("定位 "+item.message)
                .accessibilityLabel("还差 \(status.pending.count) 项，前往"+item.message)
        } else if status.unselectedSets > 0 {
            Text("\(status.unselectedSets) 项未选，将按空集提交").captionPL()
        } else if !s.immediate {
            Text("已填完，整轮结束后复盘").captionPL()
        } else {
            Text("输入已齐").captionPL()
        }
    }
    @ViewBuilder private var alternatives: some View {
        if !narrow {
            Button("换一个条件") { app.replay(q,variant:true) }.block(.link)
            Button("原题重做") { app.replay(q,variant:false) }.block(.link)
            if !s.feedback { Button("跳过") { app.submit(s.submissionID,skip:true) }.block(.muted) }
        } else {
            Menu("练习操作") {
                Button("换一个条件") { app.replay(q,variant:true) }
                Button("原题重做") { app.replay(q,variant:false) }
                if !s.feedback { Button("跳过") { app.submit(s.submissionID,skip:true) } }
            }.fixedSize()
        }
    }
    private var confidence: some View {
        Menu {
            Picker("信心",selection:Binding(get:{s.draft.confidence},set:{app.draft(\.confidence,$0)})) {
                ForEach(Confidence.allCases,id:\.self) { conf in Text(conf.rawValue).tag(conf) }
            }.pickerStyle(.inline)
        } label: {
            HStack(spacing:7) {
                Text("信心 · "+s.draft.confidence.rawValue).type(13)
                Image(systemName:"chevron.down").font(.system(size:10))
            }.foregroundStyle(s.draft.confidence == .none ? Color.quiet : Color.ink)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("信心，选填").accessibilityValue(s.draft.confidence.rawValue)
    }
}
