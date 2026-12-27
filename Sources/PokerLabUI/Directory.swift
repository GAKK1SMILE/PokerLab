import SwiftUI
import Content
import Training

/// Advanced filters are scoped to custom mixed practice. The course itself
/// always follows the current topic in catalog order.
struct DirectoryTitle<Actions:View>: View {
    let title: String, count: String, prompt: String
    @Binding var query: String
    var auto: Bool = false
    @ViewBuilder var actions: ()->Actions
    var body: some View {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:22) {
                label
                Spacer(minLength:8)
                SearchBox(prompt:prompt,query:$query,auto:auto).frame(width:350)
                actions().fixedSize()
            }
            VStack(alignment:.leading,spacing:13) {
                HStack { label; Spacer(); actions() }
                SearchBox(prompt:prompt,query:$query,auto:auto)
            }
        }
    }
    private var label: some View {
        HStack(alignment:.firstTextBaseline,spacing:14) {
            Heading(title)
            Caption(count)
        }.fixedSize()
    }
}

struct FilterMenu: View {
    let label: String
    @Binding var value: String
    let options: [(String,String)]
    init(_ title: String, _ binding: Binding<String>, _ options: [(String,String)]) {
        label = title; _value = binding; self.options = options
    }
    init(_ title: String,_ binding: Binding<String>, values:[String]) {
        self.init(title,binding,values.map { ($0,$0) })
    }
    var body: some View {
        let name = options.first { $0.0 == value }?.1 ?? label
        Menu {
            Picker(label,selection:$value) {
                Text(label).tag("")
                ForEach(options,id:\.0) { option in Text(option.1).tag(option.0) }
            }.pickerStyle(.inline)
        } label: {
            HStack(spacing:6) {
                Text(name).type(13,value.isEmpty ? .regular : .medium)
                Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))
            }.foregroundStyle(value.isEmpty ? Color.quiet : Color.ink)
        }.fixedSize().menuStyle(.borderlessButton).menuIndicator(.hidden)
            .accessibilityLabel(label).accessibilityValue(name)
    }
}

struct SavedFilter: View {
    @Binding var selected: Bool
    var body: some View {
        Button { selected.toggle() } label: {
            HStack(spacing:6) {
                Image(systemName:selected ? "bookmark.fill" : "bookmark")
                Text("只看收藏")
            }.fixedSize()
        }
        .block(selected ? .link : .muted,small:true)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct AreaMenu: View {
    @EnvironmentObject private var app: Workspace
    @Binding var area: String
    var body: some View {
        FilterMenu("全部训练区",$area,app.catalog.areas.map { ($0.id,$0.title) })
    }
}

struct AreaIndex: View {
    @EnvironmentObject private var app: Workspace
    @Binding var selected: String
    @AppStorage("PL.zoom") private var zoom = 1.0
    private func choose(_ area: String,_ topic: String = "") {
        selected = area
        app.listing.module = topic
        app.scrollToStart()
    }
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            Caption("训练区").padding(.leading,10).padding(.bottom,10)
            row("","全部训练区",app.course.levels.count)
            ForEach(app.catalog.areas) { a in
                let count = app.course.areaLevels(a.id).count
                row(a.id,a.title,count)
                if selected == a.id {
                    VStack(alignment:.leading,spacing:1) {
                        ForEach(app.catalog.modules.filter { $0.areaId == a.id }) { m in
                            let current = m.id == app.listing.module
                            Button {
                                choose(a.id,current ? "" : m.id)
                            } label: {
                                HStack(alignment:.firstTextBaseline,spacing:10) {
                                    Text(m.id).type(11,mono:true)
                                    Text(m.title).type(13,current ? .medium : .regular)
                                        .fixedSize(horizontal:false,vertical:true).frameLeft()
                                }
                                .foregroundStyle(current ? Color.ink : Color.quiet)
                                .padding(.vertical,6).padding(.leading,11).padding(.trailing,4).contentShape(Rectangle())
                            }.responsive().accessibilityAddTraits(current ? .isSelected : [])
                        }
                    }.padding(.vertical,3)
                }
            }
        }
    }
    private func row(_ id: String,_ title:String,_ count:Int) -> some View {
        let current = selected == id
        return Button { choose(id) } label: {
            HStack(spacing:8) {
                if !id.isEmpty {
                    Text(id).type(12,mono:true).frame(width:13*zoom,alignment:.leading)
                }
                Text(title).type(14,current ? .medium : .regular).lineLimit(2)
                    .fixedSize(horizontal:false,vertical:true).frameLeft()
                Text("\(count)").type(11,mono:true).foregroundStyle(Color.quiet)
            }
            .foregroundStyle(current ? Color.ink : Color.quiet)
            .padding(.horizontal,10).padding(.vertical,10)
            .background(current ? Color.wash : Color.clear)
            .overlay(alignment:.leading) { if current { Rectangle().fill(Color.ink).frame(width:2) } }
            .contentShape(Rectangle())
        }.responsive(.row).accessibilityAddTraits(current ? .isSelected : [])
    }
}

