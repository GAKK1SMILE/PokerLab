import AppKit

// Native vector artwork for the app bundle. No externally sourced assets or fonts.
let root = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let pixels = size*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let ctx = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
        let cg = ctx.cgContext
        let k = Double(pixels)/1024
        cg.scaleBy(x:k,y:k)
        let background = NSBezierPath(roundedRect:CGRect(x:86,y:86,width:852,height:852),xRadius:192,yRadius:192)
        NSColor(white:0.09,alpha:1).setFill(); background.fill()
        NSColor(white:0.33,alpha:1).setStroke(); background.lineWidth = 3; background.stroke()
        func card(_ angle: Double, _ center: CGPoint, _ symbol: String,_ color: NSColor) {
            cg.saveGState()
            cg.translateBy(x:center.x,y:center.y); cg.rotate(by:angle * .pi/180)
            let path = NSBezierPath(roundedRect:CGRect(x:-164,y:-233,width:328,height:466),xRadius:24,yRadius:24)
            NSColor(white:0.98,alpha:1).setFill(); path.fill()
            NSColor(white:0.09,alpha:1).setStroke(); path.lineWidth = 17; path.stroke()
            for (text,size,point) in [(symbol,224.0,CGPoint.zero),("A",74.0,CGPoint(x:-106,y:168))] {
                let glyph = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:size,weight:.bold),.foregroundColor:color])
                glyph.draw(at:NSPoint(x:point.x-glyph.size().width/2,y:point.y-glyph.size().height/2))
            }
            cg.restoreGState()
        }
        card(15,CGPoint(x:400,y:514),"♦",NSColor(red:0.61,green:0.188,blue:0.176,alpha:1))
        card(-12,CGPoint(x:618,y:498),"♠",NSColor(white:0.075,alpha:1))
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(size)x\(size)"+(scale == 2 ? "@2x" : "")+".png"
        try rep.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent(file))
    }
}
