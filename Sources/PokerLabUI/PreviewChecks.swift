#if DEBUG
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import PokerCore
import Training

/// Exercises real NSHostingView layout using an isolated in-memory database.
/// Only compiled in debug builds. Saves just the app's own content view.
@MainActor enum PreviewChecks {
    static func run(_ app: Workspace) async {
        guard let location = ProcessInfo.processInfo.environment["POKERLAB_INSPECTION"] else { return }
        let root = URL(fileURLWithPath:location,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            if ProcessInfo.processInfo.environment["POKERLAB_EDGE_CHECK"] == "1" {
                try IllustrationChecks.run(app.catalog,root)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            if ProcessInfo.processInfo.environment["POKERLAB_UI_BENCHMARK"] == "1" {
                try await Task.sleep(for:.milliseconds(650))
                guard let window = NSApp.windows.first(where: { $0.title == "PokerLab" }),let view = window.contentView else {
                    throw LabError("窗口未加载")
                }
                try await DisplayBenchmarks.measure(app,window,view)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            if ProcessInfo.processInfo.environment["POKERLAB_LESSON_CHECK"] == "1" {
                try LessonChecks.draw(app.catalog,root)
            }
            let labCheck = ProcessInfo.processInfo.environment["POKERLAB_LAB_CHECK"] == "1"
            let sixMaxCheck = ProcessInfo.processInfo.environment["POKERLAB_SIXMAX_CHECK"] == "1"
            let matrixCheck = ProcessInfo.processInfo.environment["POKERLAB_MATRIX_CHECK"] == "1"
            let submissionCheck = ProcessInfo.processInfo.environment["POKERLAB_SUBMISSION_CHECK"] == "1"
            let courseCheck = ProcessInfo.processInfo.environment["POKERLAB_COURSE_CHECK"] == "1"
            if !labCheck && !sixMaxCheck && !matrixCheck && !submissionCheck && !courseCheck { try FormulaChecks.draw(root) }
            if ProcessInfo.processInfo.environment["POKERLAB_GALLERY_CHECK"] == "1" { try GalleryChecks.draw(root) }
            try await Task.sleep(for:.milliseconds(600))
            guard let win = NSApp.windows.first(where: { $0.title == "PokerLab" }),let content = win.contentView else {
                throw LabError("窗口未创建")
            }
            // This isolated capture run has no live controls. A pointer
            // resting over the grid must not replace a scripted preview.
            win.ignoresMouseEvents = true
            func capture(_ name: String,_ w: Int = 1280, _ h: Int = 800) async throws {
                win.setContentSize(NSSize(width:w,height:h))
                try await Task.sleep(for:.milliseconds(760))
                let target = name.hasPrefix("coach-detail") ? win.attachedSheet?.contentView : content
                guard let target else { throw LabError("未打开点评页") }
                target.layoutSubtreeIfNeeded()
                guard let bitmap = target.bitmapImageRepForCachingDisplay(in:target.bounds) else { throw LabError("无法读取绘图缓存") }
                target.cacheDisplay(in:target.bounds,to:bitmap)
                guard let data = bitmap.representation(using:.png,properties:[:]) else { throw LabError("图片编码失败") }
                try data.write(to:root.appendingPathComponent(name+".png"))
                print("UI",name,target.bounds.size,bitmap.pixelsWide,bitmap.pixelsHigh)
            }
            if labCheck {
                try await LabChecks.run(app,capture:capture)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            if sixMaxCheck {
                try await SixMaxChecks.run(app,capture:capture)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            if courseCheck {
                try await CourseChecks.run(app,capture:capture)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            if submissionCheck {
                try await SubmissionChecks.run(app,capture:capture)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            if matrixCheck {
                try await checkMatrix(app,capture:capture)
                print("UI CHECK COMPLETE")
                NSApp.terminate(nil)
                return
            }
            app.go(.lab,root:true)
            app.table.restore(Deal(seed:3270699,mode:.any,stage:4))
            try await capture("lab")
            if ProcessInfo.processInfo.environment["POKERLAB_MOTION_CHECK"] == "1" {
                try await motionFrames(content,app,root)
            }
            app.table.restore(Deal(seed:1434985350))
            try await Task.sleep(for:.milliseconds(250))
            app.table.expanded = true
            try await capture("calculation")
            app.table.expanded = false
            app.go(.gallery,root:true)
            try await capture("gallery",1512,982)
            let oldDensity = UserDefaults.standard.object(forKey:"PL.compact")
            UserDefaults.standard.set(true,forKey:"PL.compact")
            try await capture("compact",1280,800)
            if let oldDensity { UserDefaults.standard.set(oldDensity,forKey:"PL.compact") }
            else { UserDefaults.standard.removeObject(forKey:"PL.compact") }
            app.openArea("A")
            try await capture("levels")
            let inspectLayout = ProcessInfo.processInfo.environment["POKERLAB_LAYOUT_CHECK"] == "1"
            if inspectLayout {
                if let level = app.catalog.level("A103"),let demo = LessonImages.lesson(level) {
                    app.lessonHover.point(at:demo,active:true)
                    try await capture("level-preview")
                    app.lessonHover.clear()
                }
                app.openArea("C")
                try await capture("level-area")
                app.mixIDs = ["C101","C103","A204"]
                app.preference = ["C103"]
                app.go(.mix)
                try await capture("mix")
                app.go(.level("C101"),root:true)
                try await capture("detail")
                app.go(.level("A103"))
                try await capture("level-outs")
                if ProcessInfo.processInfo.environment["POKERLAB_LESSON_CHECK"] == "1" {
                    app.lessonCommands.send(.toggle)
                    try await capture("outs-paused")
                    app.lessonCommands.send(.next)
                    try await capture("outs-straight")
                    app.lessonCommands.send(.next)
                    try await capture("outs-both")
                    app.lessonCommands.send(.next)
                    try await capture("outs-merged")
                    app.lessonCommands.send(.previous)
                    try await capture("outs-previous")
                    app.lessonCommands.send(.toggle)
                    try await Task.sleep(for:.seconds(5))
                    try await capture("outs-finished")
                    app.lessonCommands.send(.toggle)
                    try await capture("outs-replayed")
                }
                app.go(.level("F107"))
                try await capture("level-pots")
                app.go(.level("A101"))
                try await capture("terms")
                app.go(.level("A202"))
                try await capture("term")
                app.openConcept("K024")
                try await Task.sleep(for:.milliseconds(960))
                if let panel = NSApp.windows.first(where: { $0.sheetParent == win })?.contentView,
                   let image = panel.bitmapImageRepForCachingDisplay(in:panel.bounds) {
                    panel.cacheDisplay(in:panel.bounds,to:image)
                    try image.representation(using:.png,properties:[:])?.write(to:root.appendingPathComponent("term-sheet.png"))
                }
                app.panel = nil
                try await Task.sleep(for:.milliseconds(280))
                app.search()
                try await capture("search")
                app.globalQuery = "JTs"
                try await capture("search-cards")
                app.open(.math)
                try await capture("search-math")
                app.table.expanded = false
                app.globalQuery = ""
                app.openArea("F")
                try await capture("final-area")
                app.go(.chapter("F2"))
                try await capture("final-topic")
                app.go(.history,root:true)
                try await capture("empty-history")
                app.listing = Listing()
                app.openArea("A")
            }
            let practice = try Planner.plan(["A103"],catalog:app.catalog,mode:.practice,seed:123)
            try app.user.add(practice)
            app.go(.play(practice.id))
            try await capture("practice")
            if inspectLayout {
                try await inspectSessions(app,capture:capture)
            }
            app.go(.lab,root:true); app.selectedLab = .matrix
            try await capture("matrix")
            app.table.solved = true; app.open(.polar)
            try await capture("polar")
            app.go(.level("A202"),root:true)
            let theme = UserDefaults.standard.object(forKey:"PL.theme")
            UserDefaults.standard.set(2,forKey:"PL.theme")
            win.appearance = NSAppearance(named:.darkAqua)
            try await capture("dark")
            if let theme { UserDefaults.standard.set(theme,forKey:"PL.theme") }
            else { UserDefaults.standard.removeObject(forKey:"PL.theme") }
            win.appearance = NSAppearance(named:.aqua)
            app.go(.play(practice.id),root:true)
            let old = UserDefaults.standard.object(forKey:"PL.zoom")
            UserDefaults.standard.set(1.35,forKey:"PL.zoom")
            try await capture("zoom")
            app.go(.lab,root:true); app.selectedLab = .deal
            app.table.expanded = true
            try await capture("formula-large",1000,750)
            app.table.expanded = false
            if inspectLayout {
                try await narrow(app,capture:capture)
                app.selectedLab = .deal
            }
            if let old { UserDefaults.standard.set(old,forKey:"PL.zoom") }
            else { UserDefaults.standard.removeObject(forKey:"PL.zoom") }
            // Exercise rapid replacement and cancellation against the real view model.
            for seed in 10...19 { app.table.restore(Deal(seed:UInt32(seed),stage:3)) }
            let last = Deal(seed:3270699,mode:.any,stage:5)
            app.table.restore(last)
            for _ in 0..<200 where app.table.odds == nil { try await Task.sleep(for:.milliseconds(20)) }
            guard app.table.deal == last, app.table.odds?.counts.values == [942,41,7] else {
                throw LabError("最后一次换牌没有正确替换结果")
            }
            let before = app.table.computations
            let firstDeal = Deal(seed:33550,mode:.any,stage:0)
            app.table.restore(firstDeal)
            app.table.shift(.prices)
            guard app.table.computations == before+1 else { throw LabError("只换价格导致重复开始模拟") }
            app.table.restore(last)
            guard app.table.computations == before+1, app.table.odds?.counts.values == [942,41,7] else {
                throw LabError("恢复刚计算的牌局时没有命中缓存")
            }
            app.table.shift(.amounts(18,12))
            app.table.undo()
            try await Task.sleep(for:.milliseconds(90))
            guard app.table.deal == last, app.table.odds?.counts.values == [942,41,7],
                  app.table.computations == before+1 else { throw LabError("缓存结果被已取消的任务覆盖") }
            print("ODDS REUSE CHECK COMPLETE")
            let defaults = UserDefaults.standard
            let motion = defaults.object(forKey:"PL.motion")
            defaults.set(false,forKey:"PL.motion")
            app.go(.lab,root:true); app.selectedLab = .deal
            try await capture("no-motion")
            if inspectLayout {
                app.go(.level("A101"),root:true)
                try await capture("no-motion-lesson")
                app.lessonCommands.send(.next)
                try await capture("manual-lesson")
            }
            if let motion { defaults.set(motion,forKey:"PL.motion") }
            else { defaults.removeObject(forKey:"PL.motion") }
            print("UI CHECK COMPLETE")
        } catch { print("UI CHECK FAILED",error.localizedDescription) }
        NSApp.terminate(nil)
    }

    private static func checkMatrix(_ app:Workspace,capture:(String,Int,Int) async throws->Void) async throws {
        var n = 0
        for w:CGFloat in [432.25,481,525.625,586.35,628.32,630] {
            let geometry = HandGridLayout(width:w)
            for (idx,name) in Cards.grid.enumerated() {
                let box = geometry.frame(idx)
                for u in [0.01,0.5,0.99] {
                    for v in [0.01,0.5,0.99] {
                        let point = CGPoint(x:box.minX+box.width*u,y:box.minY+box.height*v)
                        guard geometry.name(at:point)==name else { throw LabError("矩阵位置偏移 "+name) }
                        n += 1
                    }
                }
            }
            guard geometry.name(at:CGPoint(x:-1,y:0)) == nil,
                  geometry.name(at:CGPoint(x:w/2,y:geometry.height+1)) == nil else { throw LabError("指针越界") }
        }
        print("MATRIX LOCATIONS",n)
        let m = app.matrix
        app.go(.lab,root:true); app.selectedLab = .matrix
        m.load(seed:172)
        try await capture("matrix-base",1232,800)
        guard m.selection.display == .drawn, m.selection.hand.name == "43s" else {
            throw LabError("检查窗口的起始牌面受外部事件干扰")
        }
        m.hover("T3s")
        try await capture("matrix-hover",1232,800)
        guard m.selection.hand.name == "T3s", !m.selection.isPinned else { throw LabError("悬停没有预览目标手牌") }
        m.toggle("T3s")
        m.hover("AA"); m.hover(nil)
        try await capture("matrix-fixed",1232,800)
        guard m.selection.hand.name == "T3s",m.selection.isPinned else { throw LabError("固定后被悬停覆盖") }
        let suit = try Cards.parse("Th 3h")
        m.pin(Combo(suit[0],suit[1]))
        try await capture("matrix-suits",1232,800)
        m.toggle("T3s"); m.hover(nil)
        guard m.selection.hand == m.selection.draw else { throw LabError("未恢复原手牌") }
        try await capture("matrix-released",1232,800)
        m.toggle("AKo")
        try await capture("matrix-offsuit",1280,800)
        let defaults = UserDefaults.standard, old = defaults.object(forKey:"PL.zoom")
        let oldMotion = defaults.object(forKey:"PL.motion")
        defer { defaults.set(old,forKey:"PL.zoom"); defaults.set(oldMotion,forKey:"PL.motion") }
        defaults.set(1.35,forKey:"PL.zoom")
        defaults.set(false,forKey:"PL.motion")
        try await capture("matrix-narrow",870,610)
        m.toggle("22")
        try await capture("matrix-pairs",870,610)
        m.redraw()
        guard !m.selection.isPinned,m.selection.display == .drawn else { throw LabError("重抽后仍锁定") }
        try await MatrixPageChecks.run(app,capture:capture)
        print("MATRIX CHECK COMPLETE")
    }

    private static func narrow(_ app: Workspace, capture:(String,Int,Int) async throws -> Void) async throws {
        app.go(.lab,root:true); app.table.expanded = false
        try await capture("narrow-lab",870,610)
        app.openArea("A")
        try await capture("narrow-levels",870,610)
        app.listing.area = "F"
        app.go(.mix)
        try await capture("narrow-mix",870,610)
        app.openArea("F")
        try await capture("narrow-final-area",870,610)
        app.go(.level("E103"))
        try await capture("narrow-term",870,610)
        app.go(.level("B303"))
        try await capture("narrow-detail",870,610)
        app.go(.gallery,root:true)
        try await capture("narrow-gallery",870,610)
        app.history(root:true)
        try await capture("narrow-review",870,610)
        app.go(.settings)
        try await capture("narrow-settings",870,610)
        let replay = try Planner.plan(["F108"],catalog:app.catalog,mode:.challenge,seed:33)
        try app.user.add(replay); app.go(.play(replay.id))
        try await capture("narrow-replay",870,610)
        app.draft(\.frame,replay.current.maximumFrame)
        try await capture("narrow-submit",870,610)
        app.answerToken += 1
        try await capture("narrow-answer",870,610)
        if let complete = app.user.sessions.values.first(where:{ $0.mode == .challenge && $0.ended }) {
            app.go(.report(complete.id))
            try await capture("narrow-report",870,610)
        }
        app.go(.lab,root:true)
    }

    private static func inspectSessions(_ app: Workspace, capture: (String,Int,Int) async throws -> Void) async throws {
        // Only the in-memory QA profile ever gets these synthetic answers.
        let s = try Planner.plan(["E303"],catalog:app.catalog,mode:.challenge,seed:1234)
        try app.user.add(s)
        app.go(.play(s.id))
        try await capture("challenge",1280,800)
        for _ in 0..<5 {
            guard var session = app.user.sessions[s.id] else { throw LabError("缺少本轮挑战") }
            let q = session.current
            session.draft.frame = q.maximumFrame
            session.draft.answers = q.solution
            session.draft.reason = q.reason
            if session.index == 0 {
                session.draft.confidence = .high
                session.draft.set(0,["-302"])
            }
            if session.index == 2 { session.draft.flagged = true }
            if session.index == 3 { session.draft.confidence = .low }
            app.user.sessions[s.id] = session
            app.submit(session.submissionID)
        }
        try await capture("report",1280,800)
        app.history()
        try await capture("history",1280,800)
        app.reviewTab(.progress)
        try await capture("progress",1280,800)
        app.reviewTab(.hands)
        try await capture("hands",1280,800)
        app.go(.settings)
        try await capture("settings",1280,800)
        app.go(.lab,root:true)
        app.table.quiz = true
        try await capture("quiz",1280,800)
        app.table.quiz = false
        app.table.restore(Deal(seed:3270699,mode:.range,stage:3))
        try await capture("range",1280,800)
        app.table.restore(Deal(seed:3270699,mode:.known,stage:5))
        try await capture("known",1000,750)
    }

    static func motionFrames(_ view: NSView,_ app: Workspace,_ root: URL) async throws {
        let area = NSRect(x:66,y:view.isFlipped ? 217 : view.bounds.height-531,width:618,height:314)
        func frame() throws -> CGImage {
            guard let image = view.bitmapImageRepForCachingDisplay(in:area) else { throw LabError("渲染缓存不可用") }
            view.cacheDisplay(in:area,to:image)
            guard let cg = image.cgImage else { throw LabError("未能获得牌面") }
            return cg
        }
        var clip: [(CGImage,Double)] = []
        app.table.restore(Deal(seed:3270699,mode:.any,stage:0))
        for n in [0,3,4,5,6] {
            if n == 6 { app.table.shift(.river) }
            else { app.table.shift(.stage(n)) }
            if n == 0 { try await Task.sleep(for:.milliseconds(220)) }
            let begin = Date()
            repeat {
                try await Task.sleep(for:.milliseconds(22))
                let image = try frame()
                clip.append((image,0.04))
            } while n > 0 && Date().timeIntervalSince(begin) < 0.54
            clip[clip.count-1].1 = n == 6 ? 1.1 : 0.55
        }
        let url = root.appendingPathComponent("cards.gif") as CFURL
        guard let file = CGImageDestinationCreateWithURL(url,UTType.gif.identifier as CFString,clip.count,nil) else { throw LabError("不能创建动效预览") }
        CGImageDestinationSetProperties(file,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for (i,s) in clip.enumerated() {
            CGImageDestinationAddImage(file,s.0,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:s.1]] as CFDictionary)
            if i <= 5 || i == clip.count-1 {
                let data = NSBitmapImageRep(cgImage:s.0).representation(using:.png,properties:[:])!
                try data.write(to:root.appendingPathComponent("frame-\(i).png"))
            }
        }
        guard CGImageDestinationFinalize(file) else { throw LabError("动效预览写入失败") }
        print("MOTION",clip.count)
    }
}
#endif
