import SwiftUI
import Content
import PokerCore
import Training

struct SearchBox: View {
    let prompt: String
    @Binding var query: String
    var auto: Bool = false
    @FocusState var focused: Bool
    var body: some View {
        HStack(spacing:10) {
            Image(systemName:"magnifyingglass").foregroundStyle(Color.quiet)
            TextField(prompt,text:$query).textFieldStyle(.plain).type(16).focused($focused)
            if !query.isEmpty { Tool("xmark.circle","清空") { query = "" } }
        }.frame(minHeight:34).padding(.horizontal,12).padding(.vertical,5)
            .background(Color.wash).onAppear { if auto { focused = true } }
    }
}
struct LevelPage: View {
    @EnvironmentObject var app: Workspace
    let l: Level, width: CGFloat, height: CGFloat
    @AppStorage("PL.zoom") private var zoom = 1.0
    private var compact: Bool { height/zoom < 520 }
    private var chapter:Topic? { app.course.topic(l.moduleId) }
    private var siblings:[Level] { app.course.levels(in:l.moduleId) }
    private var step:Int { (siblings.firstIndex { $0.id == l.id } ?? 0)+1 }
    private var practice:Session? { app.user.active(l.id,mode:.practice) }
    private var challenge:Session? { app.user.active(l.id,mode:.challenge) }
    private var practiceTitle:String {
        if let practice, !practice.feedback { return "继续练习" }
        return app.courseProgress.practiced.contains(l.id) ? "再练本关":"开始练习"
    }
    @State private var showGuide = false
    @State private var showTerms = false
    @State private var showExample = false
    var terms: [Concept] { l.conceptIds.compactMap(app.catalog.concept) }
    var body: some View {
        Rail(width,portion:0.34) {
            VStack(alignment:.leading,spacing:compact ? 12:20) {
                HStack(spacing:12) {
                    Button { app.go(.chapter(l.moduleId)) } label: {
                        Text(l.moduleId+"  "+(chapter?.title ?? "")).captionPL()
                    }.responsive(.link).help("回到本专题")
                    Caption("第 \(step) / \(siblings.count) 关")
                    Spacer(minLength:0)
                    if let previous = app.course.neighbor(of:l.id,offset:-1) {
                        Tool("chevron.left","上一关 "+previous.id+" "+previous.title) { app.step(from:l.id,by:-1) }
                    }
                    if let next = app.course.neighbor(of:l.id,offset:1) {
                        Tool("chevron.right",app.course.nextLabel(after:l)+" "+next.id+" "+next.title) { app.step(from:l.id) }
                    }
                }
                HStack {
                    if compact { Text(l.title).type(24,.semibold).accessibilityAddTraits(.isHeader) }
                    else { Heading(l.title) }
                    Spacer()
                    Tool(app.user.favorites.contains(l.id) ? "bookmark.fill" : "bookmark","收藏") { app.favorite(l.id) }
                }
                Text(l.task).reading()
                Flow(spacing:14) {
                    Button(practiceTitle) { app.start([l.id],.practice) }.block(.dark,small:compact)
                    Button(challenge == nil ? "挑战 5 题":"继续挑战") { app.start([l.id],.challenge) }.block(small:compact)
                    Menu {
                        if Planner.decisionTemplates.contains(l.template) {
                            Button("只选动作") { app.start([l.id],.quick) }
                        }
                        Button("加入混练") {
                            if !app.mixIDs.contains(l.id) { app.mixIDs.append(l.id) }
                            app.go(.mix)
                        }
                        if l.id == "F207" { Button("录入我的牌谱") { app.go(.hands) } }
                        if let practice, !practice.feedback { Button("另开一轮自由练习") { app.start([l.id],.practice,fresh:true) } }
                        if challenge != nil { Button("另开一轮挑战") { app.start([l.id],.challenge,fresh:true) } }
                    } label: {
                        Image(systemName:"ellipsis").font(.system(size:16)).frame(width:32,height:32)
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .help("更多练习方式").accessibilityLabel("更多练习方式")
                }
                if let demo = LessonImages.lesson(l) {
                    LessonPlayer(demo:demo,compact:compact).id(l.id)
                }
                if width < 890*zoom {
                    Fold("本关概念 · "+String(terms.count),open:$showTerms) {
                        LessonTerms(level:l,terms:terms,concise:true)
                    }
                }
                Subhead("本关要点")
                    .onChange(of:app.expansionToken) { _,_ in
                        if app.example?.levelID != l.id { app.loadExample(l); showExample = true }
                        else { showExample.toggle() }
                    }
                if let lesson = app.catalog.guide(for:l) {
                    Text(lesson.intuition).reading()
                    Text(lesson.contrast).type(15).lineSpacing(5)
                        .padding(.leading,14)
                        .overlay(alignment:.leading) { Rectangle().fill(Color.quiet).frame(width:1.5) }
                }
                if let q = app.example, q.levelID == l.id {
                    Caption(q.variant ? "控制变量  /  "+l.variation : "现场例题  /  \(q.seed)")
                    QuestionBody(q:q,frame:q.maximumFrame)
                    Fold("分步推导",open:$showExample) { Resolution(q:q,record:nil) }
                    Flow {
                        Button(q.variant ? "回到原条件" : "只换一个条件") {
                            if q.variant { app.resetExample(l,q.seed) } else { app.loadExample(l,variant:true) }
                            showExample = true
                        }.block()
                        Button("新例题") { app.loadExample(l) }.block(.link)
                    }
                } else {
                    Button("展开现场例题") { showExample = true; app.loadExample(l) }.block()
                }
                Fold("核对方法与题设条件",open:$showGuide) {
                    Text(l.check+"。").reading()
                    Text(l.trainingConstraints).reading()
                    if let k = terms.last { Text(k.example+"\n"+k.caution).reading() }
                    Text("对照练习　"+l.variation+"。").reading()
                    Text(app.catalog.answerBasisLegend[l.answerBasis] ?? "").captionPL()
                }
                Hairline()
                TextField("本关笔记",text:Binding(get:{app.user.notes[l.id] ?? ""},set:{app.user.notes[l.id] = $0; app.persist(deferred:true)}),axis:.vertical)
                    .lineBox().lineLimit(2...10)
            }
        } side: {
            VStack(alignment:.leading,spacing:15) {
                HStack(alignment:.firstTextBaseline) {
                    Caption(l.id+"  /  "+(app.catalog.difficultyLegend[String(l.difficulty)] ?? ""))
                    Spacer()
                    if let best = app.highestStars[l.id] { Caption("最高 \(best) 星") }
                }
                let records = app.visibleAttempts.filter { $0.levelID == l.id }
                if !records.isEmpty {
                    HStack {
                        Text(Competency(records).label).captionPL()
                        Spacer()
                        Button("复盘 \(records.count) 次作答 ↗") { app.history(records) }.block(.link,small:true)
                    }
                }
                if width >= 890*zoom {
                    Hairline()
                    LessonTerms(level:l,terms:terms)
                }
                Hairline()
                if let next = app.course.neighbor(of:l.id,offset:1) {
                    Button { app.step(from:l.id) } label: {
                        VStack(alignment:.leading,spacing:8) {
                            Caption(app.course.nextLabel(after:l)+"  /  "+next.id)
                            HStack {
                                Text(next.title).type(15,.medium).frameLeft().fixedSize(horizontal:false,vertical:true)
                                Image(systemName:"arrow.right").font(.system(size:14))
                            }
                        }.contentShape(Rectangle())
                    }.responsive()
                } else { Button("回到图录 →") { app.navigate(.gallery) }.block(.link) }
            }
        }
    }
}

struct LibrarySearch: View {
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var allLevels = false
    let width: CGFloat
    var query:String { app.globalQuery }
    var body: some View {
        let matched = app.catalog.searchConcepts(query)
        let levels = app.catalog.searchLevels(query)
        VStack(alignment:.leading,spacing:20) {
            Heading("搜索")
            SearchBox(prompt:"搜索关卡、概念、手牌或功能",query:$app.globalQuery,auto:true)
                .onChange(of:query) { _,_ in allLevels = false }
            if query.isEmpty {
                let marked = levels.filter { app.user.favorites.contains($0.id) }
                let saved = matched.filter { app.user.favorites.contains($0.id) }
                if !marked.isEmpty { lessonLinks(marked,title:"收藏的关卡") }
                if !saved.isEmpty { Subhead("收藏的概念"); conceptRows(saved) }
                if marked.isEmpty && saved.isEmpty {
                    Flow(spacing:15) {
                        ForEach(["A101","跟注保本权益","MDF","GTO","3-bet","JTs"],id:\.self) { sample in
                            Button(sample) { app.globalQuery = sample }.block(.edge,small:true)
                        }
                    }
                }
                destinations
            } else {
                handMatches
                if !levels.isEmpty { lessonLinks(levels,title:"关卡") }
                if !matched.isEmpty { Subhead("概念 · \(matched.count)"); conceptRows(matched) }
                destinations
                if matched.isEmpty && levels.isEmpty && matchingDestinations.isEmpty {
                    EmptyArea(title:"没有匹配的结果",message:"可以使用中英文名、缩写或编号。",action:"清空搜索") {
                        app.globalQuery = ""
                    }
                }
            }
        }
    }
    var matchingDestinations: [SearchDestination] {
        let q = Catalog.normalize(query)
        return SearchDestination.allCases.filter { q.isEmpty || Catalog.normalize($0.rawValue+$0.keywords).contains(q) }
    }
    @ViewBuilder var destinations: some View {
        let items = matchingDestinations
        if !items.isEmpty {
            Subhead("快速前往")
            LazyVGrid(columns:[GridItem(.adaptive(minimum:220*zoom),spacing:22)],spacing:0) {
                ForEach(items,id:\.self) { item in
                    Button { app.open(item) } label: {
                        HStack(spacing:12) {
                            Image(systemName:item.icon).frame(width:19)
                            Text(item.rawValue).type(15,.medium)
                            Spacer()
                            Image(systemName:"arrow.up.right").font(.system(size:11)).foregroundStyle(Color.quiet)
                        }.padding(.vertical,15).contentShape(Rectangle()).overlay(alignment:.bottom) { Hairline() }
                    }.responsive()
                }
            }
        }
    }
    private func lessonLinks(_ levels:[Level],title:String) -> some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Subhead(title+" · "+String(levels.count))
                Spacer()
                if levels.count>4 {
                    Button(allLevels ? "收起":"显示全部") { allLevels.toggle() }.block(.link,small:true)
                }
            }
            LazyVStack(spacing:0) {
                ForEach(levels.prefix(allLevels ? levels.count:4)) { item in
                    ChapterLesson(level:item,showProgress:width/zoom>850)
                    Hairline()
                }
            }
        }
    }
    @ViewBuilder var handMatches: some View {
        if let name = Catalog.handName(query) {
            let combos = Cards.combos(name)
            HStack(spacing:14) {
                Text(name).type(18,.semibold,mono:true)
                Caption("合法实体组合  ·  \(combos.count) 组")
            }
            Flow(spacing:16) { ForEach(combos,id:\.key) { pair in Text(pair.text).type(15,mono:true) } }
            Hairline()
        }
    }
    func conceptRows(_ cards: [Concept]) -> some View {
        let compact = width/zoom < 730
        return LazyVStack(alignment:.leading,spacing:0) {
            HStack(spacing:16) {
                Text("编号").frame(width:48*zoom,alignment:.leading)
                Text("图解").frame(width:IllustrationSize.symbol.width)
                Text("中英术语").frame(width:210*zoom,alignment:.leading)
                if !compact { Text("定义") }
                Spacer()
            }.captionPL().padding(.bottom,13)
            Hairline()
            ForEach(cards) { k in
                VStack(spacing:0) {
                    HStack(alignment:.center,spacing:16) {
                        HoverPreview { pointing in
                        Button { app.openConcept(k.id) } label: {
                            HStack(alignment:.center,spacing:16) {
                                Caption(k.id).frame(width:48*zoom,alignment:.leading)
                                LessonMark(demo:LessonImages.term(k),active:pointing)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(k.zh).type(16,.medium)
                                    Text(k.en).captionPL().lineSpacing(2)
                                    if compact { Text(k.definition).type(14).lineSpacing(4) }
                                }.frame(width:compact ? nil : 210*zoom,alignment:.leading)
                                if !compact { Text(k.definition).type(14).lineSpacing(5).frameLeft() }
                                else { Spacer(minLength:0) }
                            }.padding(.vertical,13).contentShape(Rectangle())
                        }.responsive()
                        }
                        Tool(app.user.favorites.contains(k.id) ? "bookmark.fill" : "bookmark","收藏 "+k.zh) { app.favorite(k.id) }
                    }
                    Hairline()
                }.id(k.id)
            }
        }.scrollTargetLayout()
    }
}

