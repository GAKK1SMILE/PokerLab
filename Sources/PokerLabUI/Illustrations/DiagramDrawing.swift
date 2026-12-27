import SwiftUI
import PokerCore
import Training

/// All artwork uses a common 480 × 170 drawing space. The letters and the
/// vector geometry are drawn at the window's backing scale, never as bitmaps.
struct DiagramInk {
    let g: GraphicsContext
    let ink = Color.ink, quiet = Color.quiet, faint = Color.rule
    let paper = Color.paper, soft = Color.wash
    let black = Color(white:0.09)
    func text(_ value:String,_ x:Double,_ y:Double,_ size:Double = 14,_ color:Color = .ink,
              mono:Bool = false,bold:Bool = false,anchor:UnitPoint = .center) {
        let title = Text(verbatim:value).font(.system(size:size,weight:bold ? .semibold : .regular,design:mono ? .monospaced : .default)).foregroundStyle(color)
        g.draw(title,at:CGPoint(x:x,y:y),anchor:anchor)
    }
    func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ fill:Color,_ radius:Double = 0,stroke:Color? = nil,width:Double = 1) {
        let p = Path(roundedRect:CGRect(x:x,y:y,width:max(w,0),height:max(h,0)),cornerRadius:radius)
        g.fill(p,with:.color(fill))
        if let stroke { g.stroke(p,with:.color(stroke),lineWidth:width) }
    }
    func ellipse(_ x:Double,_ y:Double,_ rx:Double,_ ry:Double,_ color:Color,_ stroke:Color? = nil,_ width:Double = 1) {
        let p = Path(ellipseIn:CGRect(x:x-rx,y:y-ry,width:2*rx,height:2*ry))
        g.fill(p,with:.color(color))
        if let stroke { g.stroke(p,with:.color(stroke),lineWidth:width) }
    }
    func line(_ x:Double,_ y:Double,_ x2:Double,_ y2:Double,_ color:Color,_ width:Double = 1, dashed:Bool = false) {
        var path = Path()
        path.move(to:.init(x:x,y:y)); path.addLine(to:.init(x:x2,y:y2))
        g.stroke(path,with:.color(color),style:.init(lineWidth:width,lineCap:.round,dash:dashed ? [4,5] : []))
    }
    func mix(_ a:Double,_ b:Double,_ p:Double) -> Double { a+(b-a)*p }
    func ease(_ x:Double) -> Double {
        let t = max(0,min(1,x))
        return t*t*(3-2*t)
    }
    func phase(_ x:Double,_ n:Int,_ count:Int) -> Double {
        ease((x-0.28*Double(n)/Double(max(1,count-1)))/0.72)
    }
    func sub(_ x:Double = 0,_ y:Double = 0,angle:Double = 0,alpha:Double = 1,scaling:Double = 1) -> Self {
        var context = g
        context.translateBy(x:x,y:y)
        context.rotate(by:.degrees(angle))
        context.opacity *= max(0,min(1,alpha))
        context.scaleBy(x:scaling,y:scaling)
        return .init(g:context)
    }
    func footer(_ label:String) { text(label,240,151,14,ink,mono:true,bold:true) }
    func paint(_ art:LessonDemo.Art,from previous:LessonDemo.Art?,fraction t:Double) {
        let a = ease(t)
        switch art {
        case .cards(let cards):
            var old: LessonDemo.CardsOnTable?
            if case .cards(let h) = previous { old = h }
            hand(cards,old,t)
        case .outs(let straight,let flush,let step): draws(straight,flush,step,t)
        case .combos(let hands,let blocked,let focus):
            var old: [Int] = []
            if case .combos(_,let dead,_) = previous { old = dead }
            combos(hands,blocked,old,focus,t)
        case .stacks(let columns,let active,let caption):
            var old = [LessonDemo.Measure]()
            if case .stacks(let entries,_,_) = previous { old = entries }
            stacks(columns,old,active,caption,t)
        case .seats(let map):
            var old: LessonDemo.SeatMap?
            if case .seats(let prior) = previous { old = prior }
            seats(map,old,t)
        case .split(let stage): layers(stage,t)
        case .range(let matrix):
            var old: [String:Double] = [:]
            if case .range(let prior) = previous { old = prior.names }
            matrixArt(matrix,old,t)
        case .bars(let columns,let i,let limit,let label):
            var old = [LessonDemo.Measure]()
            if case .bars(let group,_,_,_) = previous { old = group }
            bars(columns,old,i,limit,label,t)
        case .tiles(let tiles):
            var old: LessonDemo.Tiles?
            if case .tiles(let value) = previous { old = value }
            tilesArt(tiles,old,t)
        case .branches(let root,let leaves,let selected): tree(root,leaves,selected,t)
        case .threshold(let actual,let hurdle,let label,let outcome):
            var prior = actual, base = hurdle
            if case .threshold(let value,let value2,_,_) = previous { prior = value; base = value2 }
            meter(mix(prior,actual,a),mix(base,hurdle,a),label,outcome,t)
        case .interval(let k,let n,let bounds,let threshold):
            var prior = 0.0...1.0
            if case .interval(_,_,let range,_) = previous { prior = range }
            interval(k,n,bounds,prior,threshold,a)
        case .series(let values,let n,let lineValue):
            var prior = 0
            if case .series(_,let last,_) = previous { prior = last }
            series(values,Int(mix(Double(prior),Double(n),a).rounded()),lineValue)
        case .game(let top,let bottom,let i,let j,let note): payoff(top,bottom,i,j,note,t)
        }
    }
}
