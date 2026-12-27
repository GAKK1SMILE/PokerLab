#if DEBUG
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import PokerCore

/// Renders the six native views at deterministic points of their hover
/// curves. This is a design proof, not an asset used by the live application.
private struct GalleryProof: View {
    let t: Double
    let labels = ["扑克数学","翻前范围","翻后策略","GTO 与求解器","剥削与反制","特殊底池与实战复盘"]
    var body: some View {
        VStack(spacing:20) {
            ForEach(0..<2,id:\.self) { row in
                HStack(spacing:16) {
                    ForEach(0..<3,id:\.self) { col in
                        let i = row*3+col
                        let u = t-Double(i)*0.14
                        let p = min(1,max(0,min(u/0.48,(3.12-u)/0.46)))
                        let eased = p*p*(3-2*p)
                        let x = -0.82*cos((u-0.5)*2.36)
                        let y = 0.52*sin((u-0.5)*3.2)
                        VStack(spacing:6) {
                            ObjectArt(index:i,progress:eased,x:x,y:y)
                            Text(labels[i]).font(.system(size:15,weight:.medium)).foregroundStyle(.black)
                        }
                    }
                }
            }
        }.padding(18).background(Color.white).environment(\.colorScheme,.light)
    }
}
@MainActor enum GalleryChecks {
    static func draw(_ root: URL) throws {
        for step in 0...1000 {
            for dx in [-1.15,0,1.15] {
                for dy in [-1.15,1.15] {
                    let object = ObjectArt(index:0,progress:Double(step)/1000,x:dx,y:dy)
                    for i in 0..<9 {
                        let pos = object.chipPose(i).center
                        guard abs(pos.x)+72.5 <= 141, pos.y+36 <= 102, pos.y-26.5 >= -102 else {
                            throw LabError("筹码绘制越界，帧 \(step)")
                        }
                    }
                }
            }
        }
        print("CHIP BOUNDS",1001*3*2*9)
        for j in [-1,0,1] {
            let art = ObjectArt(index:0,progress:1,x:Double(j),y:1).padding(10).background(Color.white)
            let bitmap = ImageRenderer(content:art)
            bitmap.scale = 2
            guard let image = bitmap.cgImage else { throw LabError("筹码绘制失败") }
            let rep = NSBitmapImageRep(cgImage:image)
            try rep.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("chips-\(j).png"))
        }
        let count = 101
        let path = root.appendingPathComponent("gallery-motion.gif")
        guard let result = CGImageDestinationCreateWithURL(path as CFURL,UTType.gif.identifier as CFString,count,nil) else {
            throw LabError("无法创建预览")
        }
        CGImageDestinationSetProperties(result,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for i in 0..<count {
            try autoreleasepool {
                let renderer = ImageRenderer(content:GalleryProof(t:Double(i)*0.04))
                renderer.scale = 1
                guard let image = renderer.cgImage else { throw LabError("绘制失败") }
                if [0,10,23,42,58,76].contains(i) {
                    let rep = NSBitmapImageRep(cgImage:image)
                    try rep.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("objects-\(i).png"))
                }
                let delay = i == 0 ? 0.72 : 0.04
                CGImageDestinationAddImage(result,image,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]] as CFDictionary)
            }
        }
        guard CGImageDestinationFinalize(result) else { throw LabError("未能写入预览") }
        print("GALLERY MOTION",count)
    }
}
#endif
