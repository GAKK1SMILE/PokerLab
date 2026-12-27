#if DEBUG
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import Content
import Training
import PokerCore

private struct LessonSample {
    let code: String, label: String, demo: LessonDemo
    let step: Int, fraction: Double
}

/// Deterministic captures of actual vector frames, independent of display
/// refresh rate or the speed of the machine running the checks.
private struct LessonProof: View {
    let samples: [LessonSample]
    var body: some View {
        VStack(spacing:12) {
            ForEach(0..<(samples.count/2),id:\.self) { row in
                HStack(spacing:12) {
                    ForEach(0..<2,id:\.self) { col in
                        let item = samples[row*2+col], step = item.demo.steps[item.step]
                        VStack(alignment:.leading,spacing:8) {
                            HStack {
                                Text(item.code).font(.system(size:13,design:.monospaced)).foregroundStyle(Color.quiet)
                                Text(item.label).font(.system(size:15,weight:.medium))
                                Spacer()
                                Text("\(item.step+1) / \(item.demo.steps.count)").font(.system(size:12,design:.monospaced)).foregroundStyle(Color.quiet)
                            }
                            DiagramFrame(demo:item.demo,step:item.step,fraction:item.fraction)
                                .frame(width:480,height:170)
                            HStack(spacing:4) {
                                ForEach(item.demo.steps.indices,id:\.self) { i in
                                    Rectangle().fill(Color.ink.opacity(i <= item.step ? 1 : 0.12)).frame(height:2)
                                }
                            }
                            Text(step.title).font(.system(size:14,weight:.medium))
                        }.frame(width:480).padding(16).background(Color.wash)
                    }
                }
            }
        }.padding(12).foregroundStyle(Color.ink).background(Color.white)
            .environment(\.colorScheme,.light)
    }
}

@MainActor enum LessonChecks {
    static func checkPlayback(_ catalog:Catalog) throws {
        guard let level = catalog.level("A103"), let demo = LessonImages.lesson(level) else { throw LabError("缺少播放示例") }
        var player = LessonPlayback()
        let tick = Date(timeIntervalSinceReferenceDate:2000)
        player.select(0,in:demo,animate:true,play:true,at:tick)
        guard player.playing,player.index == 0,player.redraws.count <= 22,player.duration(in:demo) >= 2.8 else { throw LabError("初始播放位置不正确") }
        player.toggle(in:demo,at:tick+0.325)
        let midway = player.progress(tick+5)
        guard !player.playing,abs(midway-0.5)<0.00001,player.start == nil else { throw LabError("暂停后画面没有保持") }
        player.toggle(in:demo,at:tick+10)
        guard player.playing,abs(player.progress(tick+10)-midway)<0.00001 else { throw LabError("继续播放时位置跳动") }
        for n in 1..<demo.steps.count {
            player.advance(in:demo,at:tick+Double(n*20))
            guard player.index == n && player.playing else { throw LabError("图解缺步骤") }
        }
        player.advance(in:demo,at:tick+90)
        guard !player.playing,player.start == nil,player.index == demo.steps.count-1,player.progress(tick+91)==1 else { throw LabError("自动播放未停在最后一帧") }
        player.toggle(in:demo,at:tick+100)
        guard player.playing,player.index==0 else { throw LabError("无法重播") }
        player.select(2,in:demo,animate:false,at:tick+101)
        guard !player.playing,player.start == nil,player.progress(tick+101)==1 else { throw LabError("关闭动态效果后仍有不完整画面") }
        player.select(-1,in:demo,animate:true)
        player.select(demo.steps.count,in:demo,animate:true)
        guard player.index == 2 else { throw LabError("步进不能越界") }
        print("LESSON CONTROLS OK")
    }
    static func draw(_ catalog:Catalog,_ root:URL) throws {
        try checkPlayback(catalog)
        func proof(_ ids:[String],_ stage:Int,_ t:Double) throws -> CGImage {
            let samples = try ids.map { code -> LessonSample in
                let demo:LessonDemo, label:String
                if let level = catalog.level(code),let item = LessonImages.lesson(level) {
                    demo = item; label = level.title
                } else if let concept = catalog.concept(code),let item = LessonImages.term(concept) {
                    demo = item; label = concept.zh
                } else { throw LabError("图解缺失 \(code)") }
                let index = stage < 0 ? demo.steps.count-1 : min(demo.steps.count-1,stage)
                return LessonSample(code:code,label:label,demo:demo,step:index,fraction:index==stage ? t:1)
            }
            let render = ImageRenderer(content:LessonProof(samples:samples))
            render.scale = 1
            guard let image = render.cgImage else { throw LabError("图解渲染失败") }
            return image
        }
        func save(_ image:CGImage,_ name:String) throws {
            guard let data = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else { throw LabError("图解无法保存") }
            try data.write(to:root.appendingPathComponent(name+".png"))
        }
        let all = ["K008","K015","A302","A202","B303","B103","D202","C401","D208","E303","E108","D104","A308","F107"]
        try save(proof(all,-1,1),"lesson-types")
        let ids = ["A103","B303","K187","F107"]
        let url = root.appendingPathComponent("lesson-motion.gif") as CFURL
        let frames = 15, steps = 4
        guard let gif = CGImageDestinationCreateWithURL(url,UTType.gif.identifier as CFString,1+(steps-1)*frames,nil) else { throw LabError("图解预览初始化失败") }
        CGImageDestinationSetProperties(gif,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for stage in 0..<steps {
            for f in (stage == 0 ? frames : 1)...frames {
                let frame = try proof(ids,stage,Double(f)/Double(frames))
                if f == frames { try save(frame,"lesson-\(stage)") }
                if f == frames/2 { try save(frame,"lesson-in-\(stage)") }
                let wait = f==frames ? (stage==steps-1 ? 2.2 : 1.5) : 0.05
                CGImageDestinationAddImage(gif,frame,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:wait]] as CFDictionary)
            }
        }
        guard CGImageDestinationFinalize(gif) else { throw LabError("图解预览写入失败") }
        print("LESSON MOTION",1+(steps-1)*frames)
    }
}
#endif