struct DirectoryBody<Body:View>: View {
    @EnvironmentObject private var app: Workspace
    private var hover: LessonHover { app.lessonHover }
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat
    @Binding var area: String
    @ViewBuilder let contents: (Bool)->Body
    var body: some View {
        let wide = width >= 882*zoom
        if wide {
            HStack(alignment:.top,spacing:26) {
                AreaIndex(selected:$area).frame(width:IllustrationSize.preview.width*zoom,alignment:.leading)
                    .overlay {
                        GeometryReader { geo in
                            let visible = geo.bounds(of:.scrollView)?.height ?? 0
                            let top = max(14,geo.frame(in:.named("poker-content")).minY)
                            if visible-top-geo.size.height >= 184*zoom {
                                DirectoryPreview(hover:hover).offset(y:geo.size.height+20)
                            }
                        }.allowsHitTesting(false)
                    }
                    .visualEffect { view,geo in
                        let visible = geo.bounds(of:.scrollView)?.height ?? 0
                        let top = geo.frame(in:.named("poker-content")).minY
                        return view.offset(y:geo.size.height+28 <= visible ? max(0,14-top) : 0)
                    }
                Rectangle().fill(Color.rule).frame(width:1)
                contents(false).frameLeft()
            }
        } else {
            contents(true).frameLeft()
        }
    }
}

struct MixDock: View {
    @EnvironmentObject private var app: Workspace
    var body: some View {
        VStack(spacing:0) {
            Hairline()
            HStack(spacing:20) {
                Menu {
                    if app.mixIDs.isEmpty { Text("在列表中点选任意关卡") }
                    ForEach(app.mixIDs,id:\.self) { id in
                        Button("移除 \(id)　"+(app.catalog.level(id)?.title ?? "")) { app.removeFromMix(id) }
                    }
                } label: { Text("已选 \(app.mixIDs.count) 关").type(14,.medium).fixedSize() }
                    .menuStyle(.borderlessButton).fixedSize().help("查看已选关卡，点选可移除")
                Spacer(minLength:0)
                Picker("题数",selection:$app.mixCount) { ForEach([5,10,20],id:\.self) { Text("\($0) 手").tag($0) } }
                    .labelsHidden().pickerStyle(.segmented).frame(width:185)
                Toggle("每手讲解",isOn:$app.instant).toggleStyle(.checkbox).fixedSize()
                Button("开始混练") {
                    app.start(app.mixIDs+app.mixIDs.filter { app.preference.contains($0) },.mix)
                }.block(.dark).disabled(app.mixIDs.isEmpty || app.busy)
            }.padding(.vertical,12)
        }.background(Color.paper)
    }
}

extension Workspace {
    func removeFromMix(_ id: String) {
        mixIDs.removeAll { $0 == id }
        preference.remove(id)
    }
    func toggleMix(_ id: String) {
        if mixIDs.contains(id) { removeFromMix(id) }
        else { mixIDs.append(id) }
    }
}

struct MixBuilder: View {
    @EnvironmentObject private var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat
    var items: [Level] {
        let f = app.listing
        let visible = f.state == "稳定" ? Dictionary(grouping:app.visibleAttempts,by:\.levelID) : [:]
        return app.catalog.searchLevels(f.query).filter { l in
            if !f.area.isEmpty && f.area != l.areaId { return false }
            if !f.module.isEmpty && f.module != l.moduleId { return false }
            if !f.street.isEmpty && f.street != l.street { return false }
            if f.difficulty != 0 && f.difficulty != l.difficulty { return false }
            if f.favorites && !app.user.favorites.contains(l.id) { return false }
            let done = visible[l.id] ?? []
            switch f.state {
            case "未练": return !app.courseProgress.practiced.contains(l.id)
            case "已练": return app.courseProgress.practiced.contains(l.id)
            case "已通关": return app.highestStars[l.id] != nil
            case "稳定": return Competency(done).stable
            default: return true
            }
        }
    }
    var difficulty: Binding<String> {
        Binding(get:{ app.listing.difficulty == 0 ? "" : String(app.listing.difficulty) },set:{ app.listing.difficulty = Int($0) ?? 0 })
    }
    var area: Binding<String> {
        Binding(get:{ app.listing.area },set:{ id in
            app.listing.area = id; app.listing.module = ""
        })
    }
    var body: some View {
        let matches = items
        let detail = width / zoom >= 705
        VStack(alignment:.leading,spacing:21) {
            DirectoryTitle(title:"自选混练",count:"\(matches.count) / \(app.catalog.levels.count)",prompt:"搜索关卡、技能、手牌或编号",query:$app.listing.query) {
                Button("选择当前结果") {
                    for l in matches where !app.mixIDs.contains(l.id) { app.mixIDs.append(l.id) }
                }.block(.link,small:true).disabled(matches.isEmpty)
                Button("清空") { app.mixIDs = []; app.preference = [] }.block(.muted,small:true).disabled(app.mixIDs.isEmpty)
            }
            Text("点选关卡，按顺序轮流练习。点「1×」可增加该关的出题频率。混练不改变星级。")
                .type(14).foregroundStyle(Color.quiet).lineSpacing(4)
            Hairline()
            DirectoryBody(width:width,area:area) { compact in
                VStack(alignment:.leading,spacing:15) {
                    filters(compact)
                    if matches.isEmpty {
                        EmptyArea(title:"没有匹配的关卡",message:"调整关键词或减少筛选条件。",action:"查看全部关卡") { app.listing = Listing() }
                    } else {
                        MixHead(street:detail)
                        LazyVStack(alignment:.leading,spacing:0) {
                            ForEach(matches) { l in
                                VStack(spacing:0) {
                                    MixLine(l:l,street:detail)
                                    Hairline()
                                }.id(l.id)
                            }
                        }.scrollTargetLayout()
                    }
                }
            }
        }
    }
    private func filters(_ compact: Bool) -> some View {
        let topics = app.catalog.modules.filter { app.listing.area == "" || $0.areaId == app.listing.area }
        let topicSelection = Binding(get:{ app.listing.module },set:{ name in
            app.listing.module = name
            if let topic = topics.first(where: { $0.id == name }) { app.listing.area = topic.areaId }
        })
        return Flow(spacing:21,line:5) {
            if compact { AreaMenu(area:area) }
            FilterMenu("全部专题",topicSelection,topics.map { ($0.id,$0.id+" · "+$0.title) })
            FilterMenu("全部街道",$app.listing.street,values:["翻前","翻牌","转牌","河牌","跨街"])
            FilterMenu("全部难度",difficulty,(1...4).map { (String($0),app.catalog.difficultyLegend[String($0)] ?? "") })
            FilterMenu("学习状态",$app.listing.state,values:["未练","已练","已通关","稳定"])
            SavedFilter(selected:$app.listing.favorites)
            if app.listing.active { Button("重置") { app.listing = Listing() }.block(.link,small:true) }
        }
    }
}

