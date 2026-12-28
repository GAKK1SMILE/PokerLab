import SwiftUI
import AppKit
import Storage
import Content
import PokerCore
import Training

public struct PokerLabWindow: View {
    @State private var model: Workspace?
    @State private var failure: String?
    @AppStorage("PL.theme") private var theme = 1
    public init() {}
    public var body: some View {
        Group {
            if let model {
                Shell().environmentObject(model).environmentObject(model.table)
                    .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in model.persist() }
            } else if let failure {
                VStack(alignment:.leading,spacing:20) {
                    Heading("无法打开本地学习档案")
                    Text(failure).reading().textSelection(.enabled)
                    Text("原库保持不变。请检查数据目录权限、磁盘空间和版本。").reading()
                    Button("打开数据目录") { NSWorkspace.shared.open(LocalStore.defaultDirectory) }.block()
                    Button("重试") { load() }.block(.dark)
                }.padding(40)
            } else { ProgressView("正在打开课程…").task { load() } }
        }
        .modifier(MotionPolicy())
        .frame(minWidth:870,minHeight:610)
        .environment(\.locale,Locale(identifier:"zh-Hans"))
        .preferredColorScheme(theme == 0 ? nil : theme == 1 ? .light : .dark)
    }
    @MainActor private func load() {
        do {
            #if DEBUG
            let inspect = CommandLine.arguments.contains("--inspect-ui")
            model = try Workspace(memory:inspect)
            if inspect, let model { Task { await PreviewChecks.run(model) } }
            #else
            model = try Workspace()
            #endif
        } catch { failure = error.localizedDescription }
    }
}

