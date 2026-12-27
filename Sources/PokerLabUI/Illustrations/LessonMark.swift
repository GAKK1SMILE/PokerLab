import SwiftUI
import PokerCore
import Training

enum IllustrationSize {
    static let symbol = CGSize(width:66,height:36)
    static let preview = CGSize(width:214,height:96)
    static let detail = CGSize(width:480,height:170)
}
struct LessonMark: View {
    let demo: LessonDemo?
    var active: Bool
    @Environment(\.pokerMotion) private var motion
    @Environment(\.lessonHover) private var hover
    var body: some View {
        Group {
            if let demo {
                LessonSymbol(art:demo.steps.last!.art,amount:active && motion ? 1 : 0)
                    .animation(motion ? .spring(duration:0.42,bounce:0.15) : nil,value:active)
            } else {
                Image(systemName:"rectangle.stack").foregroundStyle(Color.quiet)
            }
        }.frame(width:IllustrationSize.symbol.width,height:IllustrationSize.symbol.height).allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of:active) { _,on in
            if let demo { hover?.point(at:demo,active:on) }
        }
        .onDisappear { if active, let demo { hover?.point(at:demo,active:false) } }
    }
}
struct LessonSymbol: View, Animatable {
    let art: LessonDemo.Art
    var amount: Double
    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }
    var body: some View {
        Canvas { c,size in
            c.translateBy(x:size.width/2,y:size.height/2)
            let factor = min(size.width/IllustrationSize.symbol.width,size.height/IllustrationSize.symbol.height)
            c.scaleBy(x:factor,y:factor)
            let ink = DiagramInk(g:c)
            let p = min(1,max(0,amount))
            switch art {
            case .cards(let hand):
                let list = hand.symbolCards
                ink.fan(list,spread:p,tiny:true,hidden:hand.conceal>0)
            case .outs(let straight,let flush,_):
                let overlap = straight.filter(flush.contains)
                let extras = (straight+flush).filter { !overlap.contains($0) }
                ink.fan(Array((overlap+extras).prefix(3)),spread:p,tiny:true)
            case .combos(let hands,let blocked,_):
                let count = min(6,hands.count)
                let columns = count <= 2 || count == 4 ? 2:3
                let rows = (count+columns-1)/columns
                let width = columns == 2 ? 9.25:8.0
                for i in 0..<count {
                    let row = i/columns
                    let rowCount = min(columns,count-row*columns)
                    let x = (Double(i%columns)-Double(rowCount-1)/2)*(19.5+2.5*p)
                    let y = (Double(row)-Double(rows-1)/2)*(15.5+p)
                    let pair = hands[i]
                    let alpha = pair.conflicts(blocked) ? 0.25:1
                    let offset = (width+0.9+p*0.6)/2
                    ink.face(pair.a,x-offset,y,width,alpha:alpha,small:true)
                    ink.face(pair.b,x+offset,y,width,alpha:alpha,small:true)
                }
            case .stacks,.split:
                for i in 0..<5 { ink.chip(-5+Double(i>2 ? 10 : -8)*p,9-Double(i)*3,13) }
                for i in 0..<3 { ink.chip(9+p*4,11-Double(i)*3.2-p*3,10,light:true) }
            case .seats(let seats):
                ink.ellipse(0,0,19,11,ink.paper,ink.quiet,0.9)
                for i in 0..<6 {
                    let angle = (Double(i)-1)*Double.pi/3-Double.pi/2
                    let on = ActionLedger.seats[i] == seats.position
                    let x = cos(angle)*(21+2*p), y = sin(angle)*(10.5+1.35*p)
                    ink.ellipse(x,y,on ? 4:2.5,on ? 4:2.5,on ? ink.ink : ink.paper,ink.ink,0.9)
                }
                ink.ellipse(-9+15*p,0,2,2,ink.ink)
            case .range(let matrix):
                for i in 0..<49 {
                    let x = Double(i%7)-3, y = Double(i/7)-3
                    let side = 3.6+p*0.85
                    let names = [0,1,2,4,6,8,11]
                    let cell = Cards.grid[names[i/7]*13+names[i%7]]
                    let color = ink.ink.opacity(0.12+0.88*(matrix.names[cell] ?? 0))
                    ink.rect(x*side-1.5,y*side-1.5,side-0.8,side-0.8,color)
                }
            case .bars(let values,_,_,_):
                let high = values.map { abs($0.value) }.max() ?? 1
                let width = min(10,32/Double(values.count))
                for (i,v) in values.enumerated() {
                    let height = 4+abs(v.value)/max(0.01,high)*18+6*p
                    ink.rect((Double(i)-Double(values.count)/2)*width,12-height,width-2,height,ink.ink.opacity(0.45+0.55*Double(i+1)/Double(values.count)))
                }
            case .tiles(let tiles):
                let total = tiles.groups.map(\.value).reduce(0,+)
                let filled = Int((15*tiles.groups[0].value/total).rounded())
                for i in 0..<15 {
                    let x = Double(i%5)-2, y = Double(i/5)-1
                    ink.ellipse(x*(7+p),y*(7+p),2.8,2.8,i < filled ? ink.ink : ink.ink.opacity(0.17))
                }
            case .branches:
                for i in -1...1 {
                    let x = 14+4*p,y = Double(i)*(10+2*p)
                    ink.line(-14,0,x,y,ink.quiet)
                    ink.ellipse(x,y,2.8,2.8,ink.paper,ink.ink)
                }
                ink.ellipse(-14,0,4,4,ink.ink)
            case .threshold(let a,let b,_,_):
                ink.line(-21,1,21,1,ink.quiet)
                let target = -19+38*b
                ink.line(target,-6,target,8,ink.ink)
                let x = -19+38*a+(a<0.6 ? 6 : -6)*(1-p)
                ink.ellipse(x,1,4,4,ink.ink)
            case .interval:
                for i in 0..<3 {
                    let y = Double(i-1)*10, r = 19-Double(i)*4-4*p
                    ink.line(-r,y,r,y,ink.ink); ink.line(-r,y-2,-r,y+2,ink.ink); ink.line(r,y-2,r,y+2,ink.ink)
                    ink.ellipse(1,y,2.5,2.5,ink.ink)
                }
            case .series:
                let heights: [Double] = [9,1,5,-9,-3,-4,-11]
                for i in 1..<heights.count {
                    let x = Double(i)*6-18
                    ink.line(x-6,heights[i-1]*(1+p*0.4),x,heights[i]*(1+p*0.4),ink.ink,1.5)
                }
            case .game:
                for i in 0..<4 {
                    let x = Double(i%2)*(17+2*p)-16-p
                    let y = Double(i/2)*(14+2*p)-13-p
                    ink.rect(x,y,15,12,i%3 == 0 ? ink.ink : ink.ink.opacity(0.14),1)
                }
            }
        }
    }
}

struct HoverPreview<Body:View>: View {
    @State private var pointing = false
    @ViewBuilder let contents: (Bool)->Body
    var body: some View { contents(pointing).onHover { pointing = $0 } }
}