private struct MixHead: View {
    @AppStorage("PL.zoom") private var zoom = 1.0
    let street: Bool
    var body: some View {
        HStack(spacing:12) {
            Color.clear.frame(width:20,height:1)
            Text("编号").frame(width:50*zoom,alignment:.leading)
            Text("图解").frame(width:IllustrationSize.symbol.width)
            Text("题名").frameLeft()
            if street { Text("街道").frame(width:50*zoom,alignment:.leading) }
            Text("题型").frame(width:50*zoom,alignment:.leading)
            Text("难度").frame(width:50*zoom,alignment:.leading)
            Text("权重").frame(width:51*zoom,alignment:.leading)
            Color.clear.frame(width:28,height:1)
        }.captionPL().padding(.vertical,10)
            .overlay(alignment:.bottom) { Hairline() }
            .padding(.bottom,-14)
    }
}

private struct MixLine: View {
    @EnvironmentObject private var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let l:Level, street:Bool
    @State private var hovering = false
    private var inMix: Bool { app.mixIDs.contains(l.id) }
    var body: some View {
        HStack(spacing:12) {
            Button { app.toggleMix(l.id) } label: {
                HStack(spacing:12) {
                    Image(systemName:inMix ? "checkmark.square.fill":"square")
                        .frame(width:20).foregroundStyle(inMix ? Color.ink:Color.quiet)
                    Text(l.id).type(13,mono:true).foregroundStyle(Color.quiet).frame(width:50*zoom,alignment:.leading)
                    LessonMark(demo:LessonImages.lesson(l),active:hovering)
                    Text(l.title).type(15,.medium).frameLeft().fixedSize(horizontal:false,vertical:true)
                    if street { Text(l.street).captionPL().frame(width:50*zoom,alignment:.leading) }
                    Text(app.catalog.interactionLegend[l.interaction] ?? "").captionPL().frame(width:50*zoom,alignment:.leading)
                    Text(app.catalog.difficultyLegend[String(l.difficulty)] ?? "").captionPL().frame(width:50*zoom,alignment:.leading)
                }.padding(.vertical,9).contentShape(Rectangle())
            }.responsive().onHover { hovering = $0 }.accessibilityAddTraits(inMix ? .isSelected:[])
            if inMix {
                Button(app.preference.contains(l.id) ? "2×":"1×") {
                    if !app.preference.insert(l.id).inserted { app.preference.remove(l.id) }
                }.block(.link,small:true).frame(width:51*zoom,alignment:.leading).help("调整抽题频率")
            } else { Color.clear.frame(width:51*zoom,height:1) }
            Tool("arrow.up.right","查看 "+l.title) { app.go(.level(l.id)) }
        }
    }
}

struct EmptyArea: View {
    let title: String, message: String, action: String
    let run: ()->Void
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Subhead(title)
            Text(message).type(14).lineSpacing(4).foregroundStyle(Color.quiet)
            Button(action,action:run).block(.edge,small:true)
        }.padding(.vertical,34).frameLeft()
    }
}
