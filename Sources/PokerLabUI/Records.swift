import SwiftUI
import Content
import Training
import PokerCore

struct ReportPage: View {
    @EnvironmentObject var app: Workspace
    @State private var explanations: Set<String> = []
    let s: Session
    var body: some View {
        let rows = app.user.priority(s)
        let stars = Stars(rows)
        let groups = Dictionary(grouping:rows,by:\.levelID)
        let highLoss = app.user.lossLeaders(rows)
        VStack(alignment:.leading,spacing:20) {
            ViewThatFits(in:.horizontal) {
                HStack(spacing:22) { resultTitle(stars); Spacer(minLength:6); actions.fixedSize() }
                VStack(alignment:.leading,spacing:14) { resultTitle(stars); actions }
            }
            Hairline()
            if s.mode == .challenge { starSummary(stars) }
            else { results(rows) }
            if groups.count > 1 {
                Flow(spacing:18,line:6) {
                    Caption("按技能查看")
                    ForEach(groups.keys.sorted(),id:\.self) { id in
                        let attempts = groups[id] ?? []
                        let answered = attempts.filter { !$0.skipped }
                        Button("\(id)  \(answered.filter(\.evaluation.correct).count)/\(answered.count)") { app.history(attempts) }.block(.link,small:true)
                    }
                }
            }
            ForEach(highLoss) { a in
                Button("\(a.problem.evModel ?? "") · 本轮同模型内放弃收益最多的决策　\(a.levelID)　\(bb(a.evaluation.loss ?? 0)) ↗") {
                    app.go(.record(a.id))
                }.block(.link)
            }
            HStack(alignment:.firstTextBaseline,spacing:17) {
                Subhead("逐题复盘")
                Text("标记和高信心错题优先，编号为本轮原题序。").captionPL()
                Spacer(minLength:4)
                Button(explanations.isEmpty ? "展开全部推导" : "收起推导") {
                    explanations = explanations.isEmpty ? Set(rows.map(\.id)) : []
                }.block(.muted,small:true)
            }
            VStack(spacing:0) {
                Hairline()
                ForEach(rows) { record in reportLine(record) }
            }
        }
    }
    private func resultTitle(_ stars:Stars) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Caption(s.mode.displayName+"  /  "+s.created.formatted(date:.numeric,time:.shortened))
            Heading(s.mode == .challenge ? "本轮完成 · \(stars.total) 星" : "本轮复盘")
        }.fixedSize()
    }
    private var actions: some View {
        Flow(spacing:12) {
            if s.mode.canFinishEarly {
                Button("再来一轮") {
                    app.mixCount = s.problems.count; app.instant = s.immediate
                    app.start(s.problems.map(\.levelID),s.mode,fresh:true)
                }.block(.dark)
                Button("回到图录") { app.navigate(.gallery) }.block()
            } else if s.current.routeID != nil {
                Button("进入 "+s.level) { app.go(.level(s.level),root:true) }.block(.dark)
                Button("回到图录") { app.navigate(.gallery) }.block()
            } else {
                Button(app.nextLabel(s.level)) { app.step(from:s.level) }.block(.dark)
                Button("再练本关") { app.start([s.level],s.mode == .challenge ? .challenge:.practice,fresh:true) }.block()
                Button("本关讲解") { app.go(.level(s.level),root:true) }.block(.link)
            }
        }
    }
    private func starSummary(_ stars:Stars) -> some View {
        let names = ["结论正确","判断依据正确","迁移题独立双对"]
        let scores = [stars.answers,stars.reasons,stars.transfers]
        return VStack(alignment:.leading,spacing:12) {
            HStack(spacing:18) {
                ForEach(0..<3,id:\.self) { i in
                    if i > 0 { Rectangle().fill(Color.rule).frame(width:1,height:51) }
                    HStack(alignment:.top,spacing:12) {
                        Image(systemName:stars.earned[i] ? "star.fill" : "star")
                            .font(.system(size:16)).padding(.top,1).accessibilityLabel(stars.earned[i] ? "已获得" : "未获得")
                        VStack(alignment:.leading,spacing:6) {
                            Text(names[i]).type(14,.medium)
                            HStack(alignment:.firstTextBaseline,spacing:10) {
                                Text("\(scores[i]) / \(i == 2 ? 2 : 5)").type(19,.medium,mono:true)
                                Caption(i == 2 ? "需 2 题" : "需 4 题")
                            }
                        }.frameLeft()
                    }.entrance(.feedback,delay:Double(i)*0.065)
                }
            }
            let best = app.highestStars[s.level] ?? 0
            Caption("最高 \(best) 星  ·  掌握度 \(Competency(app.user.at(s.level)).label)  ·  星级按单轮记录")
        }
    }
    private func results(_ rows:[Attempt]) -> some View {
        let answered = rows.filter { !$0.skipped }
        return Flow(spacing:28) {
            Text("已提交 \(answered.count) 手").type(15)
            Text("结论正确 \(answered.filter(\.evaluation.correct).count) / \(answered.count)").type(15,.medium)
            Text("标记 \(rows.filter(\.draft.flagged).count) 手").type(15)
            if rows.count > answered.count { Text("跳过 \(rows.count-answered.count) 手").type(15) }
        }
    }
    private func reportLine(_ a: Attempt) -> some View {
        let opened = explanations.contains(a.id)
        return VStack(alignment:.leading,spacing:0) {
            HStack(spacing:22) {
                AttemptLine(a:a,showDetails:false)
                Button { app.go(.record(a.id)) } label: {
                    Image(systemName:"arrow.up.right").font(.system(size:13)).frame(width:26,height:30)
                }.responsive(.icon).accessibilityLabel("回到当时的决策点").help("回到当时的决策点")
                Tool(opened ? "minus" : "plus",opened ? "收起本题推导" : "查看本题推导") {
                    if !explanations.insert(a.id).inserted { explanations.remove(a.id) }
                }
            }
            if opened {
                Resolution(q:a.problem,record:a)
                    .frame(maxWidth:740,alignment:.leading).padding(.vertical,20).padding(.horizontal,20)
                    .frameLeft().background(Color.wash).entrance(.feedback)
            }
            Hairline()
        }
    }
}

