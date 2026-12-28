import SwiftUI
import UniformTypeIdentifiers
import Storage
import PokerCore
import Training
import Content

struct SettingsPage: View {
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.theme") private var theme = 1
    @AppStorage("PL.zoom") private var zoom = 1.0
    @AppStorage("PL.compact") private var compact = false
    @AppStorage("PL.motion") private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    let width: CGFloat
    private let shortcuts = [
        ("切换主页面","⌘1 – ⌘3"),("全局搜索","⌘K"),("打开设置","⌘,"),("返回或关闭","Esc"),
        ("随机发牌换整局","N"),("六人桌弃牌、过牌或跟注","F / C"),("六人桌存牌谱、下一手","M / N"),("标记","M"),("展开计算或解析","空格"),("选择选项","1 – 9"),
        ("逐步回放","←  →"),("下一步或提交","Return")
    ]
    var body: some View {
        VStack(alignment:.leading,spacing:23) {
            Heading("设置与备份")
            Hairline()
            Rail(width,portion:0.37) {
                VStack(alignment:.leading,spacing:20) {
                    Subhead("阅读与交互")
                    Grid(alignment:.leading,horizontalSpacing:24,verticalSpacing:19) {
                        GridRow {
                            Text("外观").type(14)
                            Picker("外观",selection:$theme) {
                                Text("跟随系统").tag(0); Text("浅色").tag(1); Text("深色").tag(2)
                            }.labelsHidden().pickerStyle(.segmented)
                        }
                        GridRow {
                            Text("字号").type(14)
                            Picker("字号",selection:$zoom) {
                                ForEach([1.0,1.1,1.2,1.35],id:\.self) { Text(pct($0,0)).tag($0) }
                            }.labelsHidden().pickerStyle(.segmented)
                        }
                    }.frame(maxWidth:460,alignment:.leading)
                    Toggle("图录使用紧凑排列",isOn:$compact)
                    Toggle("发牌、图录悬停与按钮动效",isOn:$motion).disabled(reduce)
                    if reduce { Caption("系统已开启减少动态效果，应用动效暂时关闭。") }
                    Hairline()
                    Subhead("复习安排")
                    Toggle("按 1、3、7、14 天推荐复习",isOn:Binding(get:{app.user.spaced},set:{ app.user.spaced = $0; app.persist() }))
                    Text("复习建议只影响排序。关闭后保留错题、收藏和作答记录。").captionPL().lineSpacing(4)
                    Hairline()
                    Subhead("本地档案")
                    Text("备份包含题目、草稿、作答、收藏、笔记、导入表与个人牌谱。恢复前可先核对内容，原有数据会自动备份。").type(14).lineSpacing(5)
                    Flow(spacing:15) {
                        Button("导出 JSON…") { export() }.block(.dark)
                        Button("从备份恢复…") { read() }.block()
                        Button("打开数据目录 ↗") { NSWorkspace.shared.open(app.store.directory) }.block(.link,small:true)
                    }
                    Caption(app.store.directory.path).textSelection(.enabled)
                }.toggleStyle(.checkbox)
            } side: {
                VStack(alignment:.leading,spacing:16) {
                    Subhead("快捷键")
                    ForEach(shortcuts.indices,id:\.self) { i in
                        if i == 4 { Hairline() }
                        HStack(alignment:.firstTextBaseline,spacing:12) {
                            Text(shortcuts[i].0).type(14)
                            Spacer()
                            Text(shortcuts[i].1).type(13,.medium,mono:true).foregroundStyle(Color.quiet)
                        }.accessibilityElement(children:.combine)
                    }
                    Hairline()
                    Text("输入文字时，按键优先用于编辑。").captionPL()
                    Hairline()
                    HistoryCleanup()
                }
            }
        }
    }
    func export() {
        let save = NSSavePanel(); save.allowedContentTypes = [.json]; save.nameFieldStringValue = "PokerLab-学习档案.json"
        guard save.runModal() == .OK, let url = save.url else { return }
        do {
            try Archive(app.user,catalog:app.catalog).data().write(to:url,options:.atomic)
            app.toast("已导出到 "+url.lastPathComponent)
        } catch { app.error = error.localizedDescription }
    }
    func read() {
        let open = NSOpenPanel(); open.allowedContentTypes = [.json]
        guard open.runModal() == .OK, let url = open.url else { return }
        do {
            app.archive = try Archive.preview(Data(contentsOf:url),catalog:app.catalog)
            app.panel = .restore
        } catch { app.error = "无法读取备份，原数据已保留。\n"+error.localizedDescription }
    }
}

