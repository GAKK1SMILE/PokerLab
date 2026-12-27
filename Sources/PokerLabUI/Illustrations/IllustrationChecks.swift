#if DEBUG
import SwiftUI
import Content
import Training
import PokerCore

/// Inspect actual pixels at the edges of transparent canvases. A single
/// screenshot at rest misses the widest rotated pose in a card fan.
@MainActor enum IllustrationChecks {
    private static func image<V:View>(_ view:V, size:CGSize, scale:Double, dark:Bool = false) throws -> CGImage {
        let renderer = ImageRenderer(content:view.frame(width:size.width,height:size.height)
            .environment(\.colorScheme,dark ? .dark:.light))
        renderer.scale = scale
        guard let frame = renderer.cgImage else { throw LabError("图解无法渲染") }
        return frame
    }

    private static func touches(_ image:CGImage,margin:Int) throws -> Bool {
        let w = image.width, h = image.height
        var data = [UInt8](repeating:0,count:w*h)
        return try data.withUnsafeMutableBytes { buffer in
            guard let g = CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,
                                    bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else {
                throw LabError("无法建立像素缓存")
            }
            // Draw a white silhouette using the original alpha channel.
            let box = CGRect(x:0,y:0,width:w,height:h)
            g.clip(to:box,mask:image)
            g.setFillColor(gray:1,alpha:1)
            g.fill(box)
            for y in 0..<h {
                let row = y*w
                if y < margin || y >= h-margin {
                    for x in 0..<w where buffer[row+x] > 2 { return true }
                } else {
                    for x in 0..<margin where buffer[row+x] > 2 || buffer[row+w-1-x] > 2 { return true }
                }
            }
            return false
        }
    }
    private static func save(_ image:CGImage,_ path:URL) throws {
        guard let data = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
            throw LabError("无法导出图解预览")
        }
        try data.write(to:path)
    }

    private static func checkCorners() throws {
        var fan = 0, gallery = 0
        for phase in 0...1000 {
            let progress = Double(phase)/1000
            for tiny in [true,false] {
                let slot = tiny ? IllustrationSize.symbol:IllustrationSize.preview
                for count in 1...5 {
                    let layout = CardFanLayout(count:count,spread:progress,tiny:tiny)
                    for i in 0..<count {
                        let pose = layout.pose(i)
                        let b = CardFootprint(width:layout.width,height:layout.height,stroke:layout.stroke,degrees:pose.degrees)
                        let margin = min(slot.width/2-abs(pose.x)-b.x,slot.height/2-abs(pose.y)-b.y)
                        guard margin >= (tiny ? 2:4) else { throw LabError("扇面触边 \(count) 张，第 \(phase) 帧") }
                        fan += 1
                    }
                }
            }
            for x in [-1.15,-1,-0.74,0,0.74,1,1.15] {
                for y in [-1.15,1.15] {
                    for index in [1,2] {
                        let art = ObjectArt(index:index,progress:progress,x:x,y:y)
                        for i in 0...index {
                            let pose = art.cardPose(i)
                            let b = CardFootprint(width:pose.width,height:pose.width*1.4,stroke:0.8,degrees:pose.angle)
                            guard abs(pose.x)+b.x <= 141.001, abs(pose.y)+b.y <= 104.001 else {
                                throw LabError("图录卡牌触边")
                            }
                            gallery += 1
                        }
                    }
                }
            }
        }
        print("FAN POSES",fan,"GALLERY CARD POSES",gallery)
    }

    static func run(_ catalog:Catalog,_ root:URL) throws {
        try checkCorners()
        let sample = try image(Rectangle().fill(Color.black),size:.init(width:8,height:8),scale:2)
        guard try touches(sample,margin:1) else { throw LabError("透明边界检查未生效") }
        let demos = catalog.levels.compactMap(LessonImages.lesson)+catalog.concepts.compactMap(LessonImages.term)
        guard demos.count == catalog.levels.count+catalog.concepts.count else { throw LabError("图解不完整") }
        let size = IllustrationSize.symbol, large = IllustrationSize.preview
        let ids = ["K001","K008","K006","A103","K121","B303","E305","F107"]
        let samples = ids.compactMap { id in demos.first { $0.id == id } }
        let proof = VStack(spacing:7) {
            ForEach(samples,id:\.id) { demo in
                HStack(spacing:20) {
                    Text(demo.id).font(.system(size:13,design:.monospaced))
                    let art = demo.steps.last!.art
                    ForEach([0.0,0.5,1.0],id:\.self) { t in
                        LessonSymbol(art:art,amount:t).frame(width:size.width,height:size.height)
                    }
                    PreviewFrame(art:art,amount:1).frame(width:large.width,height:large.height)
                }.padding(.horizontal,12).background(Color.wash)
            }
        }.padding(10).background(Color.paper)
        let render = ImageRenderer(content:proof.environment(\.colorScheme,.light))
        render.scale = 2
        guard let panel = render.cgImage else { throw LabError("无法生成边界预览") }
        try save(panel,root.appendingPathComponent("diagram-edges.png"))
        guard let first = samples.first else { throw LabError("没有示例") }
        let reference = LessonSymbol(art:first.steps.last!.art,amount:1)
            .frame(width:size.width,height:size.height).frame(width:80,height:48).background(Color(white:0.96))
        try save(image(reference,size:CGSize(width:80,height:48),scale:4),root.appendingPathComponent("K001.png"))
        var failures = [String:Set<String>](), checked = 0
        func inspect<V:View>(_ view:V,_ id:String,_ placement:String,_ size:CGSize,_ scale:Double,_ margin:Int = 1,dark:Bool = false) throws {
            try autoreleasepool {
                let pixels = try image(view,size:size,scale:scale,dark:dark)
                if try touches(pixels,margin:margin) { failures[placement,default:[]].insert(id) }
                checked += 1
            }
        }
        for demo in demos {
            let art = demo.steps.last!.art
            for t in [0.0,0.25,0.5,0.75,1] {
                try inspect(LessonSymbol(art:art,amount:t),demo.id,"缩略图",size,2,2)
                try inspect(PreviewFrame(art:art,amount:t),demo.id,"侧栏",large,2,2)
            }
            try inspect(LessonSymbol(art:art,amount:1.15),demo.id,"单倍屏",size,1)
            let wide = CGSize(width:large.width*1.35,height:large.height*1.35)
            try inspect(PreviewFrame(art:art,amount:1.15),demo.id,"放大侧栏",wide,2,2,dark:true)
            for n in demo.steps.indices {
                for t in [0.12,0.48,1.0] {
                    try inspect(DiagramFrame(demo:demo,step:n,fraction:t),demo.id+"-"+String(n+1),"详情",IllustrationSize.detail,1)
                }
            }
        }
        for item in 0..<6 {
            for dx in [-1.12,-1.0,0.0,1.0,1.12] {
                for dy in [-1.12,1.12] {
                    for n in 0...10 {
                        let t = Double(n)/10
                        let object = ObjectArt(index:item,progress:t,x:dx,y:dy)
                        try inspect(object,"图录"+String(item+1),"图录",CGSize(width:290,height:216),1,2)
                    }
                }
            }
        }
        print("CANVAS CHECK",demos.count,checked)
        for key in failures.keys.sorted() { print(key,failures[key]!.count,failures[key]!.sorted().joined(separator:" ")) }
        guard failures.isEmpty else { throw LabError("图解未保留完整边缘") }
    }
}
#endif
