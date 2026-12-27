import SwiftUI
import PokerCore
import Training

extension DiagramInk {
    // The edge markings repeat at every scale and on every chip. Submit
    // one path per face instead of twelve trigonometric stroke operations.
    private static let edgeMarks: Path = {
        var path = Path()
        for i in 0..<12 {
            let a = Double(i)*Double.pi/6
            path.move(to:.init(x:0.78*cos(a),y:0.27*sin(a)))
            path.addLine(to:.init(x:0.95*cos(a),y:0.324*sin(a)))
        }
        return path
    }()

    func chip(_ x:Double,_ y:Double,_ r:Double,light:Bool = false,alpha:Double = 1) {
        let b = sub(x,y,alpha:alpha)
        let tint = light ? Color(white:0.89) : black
        let mark = light ? black : Color(white:0.97)
        b.ellipse(0,r*0.15,r,r*0.35,Color(white:0.27))
        b.rect(-r,0,2*r,r*0.15,Color(white:0.24))
        b.ellipse(0,0,r,0.35*r,tint,Color(white:0.44),0.65)
        let face = b.sub(scaling:r)
        face.g.stroke(Self.edgeMarks,with:.color(mark),style:.init(lineWidth:1.9/r,lineCap:.round))
        b.ellipse(0,0,r*0.66,r*0.22,.clear,mark,0.65)
    }
    func stacks(_ columns:[LessonDemo.Measure],_ old:[LessonDemo.Measure],_ active:Int,_ caption:String,_ t:Double) {
        let count = columns.count, w = min(134,423/Double(count))
        let peak = max(1,columns.map(\.value).max() ?? 1,old.map(\.value).max() ?? 1)
        for (i,column) in columns.enumerated() {
            let x = 240+(Double(i)-Double(count-1)/2)*w
            let start = old.indices.contains(i) ? old[i].value : 0
            let value = mix(start,column.value,ease(t))
            let height = value/peak*8
            let on = i == active
            text(column.label,x,15,14,on ? ink:quiet,bold:on)
            if height < 0.01 {
                ellipse(x,96,31,10,.clear,Color.quiet.opacity(0.45),0.8)
            } else {
                let total = max(1,Int(ceil(height)))
                for j in 0..<total {
                    let depth = max(0,height-Double(j))
                    let opacity = min(1,depth*1.8)
                    let y = max(37,95-Double(j)*6.8-17*(1-opacity))
                    chip(x,y,31,light:!on,alpha:opacity)
                }
            }
            text(column.display,x,125,14,ink,mono:true,bold:on)
        }
        footer(caption)
    }
    func seats(_ map: LessonDemo.SeatMap,_ old:LessonDemo.SeatMap?,_ t:Double) {
        let anchors = [(82.0,45.0),(240.0,20.0),(398.0,45.0),(398.0,122.0),(240.0,147.0),(82.0,122.0)]
        ellipse(240,83.5,165,62,soft,quiet.opacity(0.55))
        ellipse(240,83.5,153,52,.clear,faint)
        let active = map.position
        let fraction = ease(t)
        for (i,seat) in ActionLedger.seats.enumerated() {
            let (cx,cy) = anchors[i]
            let highlighted = seat == active
            let color = highlighted ? paper : map.active.contains(seat) ? ink : quiet.opacity(0.5)
            rect(cx-28,cy-13,56,26,highlighted ? ink : paper,13,stroke:highlighted ? ink : faint)
            text(seat,cx,cy,13,color,mono:true,bold:highlighted)
            if seat == "BTN" {
                ellipse(cx-40,cy,9,9,ink); text("D",cx-40,cy,10,paper,mono:true,bold:true)
            }
            let moved = old.map { map.paid[i] > $0.paid[i] } ?? false
            if highlighted && moved && t < 1 {
                let dx = mix(cx,240,fraction),dy = mix(cy,84,fraction)-19*sin(.pi*fraction)
                chip(dx,dy,11,alpha:min(1,(1-t)*4))
            }
            if highlighted && !moved {
                let p = ease(min(1,t*1.6))
                rect(cx-33,cy-18,66,36,.clear,18,stroke:ink.opacity(1-p),width:1)
            }
        }
        let amount = map.moves[active]
        text(map.street+"   /   "+active+(amount.map { " "+$0 } ?? ""),240,68,13,quiet,mono:true)
        let worth = mix(old?.pot ?? map.pot,map.pot,fraction)
        text("POT  "+bb(worth),240,96,19,ink,mono:true,bold:true)
    }
    /// A chip in this demonstration represents 10 BB. Each one has a source
    /// and a destination. The last four are unmatched and never enter a pot.
    func layers(_ stage:Int,_ t:Double) {
        let labels = [["甲","乙","丙"],["主池","乙余","丙余"],["主池","边池","丙余"],["主池","边池","退还丙"]]
        let amounts = [[30,60,100],[90,30,70],[90,60,40],[90,60,40]]
        let counts = [3,6,10]
        for i in 0...2 {
            let x = 83+Double(i)*157
            text(labels[stage][i],x,14,14,stage == 0 || stage > i ? ink : quiet,bold:true)
            let n = amounts[stage][i]
            text("\(n) BB",x,125,14,ink,mono:true)
        }
        for (i,n) in counts.enumerated() { for j in 0..<n {
            let column = j < 3 ? 0 : j < 6 ? 1 : 2
            let rank = column == 0 ? i*3+j : column == 1 ? (i-1)*3+j-3 : j-6
            let moved = stage == 0 ? 1 : phase(t,j,n)
            let before = max(0,stage-1)
            let oldIndex = before > column ? column : i
            let newIndex = stage > column ? column : i
            let oldRank = before > column ? rank : j-3*before
            let newRank = stage > column ? rank : j-3*stage
            let x = 83+157*mix(Double(oldIndex),Double(newIndex),moved)
            let arc = (oldIndex != newIndex || stage == 3 && i == 2 && column == 2) ? 14*sin(.pi*moved) : 0
            let y = 93-6*mix(Double(oldRank),Double(newRank),moved)-arc
            chip(x,y,28,light:column==1)
        }}
        footer(["每枚 10 BB  ·  共 190 BB","第一层  30 × 3 = 90 BB","第二层  30 × 2 = 60 BB","90 + 60 + 40 = 190 BB"][stage])
    }
    func matrixArt(_ matrix:LessonDemo.Matrix,_ old:[String:Double],_ t:Double) {
        let side = 11.4
        for (i,name) in Cards.grid.enumerated() {
            let a = Double(i%13), b = Double(i/13)
            let x = 44+a*side, y = 10+b*side
            let value = mix(old[name] ?? 0,matrix.names[name] ?? 0,ease((t-0.3*(a+b)/24)/0.7))
            let level = matrix.names[name] == nil ? 0.04 : 0.10
            rect(x,y,side-1.1,side-1.1,ink.opacity(level+value*(1-level)))
            if name == matrix.focused { rect(x-1,y-1,side+0.9,side+0.9,.clear,0,stroke:ink,width:1.6) }
        }
        let parts = Cards.combos(matrix.focused)
        if let sample = parts.first {
            face(sample.a,292,62,57,rotation:-8)
            face(sample.b,339,62,57,rotation:8)
        }
        let f = matrix.names[matrix.focused].map { pct($0) } ?? "未列"
        text(matrix.focused+"   "+f,315,124,16,ink,mono:true,bold:true)
        text(matrix.label,315,149,13,quiet)
    }
}
