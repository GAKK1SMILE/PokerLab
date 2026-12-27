#if DEBUG
import Foundation
import PokerCore
import Training

@MainActor enum SixMaxChecks {
    static func run(_ app:Workspace,capture:(String,Int,Int) async throws->Void) async throws {
        let defaults = UserDefaults.standard
        let zoom = defaults.object(forKey:"PL.zoom"), theme = defaults.object(forKey:"PL.theme")
        defer { defaults.set(zoom,forKey:"PL.zoom"); defaults.set(theme,forKey:"PL.theme") }
        defaults.set(1.0,forKey:"PL.zoom")
        defaults.set(1,forKey:"PL.theme")
        func check(_ ok:Bool,_ reason:String) throws { if !ok { throw LabError(reason) } }
        let model = app.sixMax
        app.open(.sixMax)
        var game = try SixMaxSession(seed:909)
        model.preview(game)
        try await capture("sixmax-open",1232,800)
        try check(app.selectedLab == 3 && model.isRunning,"进入牌桌失败")
        guard let turn = model.decision else { throw LabError("首手应由用户行动") }
        let sizing = SixMaxSizing(turn:turn)
        try check(sizing.parse("2.01") == 201 && sizing.parse("2.5") == 250 && sizing.parse("２．５０") == 250 && sizing.parse("100") == 10000,"尺度输入错误")
        try check(["1.99","100.01","2.111","1e1","-3","5.2.1",""].allSatisfy { sizing.parse($0) == nil },"不合法金额被接受")
        try check(sizing.total(0) == 200 && sizing.total(1) == 10000 && sizing.total(sizing.progress(250)) == 250,"滑杆两端或精度错误")
        try game.act(.init(.raise,to:300))
        for kind in [HandAction.Kind.fold,.call,.call,.fold,.call] { try game.act(.init(kind)) }
        try game.deal()
        try game.act(.init(.check))
        model.preview(game)
        try await capture("sixmax-flop",1232,800)
        try await capture("sixmax-small",870,638)
        defaults.set(1.35,forKey:"PL.zoom")
        try await capture("sixmax-zoom",870,638)
        defaults.set(1.0,forKey:"PL.zoom")
        try game.act(.init(.bet,to:625))
        try game.act(.init(.raise,to:1500))
        try game.act(.init(.fold))
        try game.act(.init(.call))
        model.preview(game)
        try await capture("sixmax-raise",1232,800)
        defaults.set(1.35,forKey:"PL.zoom")
        try await capture("sixmax-compact-bet",870,638)
        defaults.set(1.0,forKey:"PL.zoom")
        try game.act(.init(.call))
        for _ in 0..<2 {
            try game.deal()
            for _ in 0..<3 { try game.act(.init(.check)) }
        }
        model.preview(game)
        try await capture("sixmax-end",1232,800)
        try check(game.hand.visibleHands.count == 3,"亮牌数量有误")
        let previous = app.user.hands.count
        app.mark()
        app.mark()
        try check(app.user.hands.count == previous+1 && app.user.hands[game.id]?.issues.isEmpty == true,"保存或复盘账本失败")
        model.next()
        model.togglePause()
        try await Task.sleep(for:.milliseconds(680))
        try check(model.session?.hand.hero == 5 && model.session?.hand.events.isEmpty == true,"暂停或换位失效")
        model.togglePause()
        app.selectedLab = 2
        try await Task.sleep(for:.milliseconds(720))
        try check(!model.isRunning && model.session?.hand.events.isEmpty == true,"离桌后仍在行动")
        app.selectedLab = 3
        try await Task.sleep(for:.milliseconds(150))
        model.start(seed:730)
        model.toggleSpeed()
        model.play(.init(.fold))
        model.match()
        try check(model.canSkip && model.session?.hand.events.count == 1,"连续操作替电脑行动")
        model.skip()
        for _ in 0..<120 where model.session?.hand.result == nil { try await Task.sleep(for:.milliseconds(50)) }
        try check(model.session?.hand.result != nil && model.failure == nil,"电脑无法独立打完")
        let settled = model.session
        let last = model.lastStep
        try check(last > 1,"没有可回看的步骤")
        model.review(0)
        try check(model.shown?.hand.events.isEmpty == true && model.shown?.hand.visibleHands.count == 1,"回看初始状态不正确")
        model.next()
        model.match()
        for i in 0...last {
            model.review(i)
            try check(model.shown?.hand.result == nil || i == last,"回看提前泄露结算")
        }
        try check(model.session?.id == settled?.id && model.session?.hand.stacks == settled?.hand.stacks,"回看改变牌局")
        model.review(nil)
        var short = try SixMaxSession(seed:77)
        try short.act(.init(.raise,to:250))
        try short.act(.init(.allIn))
        for _ in 0..<4 { try short.act(.init(.fold)) }
        model.preview(short)
        model.match()
        try check(model.confirmingCall && model.session?.hand.events.count == 6,"全下跟注未要求确认")
        model.confirmingCall = false
        model.match()
        model.callAllIn()
        try check(model.session?.hand.events.last?.move.kind == .call && model.canSkip,"全下跟注失败")
        var all = try SixMaxSession(seed:73)
        try all.act(.init(.allIn))
        for _ in 0..<5 { try all.act(.init(.call)) }
        for _ in 0..<3 { try all.deal() }
        defaults.set(2,forKey:"PL.theme")
        model.preview(all)
        try await capture("sixmax-dark",1232,800)
        print("SIX MAX CHECK COMPLETE")
    }
}
#endif