struct AttemptLine: View {
    @EnvironmentObject var app: Workspace
    let a: Attempt
    var showDetails = true
    var number: Int? { app.user.sessions[a.sessionID]?.recordIDs.firstIndex(of:a.id).map { $0+1 } }
    var selection: String {
        guard !a.skipped else { return "已跳过" }
        let f = a.problem.fields
        let i = a.problem.evIndex ?? f.indices.first ?? 0
        let input = a.draft.input(i)
        guard f.indices.contains(i), !input.isEmpty else { return "空集" }
        if f[i].kind == .allocation { return "分配 "+fmt(input.compactMap(Double.init).reduce(0,+),3)+" 份" }
        if input.count > 3 { return "已选 \(input.count) 项" }
        return input.joined(separator:"、")+(f[i].unit.isEmpty ? "" : " "+f[i].unit)
    }
    private var metadata: String {
        let date = a.date.formatted(date:.numeric,time:.shortened)
        let extra = a.draft.hinted ? " / 提示" : ""
        return "\(a.mode.displayName)  /  \(a.problem.street)  /  \(date)\(extra)"
    }
    var body: some View {
        Button { app.go(.record(a.id)) } label: {
            HStack(alignment:.center,spacing:16) {
                if let number, !showDetails {
                    Text(String(format:"%02d",number)).type(13,mono:true).foregroundStyle(Color.quiet)
                }
                summary
                if a.draft.flagged { Image(systemName:"flag.fill").font(.system(size:13)).accessibilityLabel("已标记") }
                outcome
                if showDetails { Image(systemName:"arrow.up.right").font(.system(size:12)).foregroundStyle(Color.quiet) }
            }.padding(.vertical,13).contentShape(Rectangle())
        }.responsive()
    }
    var summary: some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(alignment:.firstTextBaseline,spacing:10) {
                Caption(a.levelID)
                Text(a.problem.title).type(15,.medium).fixedSize(horizontal:false,vertical:true)
            }
            if showDetails {
                Text(metadata).captionPL().lineSpacing(3)
            } else {
                Text(a.problem.condition).captionPL().lineLimit(1).truncationMode(.tail)
            }
        }.frameLeft()
    }
    var outcome: some View {
        VStack(alignment:.trailing,spacing:4) {
            Text(a.issue).type(14,a.needsReview ? .medium : .regular)
            Text("作答　"+selection).captionPL().lineLimit(1)
        }.frame(maxWidth:180,alignment:.trailing)
    }
}