enum SearchDestination: String, CaseIterable {
    case deal = "随机发牌", sixMax = "六人桌", math = "计算过程与假设", polar = "攻防模型", matrix = "起手牌矩阵"
    case gallery = "图录", mix = "自选混练", ten = "连续十手"
    case history = "复盘记录", review = "复习列表", progress = "学习进度", hands = "个人牌谱"
    case settings = "设置与备份"
    var keywords: String {
        switch self {
        case .deal: return "发牌与攻防 牌桌 连续发牌 随机训练"
        case .sixMax: return "德州扑克 人机 打牌 对战 电脑 风格 自定义 6max 6人桌 练手"
        case .math: return "公式 权益 计算器 EV 保本"
        case .polar: return "极化 实验"
        case .matrix: return "查看组合 描画范围 教学表 范围表 导入"
        case .gallery: return "关卡 专题 练习"
        case .history: return "答题记录 错题"
        case .review: return "薄弱 错题"
        case .progress: return "成绩 掌握度 继续练习"
        case .hands: return "录入"
        case .settings: return "字号 主题 外观 动效 导出 恢复"
        default: return ""
        }
    }
    var icon: String {
        switch self {
        case .deal: return "suit.spade"
        case .sixMax: return "person.3"
        case .math: return "function"
        case .polar: return "slider.horizontal.3"
        case .matrix: return "square.grid.3x3"
        case .gallery: return "square.grid.2x2"
        case .mix: return "shuffle"
        case .ten: return "square.stack.3d.up"
        case .history: return "clock.arrow.circlepath"
        case .review: return "bookmark"
        case .progress: return "chart.bar"
        case .hands: return "doc.text"
        case .settings: return "gearshape"
        }
    }
}

