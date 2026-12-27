import SwiftUI
import Content
import Training
import PokerCore

/// Only active players maintain a clock. Catalog thumbnails are static
/// vector drawings with a single, finite pointer transition.
@MainActor enum LessonImages {
    private static var cache: [String:LessonDemo] = [:]
    static func lesson(_ l:Level) -> LessonDemo? {
        if let value = cache[l.id] { return value }
        let demo = LessonDemo(level:l)
        cache[l.id] = demo
        return demo
    }
    static func term(_ c:Concept) -> LessonDemo? {
        if let value = cache[c.id] { return value }
        let demo = LessonDemo(concept:c)
        cache[c.id] = demo
        return demo
    }
}

struct DiagramFrame: View {
    let demo: LessonDemo
    let step: Int
    let fraction: Double
    var body: some View {
        Canvas { context,size in
            let base = IllustrationSize.detail
            let scale = min(size.width/base.width,size.height/base.height)
            context.translateBy(x:(size.width-base.width*scale)/2,y:(size.height-base.height*scale)/2)
            context.scaleBy(x:scale,y:scale)
            let ink = DiagramInk(g:context)
            let previous = step > 0 ? demo.steps[step-1].art : nil
            ink.paint(demo.steps[step].art,from:previous,fraction:fraction)
        }.accessibilityHidden(true)
    }
}

enum LessonCommand { case previous, next, toggle }

/// A play head belongs to one illustration. No timer is attached to a list
/// item. While reading a caption the diagram has no scheduled redraws.
struct LessonPlayback: Equatable {
    static let travel: TimeInterval = 0.65
    private(set) var index = 0
    private(set) var playing = false
    private(set) var start: Date?
    private var offset: TimeInterval = 0
    func elapsed(_ date:Date) -> TimeInterval {
        max(0,offset+(start.map { date.timeIntervalSince($0) } ?? 0))
    }
    func progress(_ date:Date) -> Double { min(1,elapsed(date)/Self.travel) }
    func duration(in demo:LessonDemo) -> TimeInterval {
        guard playing && index+1 < demo.steps.count else { return Self.travel }
        return max(2.8,min(6,1.15+0.102*Double(demo.steps[index].note.count)))
    }
    var redraws:[Date] {
        guard let start else { return [.distantPast] }
        let left = max(0,Self.travel-offset)
        let n = Int(ceil(left*30))
        return (0...n).map { start.addingTimeInterval(min(left,Double($0)/30)) }
    }
    mutating func select(_ step:Int,in demo:LessonDemo,animate:Bool,play:Bool = false,at date:Date = .now) {
        guard demo.steps.indices.contains(step) else { return }
        index = step
        playing = play && animate
        offset = animate ? 0 : Self.travel
        start = animate ? date : nil
    }
    mutating func pause(at now:Date = .now) {
        offset = elapsed(now); start = nil; playing = false
    }
    mutating func toggle(in demo:LessonDemo,at now:Date = .now) {
        if playing { pause(at:now); return }
        if index == demo.steps.count-1 && progress(now) >= 1 {
            select(0,in:demo,animate:true,play:true,at:now)
        } else { playing = true; start = now }
    }
    mutating func advance(in demo:LessonDemo,at now:Date = .now) {
        if playing && index+1 < demo.steps.count {
            select(index+1,in:demo,animate:true,play:true,at:now)
        } else {
            playing = false; offset = Self.travel; start = nil
        }
    }
}

struct LessonPlayer: View {
    let demo: LessonDemo
    var compact = false
    var inPanel = false
    @EnvironmentObject private var app: Workspace
    @Environment(\.pokerMotion) private var motion
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var player = LessonPlayback()
    @State private var appeared = false
    private func jump(_ to:Int) {
        player.select(to,in:demo,animate:motion && to == player.index+1)
    }
    var body: some View {
        let i = player.index
        let step = demo.steps[i]
        VStack(alignment:.leading,spacing:compact ? 5 : 9) {
            HStack(spacing:12) {
                Text("图解").captionPL()
                Text(step.title).type(15,.medium).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:5)
                controls(i)
            }
            TimelineView(.explicit(player.redraws)) { clock in
                DiagramFrame(demo:demo,step:i,fraction:motion ? player.progress(clock.date) : 1)
            }.frame(height:compact ? 153:172*min(zoom,1.18))
                .accessibilityHidden(true)
            HStack(spacing:5) {
                ForEach(demo.steps.indices,id:\.self) { n in
                    Button { jump(n) } label: {
                        Rectangle().fill(n <= i ? Color.ink : Color.ink.opacity(0.14))
                            .frame(height:2).padding(.vertical,5).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("第 \(n+1) 步，"+demo.steps[n].title)
                        .accessibilityAddTraits(n == i ? .isSelected : [])
                        .help(demo.steps[n].title)
                }
            }
            ZStack(alignment:.topLeading) {
                ForEach(demo.steps.indices,id:\.self) { n in
                    Text(demo.steps[n].note).type(14)
                        .lineSpacing(4).fixedSize(horizontal:false,vertical:true).frameLeft()
                        .opacity(n == i ? 1 : 0).accessibilityHidden(n != i)
                }
            }.animation(motion ? .easeOut(duration:0.18) : nil,value:i)
        }.padding(.horizontal,18).padding(.top,compact ? 6 : 10).padding(.bottom,compact ? 10 : 16)
            .background(Color.wash)
            .accessibilityElement(children:.contain)
            .accessibilityLabel("教学图解，第 \(i+1) 步，共 \(demo.steps.count) 步")
            .onAppear {
                guard !appeared else { return }
                appeared = true
                player.select(0,in:demo,animate:motion,play:motion)
            }
            .onChange(of:app.panel?.id) { _,panel in
                if !inPanel && panel != nil { player.pause() }
            }
            .onReceive(app.lessonCommands) { event in
                guard inPanel == (app.panel != nil) else { return }
                switch event {
                case .previous: jump(i-1)
                case .next: jump(i+1)
                case .toggle: if motion { player.toggle(in:demo) }
                }
            }
            .onChange(of:motion) { _,on in
                if !on { player.select(i,in:demo,animate:false) }
            }
            .onDisappear { player.pause() }
            .task(id:player) {
                let initial = player
                guard initial.start != nil else { return }
                let left = initial.duration(in:demo)-initial.elapsed(.now)
                do { try await Task.sleep(for:.seconds(max(0,left))) }
                catch { return }
                if !Task.isCancelled && initial == player { player.advance(in:demo) }
            }
    }

    private func controls(_ index:Int) -> some View {
        HStack(spacing:6) {
            Text("\(index+1) / \(demo.steps.count)").captionPL(true).padding(.trailing,4)
            control("chevron.left","上一步图解") { jump(index-1) }.disabled(index == 0)
            if motion {
                let last = !player.playing && player.start == nil && index == demo.steps.count-1 && player.progress(.now) >= 1
                control(player.playing ? "pause.fill" : last ? "arrow.counterclockwise" : "play.fill",
                        player.playing ? "暂停图解" : last ? "重播图解" : "播放图解") { player.toggle(in:demo) }
            } else {
                control("arrow.counterclockwise","回到第一步") { jump(0) }
            }
            control("chevron.right","下一步图解") { jump(index+1) }.disabled(index+1 >= demo.steps.count)
        }.fixedSize()
    }
    private func control(_ icon:String,_ title:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:13,weight:.medium))
                .frame(width:26,height:30).contentShape(Rectangle())
        }.responsive(.icon).help(title).accessibilityLabel(title)
    }
}