struct HistoryFilter {
    enum Scope: String {
        case all = "全部训练", review = "待复习", flagged = "已标记", lab = "随机牌局"
    }
    var scope: Scope = .all
    var linked: Set<String>?
    var level = "", street = "", confidence = "", issue = ""

    var title: String { linked == nil ? scope.rawValue : "关联记录" }
    var hasCriteria: Bool { !level.isEmpty || !street.isEmpty || !confidence.isEmpty || !issue.isEmpty }
    func matches(_ a:Attempt) -> Bool {
        (linked?.contains(a.id) ?? true) && (scope != .flagged || a.draft.flagged) &&
        (level.isEmpty || level == a.levelID) && (street.isEmpty || street == a.problem.street) &&
        (confidence.isEmpty || confidence == a.draft.confidence.rawValue) && (issue.isEmpty || issue == a.issue)
    }
}

struct HistoryPage: View {
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat
    private var filter: HistoryFilter { app.historyFilter }
    private var reviewing: Bool { filter.scope == .review }
    private var wide: Bool { width/zoom >= 865 }
    private var filtered: [Attempt] {
        let items = app.visibleAttempts.filter { filter.matches($0) && (!reviewing || app.user.review[$0.id] != nil) }
        guard app.user.spaced && reviewing else { return items }
        return items.sorted { (app.user.review[$0.id]?.due ?? .distantFuture) < (app.user.review[$1.id]?.due ?? .distantFuture) }
    }
    private func clearFilters() {
        app.historyFilter = HistoryFilter(scope:filter.scope,linked:filter.linked)
    }
    var body: some View {
        if wide {
            HStack(alignment:.top,spacing:26) {
                VStack(alignment:.leading,spacing:6) {
                    Caption("记录类型").padding(.leading,10).padding(.bottom,9)
                    choices
                }.frame(width:196*zoom).visualEffect { v,geo in
                    v.offset(y:max(0,14-geo.frame(in:.named("poker-content")).minY))
                }
                Rectangle().fill(Color.rule).frame(width:1)
                bodyList.frameLeft()
            }
        } else {
            VStack(alignment:.leading,spacing:16) {
                Flow(spacing:14) { choices }
                bodyList
            }
        }
    }
    @ViewBuilder private var choices: some View {
        let all = app.visibleAttempts
        choice(.all,icon:"list.bullet",count:all.count)
        choice(.review,icon:"arrow.counterclockwise",count:all.filter { app.user.review[$0.id] != nil }.count)
        choice(.flagged,icon:"flag",count:all.filter(\.draft.flagged).count)
        choice(.lab,icon:"suit.spade",count:app.user.lab.count)
    }
    private func choice(_ scope:HistoryFilter.Scope,icon:String,count:Int) -> some View {
        let selected = filter.scope == scope && filter.linked == nil
        return Button {
            app.historyFilter = HistoryFilter(scope:scope)
            app.scrollToStart()
        } label: {
            HStack(spacing:10) {
                Image(systemName:icon).font(.system(size:13)).frame(width:16)
                Text(scope.rawValue).type(14,selected ? .medium : .regular)
                if wide { Spacer(minLength:0) }
                Caption(String(count))
            }.padding(.vertical,10).padding(.horizontal,10)
                .foregroundStyle(selected ? Color.ink : Color.quiet)
                .background(selected ? Color.wash : Color.clear)
                .overlay(alignment:.leading) { if selected { Rectangle().fill(Color.ink).frame(width:2) } }
                .contentShape(Rectangle())
        }.responsive().accessibilityAddTraits(selected ? .isSelected : [])
    }
    var bodyList: some View {
        let rows = filter.scope == .lab ? [] : filtered
        return VStack(alignment:.leading,spacing:16) {
            HStack(alignment:.firstTextBaseline,spacing:12) {
                Subhead(filter.title)
                Caption("\(filter.scope == .lab ? app.user.lab.count : rows.count) 条")
                Spacer()
                if filter.linked != nil {
                    Button("返回全部训练") { app.history() }.block(.link,small:true)
                }
            }
            if filter.scope == .lab {
                labRows
            } else {
                let data = app.visibleAttempts
                if !data.isEmpty {
                    Flow(spacing:19,line:6) {
                        FilterMenu("全部技能",$app.historyFilter.level,Set(data.map(\.levelID)).sorted().map { id in
                            (id,id+" · "+(app.catalog.level(id)?.title ?? ""))
                        })
                        FilterMenu("全部街道",$app.historyFilter.street,values:["翻前","翻牌","转牌","河牌","跨街"])
                        FilterMenu("全部信心",$app.historyFilter.confidence,values:Confidence.allCases.map(\.rawValue))
                        FilterMenu("全部错因",$app.historyFilter.issue,values:Set(data.map(\.issue)).sorted())
                        if filter.hasCriteria { Button("清除筛选") { clearFilters() }.block(.link,small:true) }
                    }
                }
                if reviewing {
                    Caption(app.user.spaced ? "按 1、3、7、14 天的复习日期排序。" : "错题、依据错误与低信心答对都可在这里复习。")
                }
                if rows.isEmpty {
                    Hairline()
                    EmptyArea(title:filter.hasCriteria ? "没有匹配的作答" : "这里还没有记录",
                              message:filter.hasCriteria ? "可以试着少选几个条件。" : "完成一次练习后，可在这里回到决策点，遮住结果再做一遍。",
                              action:filter.hasCriteria ? "清除筛选" : "去选关") {
                        if filter.hasCriteria { clearFilters() } else { app.navigate(.gallery) }
                    }
                } else {
                    LazyVStack(spacing:0) {
                        Hairline()
                        ForEach(rows) { a in
                            VStack(spacing:0) {
                                HStack(spacing:20) {
                                    AttemptLine(a:a)
                                    if reviewing {
                                        if app.user.spaced, let item = app.user.review[a.id] { Caption(item.due.formatted(date:.numeric,time:.omitted)) }
                                        Button("移出复习") { app.user.review[a.id] = nil; app.persist() }.block(.muted,small:true)
                                    }
                                    if let round = app.user.sessions[a.sessionID] {
                                        let label = round.recordIDs.count == 1 ? "删除复盘" : "删除整轮（\(round.recordIDs.count) 条）"
                                        Tool("trash",round.mayDeleteRecords ? label : "结束练习后可删除") {
                                            app.deletion = .rounds([round])
                                        }.disabled(!round.mayDeleteRecords)
                                    }
                                }
                                Hairline()
                            }.id(a.id)
                        }
                    }.scrollTargetLayout()
                }
            }
        }
    }
    @ViewBuilder var labRows: some View {
        Hairline()
        if app.user.lab.isEmpty {
            EmptyArea(title:"还没有保存的牌局",message:"在训练桌按 M 标记牌局，或在「先答后看」中提交。",action:"去随机训练") {
                app.selectedLab = .deal; app.go(.lab)
            }
        }
        ForEach(app.user.lab.reversed()) { item in
            HStack(spacing:16) {
                Button {
                    app.selectedLab = .deal; app.table.restore(item.deal); app.table.quiz = true; app.go(.lab)
                } label: {
                    HStack(spacing:20) {
                        CardRow(item.deal.hero,34)
                        VStack(alignment:.leading,spacing:5) {
                            Text(item.deal.street+"　"+item.deal.mode.rawValue+"  ·  "+bb(item.deal.bet)).type(15,.medium)
                            Caption(item.date.formatted())
                        }
                        Spacer(minLength:0)
                        if item.marked { Image(systemName:"flag.fill") }
                        VStack(alignment:.trailing,spacing:5) {
                            Text(item.choice.map { "选择"+$0.rawValue } ?? "已标记").type(14)
                            Text(item.verdict?.headline ?? "回到牌局").captionPL()
                        }
                        Image(systemName:"arrow.up.right").font(.system(size:13))
                    }.contentShape(Rectangle())
                }.responsive()
                Tool("trash","删除随机牌局") {
                    app.deletion = RecordDeletion(title:"删除这条随机牌局？",detail:item.date.formatted()+" · "+item.deal.street+" · "+Cards.show(item.deal.hero),target:.deals([item.id]))
                }
            }
            Hairline()
        }
    }
}