extension Workspace {
    func open(_ target: SearchDestination) {
        switch target {
        case .sixMax:
            selectedLab = .sixMax
            go(.lab)
        case .deal,.math,.polar,.matrix:
            selectedLab = target == .matrix ? .matrix : .deal
            if target == .math && table.concealed {
                toast("先提交或点击「看计算」后再展开公式")
            }
            go(.lab)
            if target == .polar {
                Task { @MainActor in
                    await Task.yield()
                    if self.page == .lab && self.selectedLab == .deal { self.polarToken += 1 }
                }
            } else if target == .deal { scrollToStart() }
            if target == .math && !table.concealed {
                table.expanded = true
                Task { @MainActor in
                    await Task.yield()
                    if self.page == .lab { self.derivationToken += 1 }
                }
            }
        case .gallery: navigate(.gallery)
        case .mix: go(.mix)
        case .ten: tenHands()
        case .history: history()
        case .review: history(scope:"复习")
        case .progress: go(.progress)
        case .hands: go(.hands)
        case .settings: go(.settings)
        }
    }
}

struct ConceptPage: View {
    @EnvironmentObject var app: Workspace
    let k: Concept
    @State private var expanded = false
    var compare: Concept? {
        let links = [["K017","K025"],["K089","K092"],["K162","K164"],["K172","K173"],["K023","K027"],["K014","K018"],["K153","K154"]]
        guard let id = links.first(where: { $0.contains(k.id) })?.first(where:{ $0 != k.id }) else { return nil }
        return app.catalog.concept(id)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Caption(k.id+"  /  "+k.en)
                Spacer()
                Tool(app.user.favorites.contains(k.id) ? "bookmark.fill" : "bookmark","收藏概念") { app.favorite(k.id) }
            }
            Heading(k.zh)
            Text(k.definition).reading()
            if let demo = LessonImages.term(k) {
                LessonPlayer(demo:demo,inPanel:true).id(k.id)
            }
            Hairline()
            Subhead("使用边界")
            Text(k.caution).reading()
            Subhead("牌例")
            Text(k.example).reading().padding(.leading,14)
                .overlay(alignment:.leading) { Rectangle().fill(Color.quiet).frame(width:1) }
            if let formula = TeachingNotes.formula(k.id) {
                Hairline()
                Fold("变量与代入",open:$expanded) { Text(formula).reading() }
                    .onChange(of:app.expansionToken) { _,_ in expanded.toggle() }
            }
            if let c = compare {
                Hairline()
                Subhead("容易混淆")
                HStack(alignment:.top,spacing:20) {
                    ForEach([k,c]) { term in
                        VStack(alignment:.leading,spacing:8) {
                            Text(term.zh).type(15,.semibold)
                            Text(term.definition).type(14).lineSpacing(4)
                        }.frameLeft()
                    }
                }
                Button("对照阅读　"+c.zh) { app.openConcept(c.id) }.block(.link)
            }
            Hairline()
            switch app.page {
            case .play:
                Button("返回练习") { app.panel = nil }.block(.dark)
            case .level:
                Button("返回本关") { app.panel = nil }.block(.dark)
            default:
                if let primary = app.course.level(k.levelId) {
                    Button("进入 "+primary.id+"  "+primary.title+" →") { app.go(.level(primary.id)) }.block(.dark)
                }
            }
        }.frameLeft()
    }
}
