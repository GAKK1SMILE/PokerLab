import SwiftUI
import PokerCore
import Training

extension DiagramInk {
    func bars(_ columns:[LessonDemo.Measure],_ old:[LessonDemo.Measure],_ active:Int,_ limit:Double?,_ label:String,_ t:Double) {
        let values = (old+columns).map(\.value)+[limit ?? 0]
        let low = min(0,values.min() ?? 0)
        let high = max(0.000001,values.max() ?? 1,columns.allSatisfy { $0.display.contains("%") } ? 1 : 0)
        func at(_ x:Double) -> Double { 104+245*(x-low)/(high-low) }
        let origin = at(0)
        let spacing = min(46.0,112.0/Double(columns.count))
        let last = Double(columns.count-1)
        line(origin,16,origin,129,quiet.opacity(0.5),0.8)
        for (i,entry) in columns.enumerated() {
            let center = 70+(Double(i)-last/2)*spacing
            let before = old.indices.contains(i) ? old[i].value : 0
            let x = at(mix(before,entry.value,phase(t,i,columns.count)))
            let on = active == i || active == -1
            text(entry.label,92,center,14,on ? ink : quiet,anchor:.trailing)
            rect(104,center-6,245,12,ink.opacity(0.045))
            rect(min(x,origin),center-6,max(0.5,abs(x-origin)),12,on ? ink : ink.opacity(0.29))
            text(entry.display,362,center,14,on ? ink : quiet,mono:true,bold:on,anchor:.leading)
        }
        if let limit { line(at(limit),14,at(limit),130,ink,1,dashed:true) }
        footer(label)
    }

    func tilesArt(_ tiles:LessonDemo.Tiles,_ previous:LessonDemo.Tiles?,_ t:Double) {
        let g = tiles.groups, old = previous?.groups ?? []
        let total = max(0.0001,g.map(\.value).reduce(0,+)), prior = max(0.0001,old.map(\.value).reduce(0,+))
        let x0 = 28.0, width = 424.0
        var x = x0
        for (i,column) in g.enumerated() {
            let was = old.indices.contains(i) ? old[i].value/prior : column.value/total
            let end = i == g.count-1 ? x0+width : min(x0+width,x+width*mix(was,column.value/total,ease(t)))
            let color = i == 0 ? ink : i == 1 && g.count>2 ? ink.opacity(0.56) : ink.opacity(0.16)
            rect(x,54,max(0,end-x-1),32,color)
            let cell = width/Double(g.count)
            let mid = x0+(Double(i)+0.5)*cell
            rect(mid-35,110,9,9,color)
            text(column.label+" "+column.display,mid-20,114.5,13,ink,anchor:.leading)
            x = end
        }
        if total <= 28 && total.rounded() == total && total > 1 {
            for i in 1..<Int(total) {
                let u = x0+Double(i)*width/total
                line(u,54,u,86,paper,1.8)
            }
        }
        if let marker = tiles.marker {
            let position = mix(previous?.marker ?? 0,marker,ease(t))
            let cursor = x0+width*position
            line(cursor,38,cursor,95,ink,1.6)
            ellipse(cursor,38,4,4,ink)
            text("u = "+fmt(position),max(60,min(415,cursor)),19,14,ink,mono:true)
        } else { text("0",x0,34,12,quiet,mono:true); text(fmt(total),x0+width,34,12,quiet,mono:true) }
        footer(tiles.axis)
    }
    func tree(_ root:String,_ leaves:[LessonDemo.Measure],_ selected:Int,_ t:Double) {
        let count = leaves.count
        let step = min(57,122/Double(count-1))
        let start = 85-Double(count-1)/2*step
        for i in leaves.indices {
            let y = start+step*Double(i)
            let chosen = selected == i || selected == -1
            let color = chosen ? ink : quiet.opacity(0.55)
            var path = Path()
            path.move(to:.init(x:136,y:85))
            path.addCurve(to:.init(x:236,y:y),control1:.init(x:197,y:85),control2:.init(x:180,y:y))
            g.stroke(path,with:.color(faint),lineWidth:1.3)
            let fraction = phase(t,i,count)
            g.stroke(path.trimmedPath(from:0,to:fraction),with:.color(color),lineWidth:chosen ? 1.9:1.0)
            ellipse(236,y,4,4,chosen ? color : paper,color)
            text(leaves[i].label,251,y,14,chosen ? ink : quiet,anchor:.leading)
            text(leaves[i].display,459,y,14,chosen ? ink : quiet,mono:true,bold:chosen,anchor:.trailing)
        }
        rect(12,65,125,40,ink,4)
        text(root,74,85,13,paper,mono:true,bold:true)
    }