struct Shell: View {
    @EnvironmentObject var app: Workspace
    @EnvironmentObject private var table: TableModel
    @AppStorage("PL.zoom") var zoom = 1.0
    @Environment(\.pokerMotion) var motion
    @FocusState private var focus: Bool
    var atTable: Bool { app.page == .lab && app.selectedLab == .sixMax }
    var body: some View {
        GeometryReader { geo in
            let width = min(1340,geo.size.width - max(64,geo.size.width*0.092))
            VStack(spacing:0) {
                MainBar(width:geo.size.width).frame(height:58)
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment:.leading,spacing:21) {
                            if app.page.isReviewHome { ReviewBar() }
                            bodyPage(width,geo.size.height-94).entrance(.screen)
                        }.frame(width:width,alignment:.leading)
                            .padding(.top,app.page == .gallery ? 0 : 14).padding(.bottom,atTable ? 0 : 32)
                            .frame(maxWidth:.infinity,alignment:.top)
                            .id("pageTop")
                    }.coordinateSpace(name:"poker-content").id(app.page)
                    .scrollPosition(id:scrollID,anchor:.top)
                    .onChange(of:app.session?.submissionID) { old,new in
                        if old != nil && new != nil { reader.scrollTo("pageTop",anchor:.top) }
                    }
                    .onChange(of:app.session?.feedback) { before,now in
                        if before == false && now == true { reader.scrollTo("pageTop",anchor:.top) }
                    }
                    .onChange(of:app.selectedLab) { _,_ in if app.page == .lab { reader.scrollTo("pageTop",anchor:.top) } }
                    .onChange(of:app.scrollToken) { _,_ in reader.scrollTo("pageTop",anchor:.top) }
                    .onChange(of:app.answerJump) { _,jump in
                        guard let jump, app.session?.submissionID == jump.token else { return }
                        withAnimation(motion ? .easeInOut(duration:0.22) : nil) {
                            let anchor:UnitPoint
                            switch jump.target {
                            case .weight,.reason: anchor = .center
                            default: anchor = .top
                            }
                            reader.scrollTo(jump.target,anchor:anchor)
                        }
                    }
                    .onChange(of:app.answerToken) { _,_ in
                        withAnimation(motion ? .easeInOut(duration:0.24) : nil) { reader.scrollTo("answers",anchor:.top) }
                    }
                    .onChange(of:app.polarToken) { _,_ in reader.scrollTo("polar",anchor:.top) }
                    .onChange(of:app.derivationToken) { _,_ in reader.scrollTo("derivation",anchor:.top) }
                    .onChange(of:app.runoutToken) { _,_ in
                        withAnimation(motion ? .easeInOut(duration:0.25) : nil) { reader.scrollTo("runouts",anchor:.top) }
                    }
                    .onChange(of:table.expanded) { _,open in
                        if open && app.page == .lab && app.selectedLab == .deal && !table.concealed {
                            withAnimation(motion ? .easeInOut(duration:0.27) : nil) { reader.scrollTo("derivation",anchor:.top) }
                        }
                    }
                    .onChange(of:app.table.deal.board) { _,_ in if app.page == .lab { reader.scrollTo("pageTop",anchor:.top) } }
                }
                if atTable { SixMaxDock(model:app.sixMax,width:width,windowHeight:geo.size.height) }
                if app.page == .mix { MixDock().frame(width:width) }
                if let s = app.session, s.isActive { SessionBar(s:s,width:width) }
                HStack {
                    Caption(footer)
                    Spacer()
                    if app.busy { HStack { ProgressView().controlSize(.mini); Caption("生成题面…") } }
                    else if let text = app.notice { Text(text).captionPL().entrance(.feedback).id(text) }
                    #if DEBUG
                    if CommandLine.arguments.contains("--inspect-ui"), ProcessInfo.processInfo.environment["POKERLAB_INSPECTION"] == nil {
                        Caption("QA 测试窗口 · 退出后不保留记录")
                    }
                    #endif
                }.frame(height:36).padding(.horizontal,34)
            }.frame(width:geo.size.width,height:geo.size.height)
        }.background(Color.paper).foregroundStyle(Color.ink).tint(Color.ink)
        .focusable().focusEffectDisabled().focused($focus)
        .onAppear { focus = true }
        .onChange(of:app.page) { _,next in if next != .search { focus = true } }
        .onKeyPress(phases:.down) { key in handle(key) }
        .background {
            Group {
                Button("搜索") { app.search() }.keyboardShortcut("k",modifiers:.command)
                Button("设置") { app.go(.settings) }.keyboardShortcut(",",modifiers:.command)
            }.hidden()
        }
        .modifier(SixMaxPanelLayer(model:app.sixMax,active:atTable))
        .sheet(item:$app.panel) { p in PanelView(panel:p).environmentObject(app).environmentObject(app.table) }
        .alert("PokerLab",isPresented:Binding(get:{app.error != nil},set:{ if !$0 { app.error = nil } })) {
            Button("好",role:.cancel) { app.error = nil }
        } message: { Text(app.error ?? "") }
    }
    var scrollID: Binding<String?> {
        let p = app.page
        return Binding(get:{app.scrollPositions[p]},set:{ value in if let value { app.scrollPositions[p] = value } })
    }
    var footer: String {
        switch app.page {
        case .lab where app.selectedLab == .deal: return "N 换整局   /   空格 计算过程   /   M 标记"
        case .lab where atTable: return "F 弃牌   /   C 过牌或跟注   /   M 存牌谱   /   N 下一手"
        case .lab: return "悬停查看组合   /   Esc 解除固定"
        case .gallery: return "⌘ K  搜索关卡或概念"
        case .chapter: return "⌘ K  搜索   /   Esc  回到图录"
        case .level: return motion ? "← → 图解   /   P 播放或暂停   /   Esc 返回" : "← → 图解   /   Esc 返回"
        case .play:
            if let s = app.session,s.feedback && s.hasNextLessonAction {
                return "回车  "+app.nextLabel(s.level)+"   /   Esc  返回本关"
            }
            return "M 标记   /   ← → 回放   /   Esc 返回"
        default: return "⌘ K  搜索   /   Esc  返回"
        }
    }
    @ViewBuilder func bodyPage(_ w: CGFloat,_ h: CGFloat) -> some View {
        switch app.page {
        case .lab: RandomLab(width:w,height:h)
        case .gallery: Gallery(width:w,height:h)
        case .chapter(let id): if let t = app.course.topic(id) { ChapterPage(topic:t,width:w) }
        case .mix: MixBuilder(width:w)
        case .search: LibrarySearch(width:w)
        case .level(let id): if let l = app.catalog.level(id) { LevelPage(l:l,width:w,height:h) }
        case .play(let id):
            if let s = app.user.sessions[id] {
                if s.isActive { PlayPage(s:s,width:w).id(s.submissionID) }
                else { ReportPage(s:s,width:w) }
            }
        case .report(let id): if let s = app.user.sessions[id] { ReportPage(s:s,width:w) }
        case .progress: ProgressPage(width:w)
        case .history: HistoryPage(width:w)
        case .record(let id): if let a = app.user.attempts[id], app.user.reviewable(a) { RecordPage(a:a,width:w) }
        case .settings: SettingsPage(width:w)
        case .hands: HandsPage()
        }
    }
    func handle(_ e: KeyPress) -> KeyPress.Result {
        if app.panel != nil || NSApp.keyWindow?.firstResponder is NSTextView || !e.modifiers.intersection([.command,.control,.option]).isEmpty { return .ignored }
        if atTable && app.sixMax.panel != nil {
            if e.key == .escape { app.sixMax.closePanel() }
            return .handled
        }
        if atTable && app.sixMax.reportRequest != nil { return .ignored }
        if atTable, let i = app.sixMax.replayStep {
            if e.key == .leftArrow { app.sixMax.review(i-1); return .handled }
            if e.key == .rightArrow { app.sixMax.review(i+1); return .handled }
            if e.key == .escape { app.sixMax.review(nil); return .handled }
        }
        if e.key == .escape {
            if app.page == .lab, app.selectedLab == .matrix, app.matrix.selection.isPinned {
                app.matrix.reset()
            } else { app.back() }
            return .handled
        }
        if atTable {
            switch e.characters.lowercased() {
            case "f": app.sixMax.play(.init(.fold)); return .handled
            case "c": app.sixMax.match(); return .handled
            case "n": app.sixMax.next(); return .handled
            default: break
            }
        }
        if e.characters.lowercased() == "m" { app.mark(); return .handled }
        if case .level = app.page {
            if e.key == .leftArrow { app.lessonCommands.send(.previous); return .handled }
            if e.key == .rightArrow { app.lessonCommands.send(.next); return .handled }
            if motion && e.characters.lowercased() == "p" { app.lessonCommands.send(.toggle); return .handled }
        }
        let table = app.table
        if app.page == .lab && app.selectedLab == .deal {
            if e.key == .space && !table.concealed { table.expanded.toggle(); return .handled }
            if e.characters.lowercased() == "n" { table.newDeal(); return .handled }
            if table.concealed && ["1","2"].contains(e.characters) { table.decide(e.characters == "1" ? .fold : .call); return .handled }
        }
        if e.key == .space {
            switch app.page {
            case .level,.record: app.expansionToken += 1; return .handled
            default: break
            }
        }
        if let s = app.session, s.isActive {
            if e.key == .return {
                if s.feedback { app.next(s.id) }
                else if s.draft.frame < s.current.maximumFrame { app.draft(\.frame,s.draft.frame+1) }
                else { app.submit(s.submissionID) }
                return .handled
            }
            guard !s.feedback, !app.busy else { return .ignored }
            if e.key == .leftArrow || e.key == .rightArrow {
                app.draft(\.frame,min(s.current.maximumFrame,max(0,s.draft.frame+(e.key == .leftArrow ? -1 : 1))))
                return .handled
            }
            if let i = Int(e.characters), let f = s.current.fields.first, f.options.indices.contains(i-1),
               [.single,.multiple,.ordered].contains(f.kind) || (f.kind == .cards && f.options.count <= 9),
               s.draft.frame == s.current.maximumFrame {
                app.toggleAnswer(f.options[i-1],field:0,token:s.submissionID)
                return .handled
            }
        }
        return .ignored
    }
}
