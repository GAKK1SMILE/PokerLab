import SwiftUI

/// Bounds include the stroke projected onto the two axes. A rotated
/// corner can reach past the nominal card width even in a small fan.
struct CardFootprint {
    let x:Double, y:Double
    init(width:Double,height:Double,stroke:Double,degrees:Double) {
        let radians = degrees * .pi/180
        let c = abs(cos(radians)), s = abs(sin(radians))
        x = ((width+stroke)*c+(height+stroke)*s)/2
        y = ((width+stroke)*s+(height+stroke)*c)/2
    }
}

struct CardFanLayout {
    let width:Double, height:Double, stroke:Double
    let center:Double, pitch:Double, tilt:Double, rise:Double, offset:Double
    let compactFace:Bool
    init(count:Int,spread:Double,tiny:Bool) {
        let progress = min(1,max(0,spread))
        let slot = tiny ? IllustrationSize.symbol:IllustrationSize.preview
        let compact = tiny && count > 3
        let w:Double = tiny ? (compact ? 13:17) : (count >= 5 ? 43:count == 4 ? 45:47)
        let h:Double = compact ? 18:w*1.4
        let outline = compact ? 0.60:0.75
        let mid = Double(count-1)*0.5
        let maxAngle = tiny ? 12.0:10.0
        let edge = CardFootprint(width:w,height:h,stroke:outline,degrees:mid*maxAngle)
        let room = slot.width/2 - (tiny ? 2.5:5) - edge.x
        // Use the fully expanded envelope for every phase, so the cards
        // spread monotonically. Keep rank and suit readable at rest.
        let open = min(w*1.06,max(0,room)/max(0.5,mid))
        let gathered = tiny ? 0.82 : (count > 3 ? 0.88:0.78)
        let angle = tiny ? 6+6*progress : maxAngle*progress
        let lift = (tiny ? 2.0:8.0)*progress
        let distance = mid.truncatingRemainder(dividingBy:1)
        let inner = CardFootprint(width:w,height:h,stroke:outline,degrees:angle*distance)
        let outer = CardFootprint(width:w,height:h,stroke:outline,degrees:angle*mid)
        width = w; height = h; stroke = outline; compactFace = compact
        center = mid; pitch = open*(gathered+(1-gathered)*progress)
        tilt = angle; rise = lift
        offset = -(outer.y+mid*lift + min(distance*lift-inner.y,mid*lift-outer.y))/2
    }
    func pose(_ card:Int) -> (x:Double,y:Double,degrees:Double) {
        let i = Double(card)-center
        return (i*pitch,abs(i)*rise+offset,i*tilt)
    }
}
