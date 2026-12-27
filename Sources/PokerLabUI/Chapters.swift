import SwiftUI
import Content
import Training

/// A chapter opens directly on its eight lessons. Changing topics replaces
/// this page, so the back button always returns to the six illustrations.
struct ChapterPage: View {
    @EnvironmentObject private var app:Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    let topic:Topic
    let width:CGFloat
    private var wide:Bool { width/zoom >= 946 }
    private var peers:[Topic] { app.course.topics(in:topic.areaId) }
    private var lessons:[Level] { app.course.levels(in:topic.id) }
    private var progress:CourseProgress { app.courseProgress }
    private var start:Level? { progress.suggestion(in:lessons) }
    var body:some View {
        let sequence = app.course.areaLevels(topic.areaId)
        VStack(alignment:.leading,spacing:16) {
            HStack(alignment:.center,spacing:16) {
                Caption(topic.areaId)
                Heading(app.course.area(topic.areaId)?.title ?? topic.title)
                if wide { Caption("已练 \(progress.count(in:sequence)) / \(sequence.count) 关") }
                Spacer(minLength:4)
                if let next = start {
                    let resume = progress.draft(for:next.id) != nil
                    let label = resume ? "继续" : progress.count(in:lessons)>0 ? "接着学":"开始"
                    Button(label+"  "+next.id+" →") { app.openLesson(next) }.block(.dark,small:!wide).fixedSize()
                        .help(next.title)
                } else { Label("本专题已练完",systemImage:"checkmark").captionPL().fixedSize() }
            }
            Hairline()
            if wide {
                HStack(alignment:.top,spacing:26) {
                    index.frame(width:234*zoom)
                    Rectangle().fill(Color.rule).frame(width:1)
                    outline.frameLeft().environment(\.lessonHover,app.lessonHover)
                }.fixedSize(horizontal:false,vertical:true)
            } else {
                HStack(spacing:14) {
                    Menu {
                        ForEach(peers) { item in
                            Button(item.id+"  "+item.title) { app.go(.chapter(item.id)) }
                        }
                    } label: {
                        HStack {
                            Text(topic.id+"  "+topic.title).type(15,.medium)
                            Image(systemName:"chevron.down").font(.system(size:11))
                        }
                    }.fixedSize().menuStyle(.borderlessButton).menuIndicator(.hidden)
                        .accessibilityLabel("切换专题")
                    Spacer()
                    Caption("已练 \(progress.count(in:lessons)) / \(lessons.count) 关")
                }
                outline
            }
        }.onDisappear { app.lessonHover.clear() }
    }
    private var index:some View {
        VStack(alignment:.leading,spacing:5) {
            Caption("专题").padding(.leading,12).padding(.bottom,6)
            ForEach(peers) { item in
                let current = item.id == topic.id
                let group = app.course.levels(in:item.id)
                Button { app.go(.chapter(item.id)) } label: {
                    VStack(alignment:.leading,spacing:10) {
                        HStack(alignment:.firstTextBaseline,spacing:8) {
                            Caption(item.id)
                            Text(item.title).type(14,current ? .semibold:.regular)
                                .fixedSize(horizontal:false,vertical:true).frameLeft()
                            Text("\(progress.count(in:group))/\(group.count)").captionPL(true).fixedSize()
                        }
                        HStack(spacing:3) {
                            ForEach(group) { item in
                                Rectangle().fill(progress.practiced.contains(item.id) ? Color.ink:Color.ink.opacity(0.12)).frame(height:2)
                            }
                        }.accessibilityHidden(true)
                    }.padding(12).frameLeft().background(current ? Color.wash:Color.clear)
                        .overlay(alignment:.leading) { if current { Rectangle().fill(Color.ink).frame(width:2) } }
                        .contentShape(Rectangle())
                }.responsive(.row).accessibilityAddTraits(current ? .isSelected:[])
            }
            DirectoryPreview(hover:app.lessonHover).padding(.horizontal,10).padding(.top,18)
        }
    }
    private var outline:some View {
        VStack(alignment:.leading,spacing:0) {
            ForEach(lessons) { item in
                ChapterLesson(level:item,showProgress:wide)
                Hairline()
            }
            if let next = app.course.followingTopic(topic.id) {
                let cross = topic.areaId != next.areaId
                let title = cross ? (app.course.area(next.areaId)?.title ?? next.title) : next.title
                Button { app.go(.chapter(next.id)) } label: {
                    HStack(spacing:12) {
                        Caption(cross ? "下一个训练区":"下一专题")
                        Text((cross ? next.areaId:next.id)+"  "+title).type(14,.medium)
                        Spacer()
                        Image(systemName:"arrow.right").font(.system(size:14))
                    }.padding(.vertical,14).contentShape(Rectangle())
                }.responsive()
            } else {
                Button("回到图录 →") { app.navigate(.gallery) }.block(.link).padding(.top,10)
            }
        }
    }
}

struct ChapterLesson:View {
    @EnvironmentObject private var app:Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var pointing = false
    let level:Level
    let showProgress:Bool
    var body:some View {
        let done = app.courseProgress.practiced.contains(level.id)
        let pending = app.courseProgress.draft(for:level.id) != nil
        HStack(spacing:14) {
            Button { app.go(.level(level.id)) } label: {
                HStack(spacing:14) {
                    Caption(level.id).frame(width:41*zoom,alignment:.leading)
                    LessonMark(demo:LessonImages.lesson(level),active:pointing)
                    VStack(alignment:.leading,spacing:5) {
                        Text(level.title).type(15,.medium)
                        Text(level.task).type(13).foregroundStyle(Color.quiet).lineSpacing(2)
                    }.fixedSize(horizontal:false,vertical:true).frameLeft()
                    if pending {
                        Text("进行中").type(12,.medium).fixedSize()
                    } else if let stars = app.highestStars[level.id] {
                        Label("\(stars)",systemImage:"star.fill").type(12,mono:true).fixedSize()
                    } else if done {
                        if showProgress { Label("已练",systemImage:"checkmark").captionPL().fixedSize() }
                        else { Image(systemName:"checkmark").font(.system(size:12)).accessibilityLabel("已练") }
                    }
                }.padding(.vertical,11).contentShape(Rectangle())
            }.responsive(.row).onHover { pointing = $0 }
            Tool(app.user.favorites.contains(level.id) ? "bookmark.fill":"bookmark","收藏 "+level.title) {
                app.favorite(level.id)
            }
        }
    }
}