struct RecordPage: View {
    @EnvironmentObject var app: Workspace
    let a: Attempt
    let width: CGFloat
    @State private var open = false
    @State private var frame = 0
    var body: some View {
        let q = a.problem
        Rail(width) {
            VStack(alignment:.leading,spacing:20) {
                Caption(q.levelID+"  /  "+a.date.formatted())
                Heading(q.title)
                QuestionBody(q:q,frame:frame)
                if !q.frames.isEmpty {
                    HStack {
                        Button("上一步") { frame -= 1 }.block().disabled(frame == 0)
                        Button("下一步") { frame += 1 }.block().disabled(frame == q.maximumFrame)
                    }
                }
                Text(q.basis).captionPL()
                Flow {
                    Button("原题重做") { app.replay(q,variant:false) }.block(.dark)
                    Button("换一个条件") { app.replay(q,variant:true) }.block()
                    Tool(a.draft.flagged ? "flag.fill" : "flag","标记") { app.mark() }
                }
                TextField("复盘笔记",text:Binding(get:{ app.user.notes[a.id] ?? "" },set:{app.user.notes[a.id] = $0; app.persist(deferred:true)}),axis:.vertical).lineBox().lineLimit(2...8)
                Caption("生成器 v\(q.generatorVersion) · 评分 v\(q.gradingVersion) · 种子 \(q.seed)")
            }
        } side: {
            VStack(alignment:.leading,spacing:16) {
                Fold("查看当时的答案与解析",open:$open) { Resolution(q:q,record:a) }
                    .onReceive(app.expand) { _ in open.toggle() }
                if !open { Text("先从原决策点出发。回放不会用后续的公共牌或实际输赢重判。").reading() }
            }
        }
    }
}

