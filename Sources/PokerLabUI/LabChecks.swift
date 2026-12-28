#if DEBUG
import Foundation
import PokerCore
import Training

@MainActor enum LabChecks {
    static func run(_ app:Workspace,capture:(String,Int,Int) async throws -> Void) async throws {
        func check(_ ok:Bool, _ hint:String) throws { if !ok { throw LabError(hint) } }
        let defaults = UserDefaults.standard
        let keys = ["PL.theme","PL.zoom","PL.motion"]
        let old = keys.map { defaults.object(forKey:$0) }
        defer { for (key,value) in zip(keys,old) { defaults.set(value,forKey:key) } }
        defaults.set(1,forKey:"PL.theme")
        defaults.set(1.0,forKey:"PL.zoom")
        defaults.set(true,forKey:"PL.motion")
        try check(LabPage.allCases.count == 3,"训练导航重复")
        app.open(.sixMax)
        let m = app.sixMax
        m.start(seed:909)
        try await capture("lab-table",1232,800)
        let original = m.session?.hand.visibleHands
        m.openPanel(.style(2))
        try await capture("lab-styles",1232,800)
        m.play(.init(.fold))
        try check(m.session?.hand.actions.isEmpty == true && !m.isRunning,"风格选择中仍可行动")
        m.setStyle(SixMaxProfile(.caller),player:2)
        try check(m.session?.profiles[1].preset == .caller && m.session?.hand.visibleHands == original,"更换风格时换了牌")
        m.openPanel(.custom(4))
        try await capture("lab-custom",1232,800)
        let profile = SixMaxProfile(width:160,aggression:65,bluff:37,name:"河牌观察员")
        m.setStyle(profile,player:4)
        try check(m.session?.profiles[3] == profile && m.session?.profiles[1].preset == .caller,"对手设置串位")
        m.openPanel(.style(3))
        try await capture("lab-reuse",1232,800)
        m.closePanel()
        m.openPanel(.allIn)
        try await capture("lab-all-in",1232,800)
        m.match()
        try check(m.panel == .allIn && m.session?.hand.actions.isEmpty == true,"未确认已经投入")
        m.closePanel()
        try check(m.isRunning && m.session?.hand.pot == 150,"取消全下改变了底池")
        defaults.set(2,forKey:"PL.theme")
        defaults.set(1.35,forKey:"PL.zoom")
        m.openPanel(.style(5))
        try await capture("lab-style-small",870,638)
        m.openPanel(.custom(5))
        try await capture("lab-custom-small",870,638)
        m.closePanel()
        defaults.set(false,forKey:"PL.motion")
        m.openPanel(.allIn)
        try await capture("lab-shove-dark",870,638)
        m.confirmPanel()
        m.openPanel(.style(2))
        let recorded = m.session?.hand.actions.count
        try await Task.sleep(for:.milliseconds(720))
        try check(recorded == 1 && m.session?.hand.actions.count == 1,"弹框没暂停电脑")
        m.setStyle(SixMaxProfile(.tight),player:2)
        try check(m.session?.profiles[1].preset == .caller && m.preferences.profiles[1].preset == .tight,"中途切换覆盖了实战快照")
        m.skip()
        for _ in 0..<100 where m.session?.hand.result == nil { try await Task.sleep(for:.milliseconds(50)) }
        try check(m.session?.record()?.sixMaxProfiles?[1].preset == .caller,"牌谱丢失原对手风格")
        m.next()
        m.togglePause()
        try check(m.session?.profiles == m.preferences.profiles && m.session?.profile(at:1)?.preset == .tight,"下一手没按玩家调整")
        try await capture("lab-rotated",870,638)
        var game = try SixMaxSession(seed:77)
        try game.act(.init(.raise,to:250))
        try game.act(.init(.allIn))
        for _ in 0..<4 { try game.act(.init(.fold)) }
        m.start()
        m.preview(game)
        m.match()
        try await capture("lab-all-call",870,638)
        m.closePanel()
        try check(m.session?.hand.pot == game.hand.pot,"关闭跟注框扣款")
        let suiteID = "labcheck-" + UUID().uuidString
        if let test = UserDefaults(suiteName:suiteID) {
            defer { test.removePersistentDomain(forName:suiteID) }
            m.preferences.save(test)
            let fresh = SixMaxModel(defaults:test)
            fresh.start()
            try check(fresh.session?.profiles == m.preferences.profiles && fresh.preferences.customized[4] == profile,"自定义偏好未持久化")
        }
        defaults.set(1,forKey:"PL.theme")
        defaults.set(1.0,forKey:"PL.zoom")
        defaults.set(true,forKey:"PL.motion")
        app.open(.deal)
        let table = app.table
        table.restore(Deal(seed:3270699,mode:.any,stage:4))
        try await capture("lab-merged",1232,800)
        try check(app.selectedLab == .deal && table.followsDeal,"发牌入口不匹配")
        let count = table.computations, board = table.deal.board
        table.pot = "31"; table.bet = "12.5"; table.amounts()
        try check(table.polar.pot == 31 && table.polar.bet == 12.5 && count == table.computations,"攻防金额同步错误或重算牌面")
        app.go(.search)
        try await Task.sleep(for:.milliseconds(150))
        app.open(.polar)
        try await capture("lab-polar",1232,800)
        try check(app.selectedLab == .deal && table.deal.board == board,"搜索攻防重发了牌")
        table.useDealPrice(false)
        let independent = table.polar
        table.undo()
        try check(table.polar.pot == independent.pot && table.polar.bet == independent.bet,"独立参数被覆盖")
        table.useDealPrice(true)
        try check(table.polar.pot == table.deal.pot && table.polar.bet == table.deal.bet,"重新联动失败")
        defaults.set(1.35,forKey:"PL.zoom")
        try await capture("lab-narrow",870,638)
        app.polarToken += 1
        try await capture("lab-polar-small",870,638)
        table.quiz = true
        app.polarToken += 1
        try await capture("lab-concealed",870,638)
        print("LAB PAGE AND STYLE CHECK COMPLETE")
    }
}
#endif
