import SwiftUI
import Training
import PokerCore

extension DiagramInk {
    func face(_ card:Int,_ x:Double,_ y:Double,_ w:Double,highlight:Bool = false,
              back:Bool = false,rotation:Double = 0,alpha:Double = 1,small:Bool = false,faceOffset:Double = 0) {
        guard (0..<52).contains(card) else { return }
        let v = sub(x,y,angle:rotation,alpha:alpha)
        let h = 1.4*w
        let color = [1,2].contains(card/13) ? Color.heart : black
        v.rect(-w/2,-h/2,w,h,back ? black : Color(white:0.995),0.07*w,
               stroke:highlight ? ink : Color(white:0.61),width:highlight ? 1.8 : 0.75)
        if back {
            v.rect(-w*0.41,-h*0.43,w*0.82,h*0.86,.clear,1.5,stroke:.white.opacity(0.8),width:0.7)
            v.text("?",0,0,w*0.43,.white,mono:true)
            return
        }
        let rank = Cards.ranks[card%13], suit = Cards.suits[card/13]
        if small {
            v.text(rank,faceOffset,-h*0.19,w*0.48,color,bold:true)
            v.text(suit,faceOffset,h*0.17,w*0.50,color)
        } else {
            v.text(rank,-w*0.31,-w*0.47,w*0.28,color,bold:true)
            v.text(suit,0,0,w*0.64,color)
            v.sub(0,0,angle:180).text(rank,-w*0.31,-w*0.47,w*0.28,color,bold:true)
        }
    }
    private func cardX(_ table:LessonDemo.CardsOnTable,_ index:Int) -> Double {
        let both = !table.hero.isEmpty && !table.board.isEmpty
        let gap = both ? 13.0 : 0.0
        let spacing = 61.0
        let span = Double(table.dealt.count-1)*spacing + gap
        return 240-span/2 + Double(index)*spacing+(index >= table.hero.count ? gap : 0)
    }
    func hand(_ now: LessonDemo.CardsOnTable,_ old: LessonDemo.CardsOnTable?,_ t:Double) {
        let shown = now.dealt, prior = old?.dealt ?? []
        let u = ease(t)
        for (i,card) in shown.enumerated() {
            let x = cardX(now,i)
            let was = prior.firstIndex(of:card)
            let a = phase(t,i,shown.count)
            let delayed = was == nil ? a : 1
            let oldX: Double
            if let was,let old { oldX = cardX(old,was) }
            else {
                // On a seven-card board the first card enters near the
                // left edge. Reserve its rotated half-width before it moves.
                let start = CardFootprint(width:54,height:54*1.4,stroke:1.8,degrees:10)
                oldX = max(x-19,start.x+5)
            }
            let selected = now.featured.contains(card)
            let before = old?.featured.contains(card) ?? false
            let dim = !now.featured.isEmpty && !selected ? 0.37 : 1.0
            let oldDim = (old?.featured.isEmpty ?? true) || before ? 1.0 : 0.37
            let lift = mix(before ? -8 : 0,selected ? -8 : 0,u)
            let alpha = delayed * mix(oldDim,dim,u)
            let facedown = i >= shown.count-now.conceal
            let y = 76+lift-18*(1-delayed)
            face(card,mix(oldX,x,was == nil ? a : u),y,54,highlight:selected,back:facedown,
                 rotation:-10*(1-delayed),alpha:alpha)
            if selected { line(x-9,122,x+9,122,ink.opacity(u),1.6) }
        }
        footer(now.legend)
    }
    func draws(_ straight:[Int],_ flush:[Int],_ step:Int,_ t:Double) {
        let a = ease(t)
        let count = Set(straight+flush).count
        func column(_ i:Int,_ n:Int) -> Double { 266+(Double(i)-Double(n-1)/2)*42 }
        if straight.isEmpty {
            text("同花",17,74,14,quiet,anchor:.leading)
            for (i,c) in flush.enumerated() {
                let p = phase(t,i,flush.count)
                face(c,column(i,flush.count),74-12*(1-p),34,alpha:p,small:true)
            }
            footer("补花  \(count) 张")
            return
        }
        let y = flush.isEmpty ? 74 : mix(75,39,step == 0 ? 0 : step == 1 ? a : 1)
        text("顺子",17,y,14,quiet,anchor:.leading)
        for (i,c) in straight.enumerated() {
            let common = flush.contains(c)
            let fraction = step == 0 ? phase(t,i,straight.count) : 1
            let x = column(i,straight.count)
            face(c,x,y-12*(1-fraction),34,highlight:common && step >= 1,alpha:fraction,small:true)
        }
        if step > 0 {
            text("同花",17,102,14,quiet,anchor:.leading)
            let left = flush.filter { !straight.contains($0) }
            for (i,c) in flush.enumerated() {
                let fraction = step == 1 ? phase(t,i,flush.count) : 1
                let original = column(i,flush.count)
                if let same = straight.firstIndex(of:c) {
                    let p = step < 2 ? 0 : a
                    face(c,mix(original,column(same,straight.count),p),mix(102,y,p)-8*(1-fraction),
                         34,highlight:true,alpha:fraction*(1-p),small:true)
                } else {
                    let k = left.firstIndex(of:c) ?? 0
                    let x = step == 2 ? mix(original,column(k,left.count),a) : original
                    face(c,x,102-8*(1-fraction),34,alpha:fraction,small:true)
                }
            }
        }
        let label = step == 0 ? "补顺  \(straight.count) 张" : step == 1 ? "两行重叠  \(straight.count+flush.count-count) 张" : "\(straight.count) + \(flush.count) − \(straight.count+flush.count-count) = \(count) 张"
        footer(label)
    }
    func combos(_ hands:[Combo],_ blocked:[Int],_ old:[Int],_ focus:String,_ t:Double) {
        let columns = hands.count < 6 ? 2 : hands.count <= 6 ? 3 : 4
        let rows = (hands.count+columns-1)/columns
        let dy = rows > 2 ? 39.0 : 52.0
        for (i,pair) in hands.enumerated() {
            let x = 240+(Double(i%columns)-Double(columns-1)/2)*95
            let y = 70+(Double(i/columns)-Double(rows-1)/2)*dy
            let hide = pair.conflicts(blocked)
            let progress = phase(t,i,hands.count)
            let loss = mix(pair.conflicts(old) ? 1 : 0,hide ? 1 : 0,progress)
            let enter = old.isEmpty && blocked.isEmpty ? progress : 1
            let w = rows > 2 ? 24.0 : 30.0
            for (k,card) in pair.cards.enumerated() {
                face(card,x+(k == 0 ? -1 : 1)*(w+3)/2,y-(1-enter)*7,w,alpha:enter*(1-loss*0.73),small:true)
            }
            if hide { line(x-w-6,y+16,x-w-6+(w+6)*2*loss,y+16-32*loss,ink,1.25) }
        }
        let n = hands.filter { !$0.conflicts(blocked) }.count
        footer("\(focus)  ·  \(n) / \(hands.count) 组可用")
    }
}