struct ProgressPage: View {
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat
    var body: some View {
        let all = app.visibleAttempts
        let answered = all.filter { !$0.skipped }
        let independent = answered.filter(\.independent)
        let high = answered.filter { $0.draft.confidence == .high }
        let groups = Dictionary(grouping:all,by:\.levelID)
        VStack(alignment:.leading,spacing:24) {
            HStack {
                let start = all.last?.date.formatted(date:.numeric,time:.omitted) ?? "今天"
                let end = Date().formatted(date:.numeric,time:.omitted)
                Caption("\(start) 至 \(end)　/　\(answered.count) 次作答")
                Spacer()
                BarAction("复习列表","arrow.counterclockwise") { app.history(scope:.review) }
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:24,alignment:.leading),count:width/zoom >= 780 ? 4 : 2),spacing:22) {
                metric("场景首答正确率",answered.filter(\.first))
                metric("未见题独立正确率",independent)
                metric("跨次复测正确率",answered.filter(\.recheck))
                metric("高信心错误",high,errors:true)
            }
            Hairline()
            Rail(width,portion:0.37) {
                VStack(alignment:.leading,spacing:17) {
                    Subhead("各关掌握度")
                    Text("取最近 10 次不同场景、无提示且有依据的独立首答。至少 8 题结论和依据都正确，其中包含 2 道迁移题，才标记为稳定。")
                        .type(14).foregroundStyle(Color.quiet).lineSpacing(5).fixedSize(horizontal:false,vertical:true)
                    if groups.isEmpty {
                        EmptyArea(title:"还没有可评估的作答",message:"完成一轮挑战，就可以在这里查看独立首答表现。",action:"去图录") { app.navigate(.gallery) }
                    } else {
                        VStack(spacing:0) {
                            ForEach(groups.keys.sorted(),id:\.self) { id in
                                mastery(id,groups[id] ?? []); Hairline()
                            }
                        }
                    }
                    Flow(spacing:20) {
                        Button("有提示 \(answered.filter(\.draft.hinted).count) 次 ↗") { app.history(answered.filter(\.draft.hinted)) }.block(.link,small:true)
                        Button("跳过 \(all.filter(\.skipped).count) 次 ↗") { app.history(all.filter(\.skipped)) }.block(.link,small:true)
                    }
                    Caption("跨次复测只计间隔至少一天的重做。点选指标可追溯作答。")
                }
            } side: {
                focus(independent)
            }
        }
    }
    private func metric(_ title:String,_ items:[Attempt], errors:Bool = false) -> some View {
        let subset = items.filter { $0.evaluation.correct != errors }
        let display = items.isEmpty ? "—" : (errors ? String(subset.count) : pct(Double(subset.count)/Double(items.count),1))
        return Button { app.history(errors ? subset : items) } label: {
            VStack(alignment:.leading,spacing:9) {
                HStack(spacing:11) {
                    Text(title).type(14).foregroundStyle(Color.quiet)
                    if !items.isEmpty { Image(systemName:"arrow.up.right").font(.system(size:11)).foregroundStyle(Color.quiet) }
                }
                Text(display).type(30,.medium,mono:true)
                Caption(items.isEmpty ? "暂无样本" : "\(subset.count) / \(items.count) 次")
            }.frameLeft().contentShape(Rectangle())
        }.responsive().allowsHitTesting(!items.isEmpty)
    }
    private func mastery(_ id:String,_ attempts:[Attempt]) -> some View {
        let m = Competency(attempts)
        return Button { app.history(attempts) } label: {
            HStack(spacing:16) {
                VStack(alignment:.leading,spacing:6) {
                    Text(id+"　"+(app.catalog.level(id)?.title ?? "")).type(15,.medium)
                    Caption("双对 \(m.both)/\(m.count)　迁移双对 \(m.transfers) 题")
                }.frameLeft()
                Text(m.label).type(14)
                Image(systemName:"arrow.up.right").font(.system(size:12))
            }.padding(.vertical,14).contentShape(Rectangle())
        }.responsive()
    }
    private func focus(_ independent:[Attempt]) -> some View {
        let weak = Dictionary(grouping:independent.filter { $0.needsReview },by:\.levelID)
        let order = weak.keys.sorted { (weak[$0]!.count,$0) > (weak[$1]!.count,$1) }
        return VStack(alignment:.leading,spacing:16) {
            if !app.continuable.isEmpty {
                Subhead("继续练习")
                ForEach(app.continuable) { session in
                    Button { app.resume(session) } label: {
                        HStack {
                            VStack(alignment:.leading,spacing:6) {
                                Text(session.current.title).type(15,.medium)
                                Caption("\(session.mode.displayName)　\(session.index+1) / \(session.problems.count)")
                            }.frameLeft()
                            Image(systemName:"arrow.right")
                        }.contentShape(Rectangle())
                    }.responsive()
                }
                Hairline()
            }
            Subhead("优先补练")
            if order.isEmpty { Text("还没有需要补练的独立首答。").type(14).foregroundStyle(Color.quiet) }
            ForEach(order.prefix(3),id:\.self) { id in
                let total = independent.filter { $0.levelID == id }.count
                Button { app.history(weak[id]) } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Text(id+"　"+(app.catalog.level(id)?.title ?? "")).type(15,.medium)
                        Caption("\(weak[id]?.count ?? 0) / \(total) 次需复习　↗")
                    }.frameLeft().contentShape(Rectangle())
                }.responsive()
            }
        }
    }
}
