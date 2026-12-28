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
        try check(model.analysis == nil,"未结束时出现点评")
        try check(app.selectedLab == .sixMax && model.isRunning,"进入牌桌失败")
        guard let turn = model.decision else { throw LabError("首手应由用户行动") }
        let sizing = SixMaxSizing(turn:turn)
        try check(sizing.parse("2.01") == 201 && sizing.parse("2.5") == 250 && sizing.parse("２．５０") == 250 && sizing.parse("100") == 10000,"尺度输入错误")
        try check(["1.99","100.01","2.111","1e1","-3","5.2.1",""].allSatisfy { sizing.parse($0) == nil },"不合法金额被接受")
        try check(sizing.total(0) == 200 && sizing.total(1) == 10000 && sizing.total(sizing.progress(250)) == 250,"滑杆两端或精度错误")
        try check(model.liveReview?.report == nil,"思考时不应预先透露建议")
        model.play(.init(.raise,to:300))
        try check(model.liveReview?.report?.decisions.first?.actual == "加到 3 BB","预计算没有对应用户选择")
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
        model.play(.init(.bet,to:625))
        try game.act(.init(.bet,to:625))
        try game.act(.init(.raise,to:1500))
        try game.act(.init(.fold))
        try game.act(.init(.call))
        model.preview(game)
        try await capture("sixmax-raise",1232,800)
        defaults.set(1.35,forKey:"PL.zoom")
        try await capture("sixmax-compact-bet",870,638)
        defaults.set(1.0,forKey:"PL.zoom")
        model.match()
        try check(model.liveReview?.report?.decisions.map(\.id) == [0,7,11],"实战中有决策遗漏")
        try game.act(.init(.call))
        for _ in 0..<2 {
            try game.deal()
            try game.act(.init(.check))
            model.preview(game)
            model.match()
            for _ in 0..<2 { try game.act(.init(.check)) }
        }
        model.preview(game)
        try check(model.analysis?.report?.decisions.count == 5,"结算时没有立即展示五个决策点")
        try await capture("sixmax-computing",1232,800)
        for _ in 0..<800 where model.analysis?.report?.complete != true && model.analysis?.issue == nil {
            try await Task.sleep(for:.milliseconds(100))
        }
        guard let report = model.analysis?.report,report.complete else { throw LabError(model.analysis?.issue ?? "点评超时") }
        try check(report.decisions.map(\.id) == [0,7,11,13,16],"点评没有覆盖同街多次行动")
        try await capture("sixmax-end",1232,800)
        model.openReport(2)
        try await capture("coach-detail-call",1232,800)
        model.revisit(report.decisions[2].spot)
        try await capture("sixmax-revisit",1232,800)
        try check(model.shown?.hand.actions.count == 11 && model.shown?.hand.turn?.cost == 875,"点评没有定位到跟注前")
        model.review(nil)
        model.openReport(0)
        try await capture("coach-detail-open",1232,800)
        model.reportRequest = nil
        try await Task.sleep(for:.milliseconds(350))
        defaults.set(1.35,forKey:"PL.zoom")
        try await capture("sixmax-compact-end",870,638)
        model.openReport(1)
        try await capture("coach-detail-zoom",870,638)
        model.reportRequest = nil
        try await Task.sleep(for:.milliseconds(350))
        defaults.set(1.0,forKey:"PL.zoom")
        try check(game.hand.visibleHands.count == 3,"亮牌数量有误")
        let previous = app.user.hands.count
        app.mark()
        app.mark()
        try check(app.user.hands.count == previous+1 && app.user.hands[game.id]?.issues.isEmpty == true,"保存或复盘账本失败")
        model.next()
        try check(model.analysis == nil && model.reportRequest == nil,"下一手仍显示上一手的点评")
        model.togglePause()
        try await Task.sleep(for:.milliseconds(680))
        try check(model.session?.hand.hero == 5 && model.session?.hand.events.isEmpty == true,"暂停或换位失效")
        model.togglePause()
        app.selectedLab = .matrix
        try await Task.sleep(for:.milliseconds(720))
        try check(!model.isRunning && model.session?.hand.events.isEmpty == true,"离桌后仍在行动")
        app.selectedLab = .sixMax
        try await Task.sleep(for:.milliseconds(150))
        model.start(seed:730)
        try check(model.liveReview?.report == nil,"行动前不应显示建议")
        model.toggleSpeed()
        let begin = ContinuousClock.now
        model.play(.init(.fold))
        let elapsed = begin.duration(to:.now)
        try check(model.liveReview?.report?.decisions.first?.spot.move.kind == .fold,"弃牌后未即时返回反馈")
        print("SIX MAX IMMEDIATE",elapsed)
        let currentReview = model.liveReview
        model.openReport(0)
        try check(model.reportRequest != nil && !model.isRunning,"查看上一步时牌桌未暂停")
        try await capture("coach-detail-immediate",1232,800)
        try check(model.session?.hand.events.count == 1,"查看点评期间发生额外行动")
        model.reportRequest = nil
        try await capture("sixmax-live",1232,800)
        model.match()
        if model.session?.hand.result == nil {
            try check(model.canSkip,"弃牌后不能跳过")
            model.skip()
        }
        for _ in 0..<120 where model.session?.hand.result == nil { try await Task.sleep(for:.milliseconds(50)) }
        try check(model.session?.hand.result != nil && model.failure == nil,"电脑无法独立打完")
        try check(model.analysis === currentReview && currentReview?.report?.decisions.count == 1,"重复计算了整手")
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
        try check(model.panel == .callAllIn && model.session?.hand.events.count == 6,"全下跟注未要求确认")
        model.closePanel()
        model.match()
        model.confirmPanel()
        try check(model.session?.hand.events.last?.move.kind == .call && model.canSkip,"全下跟注失败")
        var all = try SixMaxSession(seed:73)
        try all.act(.init(.allIn))
        for _ in 0..<5 { try all.act(.init(.call)) }
        for _ in 0..<3 { try all.deal() }
        defaults.set(2,forKey:"PL.theme")
        model.preview(all)
        for _ in 0..<300 where model.analysis?.report?.complete != true { try await Task.sleep(for:.milliseconds(100)) }
        try await capture("sixmax-dark",1232,800)
        model.openReport()
        try await capture("coach-detail-dark",1232,800)
        model.reportRequest = nil
        try await Task.sleep(for:.milliseconds(650))
        print("SIX MAX CHECK COMPLETE")
    }
}
#endif
