#if DEBUG
import SwiftUI
import AppKit
import Content
import PokerCore
import Training

/// Debug-only, off the learner's database. Measures native layout and backing
/// store rasterization, not a simulated frame rate and not the user's screen.
@MainActor enum DisplayBenchmarks {
    static func measure(_ app:Workspace,_ window:NSWindow,_ content:NSView) async throws {
        window.setContentSize(NSSize(width:1280,height:800))
        func report(_ name:String,_ durations:[Double]) {
            let values = durations.sorted()
            let median = values[values.count/2], p90 = values[values.count*9/10]
            print("DISPLAY",name,values.count,"median",fmt(median,3),"p90",fmt(p90,3),"ms")
        }
        func scrollViews(_ view:NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
        }
        for page in [Page.mix,Page.search] {
            app.globalQuery = "牌"
            app.go(page,root:true)
            try await Task.sleep(for:.milliseconds(450))
            guard let scroll = scrollViews(content).max(by:{ $0.frame.width < $1.frame.width }),
                  let doc = scroll.documentView,doc.frame.height > 1700,
                  let pixels = content.bitmapImageRepForCachingDisplay(in:content.bounds) else {
                throw LabError("未找到可滚动的课程目录")
            }
            var elapsed = [Double]()
            let distance = min(100.0,(doc.frame.height-scroll.bounds.height)/50)
            for n in 0..<44 {
                let start = DispatchTime.now().uptimeNanoseconds
                scroll.contentView.scroll(to:NSPoint(x:0,y:distance*Double(n)))
                scroll.reflectScrolledClipView(scroll.contentView)
                content.layoutSubtreeIfNeeded()
                content.cacheDisplay(in:content.bounds,to:pixels)
                let ms = Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
                if n>3 { elapsed.append(ms) }
                try await Task.sleep(for:.milliseconds(12))
            }
            report(page == .mix ? "mix.scroll" : "search.scroll",elapsed)
            print("DISPLAY SCROLL",scroll.contentView.bounds.origin.y)
        }
        let ids = ["A101","A103","A202","A302","B303","B103","D104","E103","F107"]
        let demos = ids.compactMap(app.catalog.level).compactMap(LessonImages.lesson)
        guard demos.count == ids.count else { throw LabError("缺少测量用图解") }
        var timings = [Double]()
        for i in 0..<21 {
            for demo in demos {
                let start = DispatchTime.now().uptimeNanoseconds
                let view = DiagramFrame(demo:demo,step:demo.steps.count-1,fraction:Double(i)/20)
                    .frame(width:480,height:170).background(Color.wash)
                let render = ImageRenderer(content:view)
                render.scale = 2
                guard render.cgImage?.height == 340 else { throw LabError("渲染分辨率不符") }
                if i>0 { timings.append(Double(DispatchTime.now().uptimeNanoseconds-start)/1e6) }
            }
        }
        report("lesson.frame",timings)
        for k in ["gallery.chips","lesson.chips"] {
            var frames = [Double]()
            for i in 0..<63 {
                let progress = Double(i)/62
                let start = DispatchTime.now().uptimeNanoseconds
                if k == "gallery.chips" {
                    let renderer = ImageRenderer(content:ObjectArt(index:0,progress:progress,x:0.36,y:0.3))
                    renderer.scale = 2
                    guard renderer.cgImage != nil else { throw LabError("无法渲染图录筹码") }
                } else {
                    let renderer = ImageRenderer(content:DiagramFrame(demo:demos.last!,step:2,fraction:progress)
                        .frame(width:480,height:170))
                    renderer.scale = 2
                    guard renderer.cgImage != nil else { throw LabError("无法渲染分池") }
                }
                if i>=3 { frames.append(Double(DispatchTime.now().uptimeNanoseconds-start)/1e6) }
            }
            report(k,frames)
        }
        print("DISPLAY CHECK COMPLETE")
    }
}
#endif
