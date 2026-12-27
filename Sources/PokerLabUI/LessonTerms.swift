import SwiftUI
import Content
import Training

/// Lead with the terms taught by this lesson. Definitions stay in context.
/// Prerequisites and longer reference sets can be opened as needed.
struct LessonTerms:View {
    let level:Level
    let terms:[Concept]
    var concise = false
    @State private var expanded = false
    var body:some View {
        let groups = CourseTerms(level:level,terms:terms)
        VStack(alignment:.leading,spacing:15) {
            if !concise { Subhead("本关概念") }
            ForEach(groups.core) { item in TermLink(k:item,definition:!concise) }
            if !groups.more.isEmpty {
                Fold(groups.disclosure,open:$expanded) {
                    ForEach(groups.more) { item in TermLink(k:item) }
                }
            }
        }.frameLeft()
    }
}

struct TermLink: View {
    @EnvironmentObject var app: Workspace
    @State private var pointing = false
    let k: Concept
    var definition = false
    var body: some View {
        Button { app.openConcept(k.id) } label: {
            HStack(alignment:definition ? .top:.center,spacing:12) {
                LessonMark(demo:LessonImages.term(k),active:pointing)
                VStack(alignment:.leading,spacing:5) {
                    Text(k.zh).type(15,.medium).fixedSize(horizontal:false,vertical:true)
                    Text(definition ? k.definition:k.en).captionPL().lineSpacing(3)
                        .fixedSize(horizontal:false,vertical:true)
                }.frameLeft()
                Image(systemName:"arrow.up.right").font(.system(size:11)).foregroundStyle(Color.quiet)
            }.contentShape(Rectangle())
        }.responsive().onHover { pointing = $0 }.help(k.zh+"  /  "+k.en)
    }
}