struct PanelView: View {
    @EnvironmentObject var app: Workspace
    let panel: Panel
    @State private var code = ""
    @State private var error = ""
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Wordmark()
                Spacer()
                Tool("xmark","关闭") { app.panel = nil }.keyboardShortcut(.cancelAction)
            }
            Hairline()
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    content
                    if !error.isEmpty { Text(error).type(15,.medium) }
                }.frameLeft().padding(.vertical,8)
            }
        }.padding(28).frame(width:650,height:600).background(Color.paper).foregroundStyle(Color.ink)
    }
    @ViewBuilder var content: some View {
        switch panel {
        case .term(let id):
            if let c = app.catalog.concept(id) {
                ConceptPage(k:c).id(c.id)
                    .background {
                        Group {
                            Button("上一步图解") { app.lessonCommands.send(.previous) }.keyboardShortcut(.leftArrow,modifiers:[])
                            Button("下一步图解") { app.lessonCommands.send(.next) }.keyboardShortcut(.rightArrow,modifiers:[])
                            Button("播放或暂停图解") { app.lessonCommands.send(.toggle) }.keyboardShortcut("p",modifiers:[])
                        }.hidden()
                    }
            }
        case .card(let old):
            Subhead("替换 "+Cards.label(old))
            Text("灰字牌已使用。修改后会重新过滤相容组合并计算权益。").captionPL()
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:13),spacing:6) {
                ForEach(0..<52,id:\.self) { i in
                    let c = i/13*13+12-i%13
                    Button { replace(old,c) } label: { CardFace(index:c,w:37) }.responsive(.card).disabled(app.table.deal.visible.contains(c))
                }
            }
        case .code:
            Heading("复现牌局")
            Text("粘贴 PL1 牌局码。手牌、公共牌、候选范围、价格和随机流会一起恢复。").reading()
            TextEditor(text:$code).font(.system(size:13,design:.monospaced)).frame(height:165).overlay(Rectangle().stroke(Color.rule))
            Button("恢复到训练桌") {
                do {
                    let d = try Deal.restore(code)
                    app.table.restore(d); app.panel = nil
                } catch { self.error = error.localizedDescription }
            }.block(.dark)
        case .restore:
            if let a = app.archive {
                Heading("恢复前核对")
                Text("将用已校验的快照替换当前学习档案。原档案会先写入数据目录下的 Backups 文件夹。").reading()
                LineItem("导出时间",a.exported.formatted())
                LineItem("会话",String(a.learner.sessions.count))
                LineItem("提交",String(a.learner.attempts.count))
                LineItem("收藏",String(a.learner.favorites.count))
                LineItem("个人牌谱",String(a.learner.hands.count))
                Button("备份当前档案并恢复") {
                    do {
                        _ = try app.store.restore(a,catalog:app.catalog)
                        app.user = a.learner; app.archive = nil; app.go(.settings,root:true)
                        app.toast("档案已恢复，原数据已备份")
                    } catch { self.error = error.localizedDescription }
                }.block(.dark)
            }
        case .table:
            if let t = app.importTable {
                Heading("策略表预览")
                Text(t.source).reading()
                Text(t.context).type(15).lineSpacing(4)
                Caption("\(t.rows.count) 个已知格  ·  \(t.ev == nil ? "无 EV 数据" : "含 EV 数据")")
                Caption(t.node == TeachingTable.button.node ? "匹配 BTN 教学节点" : "与内置 BTN 节点不同，仅在导入表自身的节点使用。")
                MiniTable(columns:["手牌"]+t.actions,rows:t.rows.keys.sorted().prefix(15).map { name in [name]+t.rows[name]!.map { pct($0) } })
                Button("保存到矩阵") { app.user.imported = t; app.persist(); app.panel = nil; app.toast("已保存，请切换到已导入") }.block(.dark)
            }
        case .history(let id): HistoryEditor(initial:id.flatMap { app.user.hands[$0] } ?? HandHistory())
        }
    }
    func replace(_ old: Int,_ new: Int) {
        do { let d = try app.table.deal.changing(.replace(old,new)); app.table.restore(d); app.panel = nil }
        catch { self.error = error.localizedDescription }
    }
}
struct HandsPage: View {
    @EnvironmentObject var app: Workspace
    @State private var revealed = Set<String>()
    @State private var analysis: SixMaxReviewModel?
    var body: some View {
        VStack(alignment:.leading,spacing:22) {
            HStack {
                Subhead("我的牌谱")
                Caption("\(app.user.hands.count) 手")
                Spacer()
                Button { app.panel = .history(nil) } label: { Label("新增牌谱",systemImage:"plus") }.block(.dark)
            }
            if app.user.hands.isEmpty {
                Hairline()
                VStack(alignment:.leading,spacing:13) {
                    Subhead("记录一手自己的牌")
                    Text("可只录入一个决策点，也可以从六人桌盲注开始逐步记账。未知牌张和金额可留空，复盘时先隐藏摊牌结果。").reading().foregroundStyle(Color.quiet)
                    Button("先练习牌谱校验 F207 ↗") { app.go(.level("F207")) }.block(.link)
                }.frame(maxWidth:640,alignment:.leading).padding(.vertical,20)
            } else {
                Caption("个人记录与课程示例分开保存，摊牌默认隐藏。")
            }
            ForEach(app.user.hands.values.sorted { $0.date > $1.date }) { h in
                Hairline()
                let title = h.title.isEmpty ? h.position+"  ·  "+h.date.formatted() : h.title
                HStack {
                    Subhead(title)
                    Spacer()
                    Tool("trash","删除牌谱") {
                        app.deletion = RecordDeletion(title:"删除这份牌谱？",detail:title+"\n将一并删除这手牌的行动记录和笔记。",target:.hands([h.id]))
                    }
                }
                Text("\(h.position)　手牌 \(h.hero.isEmpty ? "未知" : h.hero)").type(16)
                if h.usesLedger {
                    HandPlayback(hand:h,reveal:revealed.contains(h.id)).id(h.actions)
                } else {
                    Text("决策点公共牌　"+(h.board.isEmpty ? "未录" : h.board)).type(15)
                }
                if !h.history.isEmpty && (!h.usesLedger || revealed.contains(h.id)) { Text(h.history).reading() }
                if revealed.contains(h.id) {
                    if !h.usesLedger || !h.opponent.isEmpty {
                        Text("对手底牌　"+(h.opponent.isEmpty ? "未知" : h.opponent)).reading()
                    }
                    HistoryEvaluation(h:h)
                    if !h.notes.isEmpty { Text(h.notes).reading() }
                }
                Flow {
                    Button(revealed.contains(h.id) ? "隐藏结果" : "查看结果与核验") {
                        if !revealed.insert(h.id).inserted { revealed.remove(h.id) }
                    }.block()
                    if h.hasSixMaxSource && h.usesLedger {
                        Button("逐步点评") {
                            if let ready = app.sixMax.analysis, ready.id == h.id, app.sixMax.session?.record() == h {
                                analysis = ready
                            } else {
                                analysis = SixMaxReviewModel(id:h.id,title:"个人牌谱",input:h.reviewInput)
                            }
                        }.block(.edge)
                    }
                    Button("编辑") { app.panel = .history(h.id) }.block(.link)
                    Button("复制并改条件") {
                        var copy = h; copy.id = UUID().uuidString; copy.date = Date(); copy.title += " · 对照"
                        app.user.hands[copy.id] = copy; app.persist(); app.panel = .history(copy.id)
                    }.block(.link)
                }
            }
            if !app.user.hands.isEmpty { Button("练习牌谱校验 F207 ↗") { app.go(.level("F207")) }.block(.link) }
        }.sheet(item:$analysis) { current in
            SixMaxReportView(analysis:current,initial:nil,revisit:nil)
        }
    }
}
struct HistoryEditor: View {
    @EnvironmentObject var app: Workspace
    @State var h: HandHistory
    @State private var useActions = false
    init(initial: HandHistory) { _h = State(initialValue:initial); _useActions = State(initialValue:initial.usesLedger) }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Subhead("录入决策点")
            Text("金额单位为 BB，按单挑、无抽水、跟后无追加投入计算。未知字段留空。").captionPL()
            TextField("牌谱名称",text:$h.title).lineBox()
            Picker("位置",selection:$h.position) { ForEach(["UTG","HJ","CO","BTN","SB","BB"],id:\.self) { Text($0) } }
            row("我的手牌",$h.hero,"As Kh")
            row("公共牌",$h.board,"7s 8h Td")
            row("对手亮牌",$h.opponent,"未知留空")
            if !h.usesLedger || h.actions?.isEmpty == true {
                Toggle("逐步录入六人桌行动并核算底池",isOn:$useActions)
                    .onChange(of:useActions) { _,on in h.actions = on ? [] : nil }
            }
            if h.usesLedger {
                LedgerEditor(h:$h)
            } else {
                row("有效后手",$h.stack,"可用筹码")
                row("底池",$h.pot,"未计本次下注")
                row("对手下注",$h.bet,"有效金额")
                row("实际待跟",$h.cost,"还需补入的筹码")
            }
            row("题设权益 %",$h.equity,"0 – 100")
            TextField("按街记录行动，缺失金额写 ? 号",text:$h.history,axis:.vertical).lineBox().lineLimit(2...8)
            TextField("复盘笔记，亮牌后显示",text:$h.notes,axis:.vertical).lineBox().lineLimit(2...6)
            HistoryEvaluation(h:h)
            Button("保存原始记录") {
                app.user.hands[h.id] = h; app.persist(); app.panel = nil
            }.block(.dark)
        }
    }
    func row(_ title: String,_ binding: Binding<String>,_ prompt: String) -> some View {
        HStack { Text(title).type(14).frame(width:110,alignment:.leading); TextField(prompt,text:binding).lineBox() }
    }
}
struct HistoryEvaluation: View {
    let h: HandHistory
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if !h.issues.isEmpty { Text(h.issues.joined(separator:"\n")).type(14,.medium) }
            else if let p = h.price {
                LineItem("跟后底池",bb(p.final)); LineItem("跟注门槛",pct(p.threshold))
                if !h.equity.isEmpty { LineItem("条件跟注收益",signed(p.ev)) }
            } else if h.usesLedger {
                Caption("仅在轮到自己、单挑且跟后无后续投入时，核对条件跟注 EV。")
            } else { Caption("底池或投入未齐，保留未知，不评跟弃。") }
        }
    }
}
