import SwiftUI
import Training

/// The main bar is intentionally small. Each destination owns its working
/// controls, so starting a hand and changing a display preference stay apart.
enum Destination: Int, CaseIterable, Identifiable {
    case gallery, table, review
    var id: Int { rawValue }
    var label: String { ["图录","随机训练","复盘"][id] }
    var page: Page { [.gallery,.lab,.history][id] }
}

struct MainBar: View {
    @EnvironmentObject private var app: Workspace
    @Environment(\.pokerMotion) private var motion
    @AppStorage("PL.compact") private var compact = false
    @AppStorage("PL.zoom") private var zoom = 1.0
    @Namespace private var indicator
    let width: CGFloat
    private var tight: Bool { width < 1000*zoom }
    private var selected: Destination? { app.destination }
    var body: some View {
        let resumable = app.continuable
        ZStack {
            HStack(spacing:tight ? 18 : 31) {
                ForEach(Destination.allCases) { item in
                    Button { app.navigate(item) } label: {
                        Text(item.label)
                            .type(14,selected == item ? .medium : .regular)
                            .tracking(0.3)
                            .foregroundStyle(selected == item ? Color.ink : Color.quiet)
                            .padding(.vertical,8)
                            .overlay(alignment:.bottom) {
                                if selected == item {
                                    Rectangle().fill(Color.ink).frame(height:1)
                                        .matchedGeometryEffect(id:"current",in:indicator)
                                }
                            }
                            .contentShape(Rectangle())
                    }.responsive(.link)
                        .keyboardShortcut(KeyEquivalent(Character(String(item.id+1))),modifiers:.command)
                        .accessibilityAddTraits(selected == item ? .isSelected : [])
                        .help(item.label+"  ⌘"+String(item.id+1))
                }
            }.animation(motion ? .spring(duration:0.30,bounce:0.10) : nil,value:selected)
            HStack(spacing:tight ? 9 : 16) {
                Button { app.navigate(.gallery) } label: { Wordmark() }
                    .responsive(.link).accessibilityLabel("PokerLab 首页")
                if app.pages.count > 1 && app.page != .gallery {
                    Rectangle().fill(Color.rule).frame(width:1,height:16)
                    Button { app.back() } label: {
                        HStack(spacing:5) {
                            Image(systemName:"chevron.left").font(.system(size:12,weight:.medium))
                            if !tight { Text(app.backLabel).type(13) }
                        }.frame(minWidth:22,minHeight:32).contentShape(Rectangle())
                    }.responsive(.link).accessibilityLabel("返回"+app.backLabel).help("返回"+app.backLabel+"  Esc")
                }
                Spacer(minLength:0)
                if app.page == .gallery {
                    Tool(compact ? "plus" : "minus","切换图录密度") { compact.toggle() }
                }
                if !resumable.isEmpty && app.page != .gallery {
                    ResumeMenu(compact:tight,sessions:resumable)
                }
                Tool("magnifyingglass","搜索  ⌘K") { app.search() }
                Menu {
                    Section("练习") {
                        Button("六人桌") { app.open(.sixMax) }
                        Button("连续十手") { app.tenHands() }
                        Button("自选混练") { app.go(.mix) }
                        if !resumable.isEmpty {
                            Menu("继续练习") { SessionLinks(sessions:resumable) }
                        }
                    }
                    Section("回顾") {
                        Button("复盘与记录") { app.history() }
                        Button("复习列表") { app.history(scope:.review) }
                        Button("学习进度") { app.go(.progress) }
                        Button("个人牌谱") { app.go(.hands) }
                    }
                    Divider()
                    Button("设置与备份") { app.go(.settings) }
                } label: {
                    Image(systemName:"line.3.horizontal").font(.system(size:18)).frame(width:26,height:32)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("训练菜单和设置").accessibilityLabel("训练菜单")
            }
        }.padding(.horizontal,width < 1000 ? 24 : 34)
    }
}

private struct SessionLinks: View {
    @EnvironmentObject private var app: Workspace
    let sessions: [Session]
    var body: some View {
        ForEach(sessions) { s in
            Button(app.sessionLabel(s)) { app.resume(s) }
        }
    }
}

struct ResumeMenu: View {
    var compact: Bool
    let sessions: [Session]
    var body: some View {
        Menu {
            SessionLinks(sessions:sessions)
        } label: {
            HStack(spacing:7) {
                Image(systemName:"clock.arrow.circlepath").font(.system(size:16))
                if !compact { Text("继续练习").type(13) }
            }.frame(minHeight:32)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("继续练习，\(sessions.count) 项未完成")
            .help("继续未完成的练习")
    }
}

/// The same text treatment is used for tabs inside a destination. It differs
/// from an action button, and does not ask the user to read a row of menus.
struct TextTab: View {
    let title: String
    let selected: Bool
    var count: Int?
    var run: ()->Void
    init(_ title: String, active: Bool, count: Int? = nil, run: @escaping ()->Void) {
        self.title = title; selected = active; self.count = count; self.run = run
    }
    var body: some View {
        Button(action:run) {
            HStack(alignment:.firstTextBaseline,spacing:7) {
                Text(title).type(14,selected ? .semibold : .regular)
                if let count { Text("\(count)").type(11,mono:true) }
            }
            .foregroundStyle(selected ? Color.ink : Color.quiet)
            .fixedSize()
            .padding(.vertical,7)
            .overlay(alignment:.bottom) { if selected { Rectangle().fill(Color.ink).frame(height:1) } }
            .contentShape(Rectangle())
        }.responsive(.link).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct BarAction: View {
    let title: String, icon: String
    let run: ()->Void
    init(_ title: String,_ icon: String,run: @escaping ()->Void) { self.title = title; self.icon = icon; self.run = run }
    var body: some View {
        Button(action:run) {
            HStack(spacing:7) {
                Image(systemName:icon).font(.system(size:14,weight:.regular))
                Text(title).type(14,.medium)
            }.fixedSize().padding(.vertical,6).contentShape(Rectangle())
        }.responsive(.link)
    }
}

struct ReviewBar: View {
    @EnvironmentObject private var app: Workspace
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Flow(spacing:26) {
                TextTab("复盘记录",active:app.page == .history) { app.reviewTab(.history) }
                TextTab("学习进度",active:app.page == .progress) { app.reviewTab(.progress) }
                TextTab("个人牌谱",active:app.page == .hands) { app.reviewTab(.hands) }
            }
            Hairline()
        }
    }
}
