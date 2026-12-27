import SwiftUI
import Training
import PokerCore

extension LessonDemo.CardsOnTable {
    var symbolCards:[Int] {
        if featured.count == 5 {
            let cards = dealt.filter(featured.contains)
            let grouped = Dictionary(grouping:cards) { $0%13 }
            let wheel = Set(grouped.keys) == Set([12,0,1,2,3])
            func key(_ c:Int) -> Int {
                let r = c%13
                return (grouped[r]?.count ?? 0)*16+(wheel && r==12 ? -1:r)
            }
            return cards.sorted { key($0) > key($1) }
        }
        if featured.count >= 2 { return dealt.filter(featured.contains) }
        return hero.isEmpty ? board : hero
    }
}

extension DiagramInk {
    func fan(_ cards:[Int],spread:Double,tiny:Bool,hidden:Bool = false) {
        guard !cards.isEmpty else { return }
        let layout = CardFanLayout(count:cards.count,spread:spread,tiny:tiny)
        for (j,c) in cards.enumerated() {
            let pose = layout.pose(j)
            if layout.compactFace && !hidden {
                let v = sub(pose.x,pose.y,angle:pose.degrees)
                let color = [1,2].contains(c/13) ? Color.heart : black
                v.rect(-layout.width/2,-layout.height/2,layout.width,layout.height,.white,1,
                       stroke:Color(white:0.61),width:layout.stroke)
                v.text(Cards.ranks[c%13],-2.4,-3.8,7.8,color,bold:true)
                v.text(Cards.suits[c/13],-2.4,3.4,7.4,color)
            } else {
                face(c,pose.x,pose.y,layout.width,back:hidden,rotation:pose.degrees,
                     small:tiny || cards.count>3,faceOffset:!tiny && cards.count>3 ? -4:0)
            }
        }
    }
}

private struct HoverKey: EnvironmentKey {
    static let defaultValue: LessonHover? = nil
}
extension EnvironmentValues {
    var lessonHover: LessonHover? {
        get { self[HoverKey.self] }
        set { self[HoverKey.self] = newValue }
    }
}

/// A fast sweep of the trackpad should never flash a series of illustrations.
/// Only the optional space below the area index observes these updates.
@MainActor final class LessonHover: ObservableObject {
    @Published private(set) var current: LessonDemo?
    private var pending: Task<Void,Never>?
    private var hoverID: String?
    func point(at demo:LessonDemo,active:Bool) {
        guard active || hoverID == demo.id else { return }
        pending?.cancel()
        hoverID = active ? demo.id:nil
        pending = Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.milliseconds(active ? 210:85)) } catch { return }
            if !Task.isCancelled { self?.current = active ? demo:nil }
        }
    }
    func clear() { pending?.cancel(); current = nil; hoverID = nil }
}

struct DirectoryPreview: View {
    @ObservedObject var hover: LessonHover
    @AppStorage("PL.zoom") private var zoom = 1.0
    var body: some View {
        if let demo = hover.current {
            VStack(alignment:.leading,spacing:8) {
                Hairline()
                Caption(demo.id+"  /  "+String(demo.steps.count)+" 步").padding(.top,5)
                HoverDrawing(demo:demo).id(demo.id)
                    .frame(height:IllustrationSize.preview.height*zoom)
                Text(demo.steps.last!.title).type(13,.medium)
                    .lineLimit(1).minimumScaleFactor(0.78)
            }.frameLeft().accessibilityHidden(true).allowsHitTesting(false)
        }
    }
}

private struct HoverDrawing: View {
    let demo:LessonDemo
    @Environment(\.pokerMotion) private var motion
    @State private var spread = false
    var body: some View {
        let art = demo.steps.last!.art, value = !motion || spread ? 1.0:0.0
        PreviewFrame(art:art,amount:value)
            .onAppear { withAnimation(motion ? .easeOut(duration:0.48):nil) { spread = true } }
    }
}

struct PreviewFrame: View {
    let art:LessonDemo.Art
    let amount:Double
    var body:some View {
        switch art {
        case .cards,.outs,.stacks,.split,.seats,.combos: HoverObject(art:art,amount:amount)
        default: LessonSymbol(art:art,amount:amount)
        }
    }
}

private struct HoverObject: View, Animatable {
    let art:LessonDemo.Art
    var amount:Double
    var animatableData:Double {
        get { amount }
        set { amount = newValue }
    }
    var body: some View {
        Canvas { context,size in
            let s = min(size.width/IllustrationSize.preview.width,size.height/IllustrationSize.preview.height)
            context.translateBy(x:size.width/2,y:size.height/2)
            context.scaleBy(x:s,y:s)
            let pen = DiagramInk(g:context)
            let p = min(1,max(0,amount))
            switch art {
            case .cards(let table):
                pen.fan(table.symbolCards,spread:p,tiny:false,hidden:table.conceal>0)
            case .outs(let a,let b,_):
                let rows = [a,b.filter { !a.contains($0) }].filter { !$0.isEmpty }
                for (j,row) in rows.enumerated() {
                    let y = rows.count == 2 ? (j == 0 ? -18.0:18.0):0
                    for (i,c) in row.enumerated() {
                        let x = Double(i)-Double(row.count-1)/2
                        pen.face(c,x*(17+6*p),y,21,highlight:a.contains(c) && b.contains(c),small:true)
                    }
                }
            case .stacks(let values,let active,_):
                let peak = values.map(\.value).max() ?? 0
                for (i,entry) in values.enumerated() {
                    let x = (Double(i)-Double(values.count-1)/2)*(210/Double(values.count))
                    let n = Int(ceil(8*entry.value/max(peak,1)))
                    for k in 0..<n { pen.chip(x*p,19-5*Double(k),23,light:i != active) }
                }
            case .split:
                for i in 0..<3 {
                    for k in 0..<[9,6,4][i] {
                        pen.chip(Double(i-1)*66*p,20-Double(k)*5,26,light:i==1)
                    }
                }
            case .seats(let map):
                pen.ellipse(0,0,75,35,pen.soft,pen.quiet)
                for i in 0..<6 {
                    let a = (Double(i)-1)*Double.pi/3-Double.pi/2
                    let x = 87*cos(a), y = 35*sin(a)
                    let seat = ActionLedger.seats[i], on = seat == map.position
                    pen.rect(x-19,y-10,38,20,on ? pen.ink:pen.paper,10,stroke:on ? pen.ink:pen.faint)
                    pen.text(seat,x,y,11,on ? pen.paper:pen.ink,mono:true)
                    if on { pen.chip(x*(1-p),y*(1-p),11) }
                }
            case .combos(let hands,let gone,_):
                let picked = Array(hands.filter { !$0.conflicts(gone) }.prefix(3))
                for (i,pair) in picked.enumerated() {
                    let x = (Double(i)-Double(picked.count-1)/2)*68*(0.90+0.10*p)
                    pen.sub(x,0,scaling:picked.count == 1 ? 1:0.63).fan(pair.cards,spread:p,tiny:false)
                }
            default: break
            }
        }
    }
}