    func meter(_ actual:Double,_ target:Double,_ label:String,_ result:String,_ t:Double) {
        let a = 30+420*actual, b = 30+420*target
        line(30,79,450,79,ink.opacity(0.16),2)
        for tick in 0...10 {
            let x = 30+Double(tick)*42
            line(x,75,x,83,ink.opacity(0.28))
        }
        line(a,79,b,79,ink,3)
        line(b,66,b,98,ink,1.5)
        text("门槛 "+pct(target),max(60,min(420,b)),112,13,quiet,mono:true)
        ellipse(a,79,6,6,ink,paper)
        text(pct(actual),max(37,min(443,a)),51,19,ink,mono:true,bold:true)
        text(label,240,16,13,quiet)
        footer(result)
    }
    func interval(_ count:Int,_ n:Int,_ bounds:ClosedRange<Double>,_ prior:ClosedRange<Double>,_ target:Double?,_ p:Double) {
        let a = 28+424*mix(prior.lowerBound,bounds.lowerBound,p)
        let b = 28+424*mix(prior.upperBound,bounds.upperBound,p)
        let x = 28+424*Double(count)/Double(n)
        text("\(count) / \(n)  ·  "+pct(Double(count)/Double(n)),240,25,18,ink,mono:true,bold:true)
        line(28,82,452,82,faint,2)
        rect(a,71,b-a,22,ink.opacity(0.1))
        line(a,82,b,82,ink,2)
        for edge in [a,b] { line(edge,70,edge,94,ink,1.5) }
        ellipse(x,82,6,6,ink,paper)
        if let target {
            let xx = 28+424*target
            line(xx,54,xx,107,quiet,1.2,dashed:true)
            text("保本 "+pct(target),xx,122,12,quiet,mono:true)
        }
        text("0%",28,105,12,quiet,mono:true)
        text("100%",447,105,12,quiet,mono:true)
        footer("95% 区间   "+pct(bounds.lowerBound)+" – "+pct(bounds.upperBound))
    }
    func series(_ values:[Double],_ count:Int,_ baseline:Double) {
        let high = max(baseline,values.max() ?? 0)+0.4
        let low = min(baseline,values.min() ?? 0)-0.4
        func point(_ i:Int) -> CGPoint { .init(x:40+Double(i)*400/Double(max(1,values.count-1)),y:20+105*(high-values[i])/(high-low)) }
        let y = 20+105*(high-baseline)/(high-low)
        line(40,20,40,125,faint); line(40,125,445,125,faint)
        line(40,y,445,y,quiet,1,dashed:true)
        var path = Path()
        for i in 0..<min(count,values.count) {
            if i == 0 { path.move(to:point(i)) } else { path.addLine(to:point(i)) }
        }
        g.stroke(path,with:.color(ink),style:.init(lineWidth:2,lineJoin:.round))
        if count>0 {
            let last = point(min(count,values.count)-1)
            ellipse(last.x,last.y,4,4,ink)
        }
        footer("\(count) 手  /  虚线为理论均值 "+signed(baseline))
    }
    func payoff(_ first:[Double],_ second:[Double],_ i:Int,_ j:Int,_ note:String,_ t:Double) {
        for c in 0..<2 {
            text(c == 0 ? "左" : "右",214+Double(c)*100,16,14,quiet)
        }
        for (r,nums) in [first,second].enumerated() {
            let y = 52+Double(r)*48
            text(r == 0 ? "上" : "下",133,y,14,quiet)
            for c in 0..<2 {
                let x = 214+Double(c)*100
                let selected = (i == r || i == -1) && (j == c || j == -1)
                let p = selected ? ease(t) : 0.0
                rect(x-48,y-22,96,44,ink.opacity(0.055+0.945*p))
                text(fmt(nums[c],3),x,y,17,p>0.5 ? paper : ink,mono:true,bold:selected)
            }
        }
        footer(note)
    }
}
