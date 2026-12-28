#if DEBUG
import Foundation
import Content
import Training
import PokerCore

/// Walk the learning flow against the window's real, in-memory workspace.
/// Keeping this independent from the source catalog catches stale UI links.
@MainActor enum CourseChecks {
    static func run(_ app:Workspace,capture:WindowCapture) async throws {
        try checkUI(app.pages == [.gallery] && app.destination == .gallery,"首页不是图录")
        try checkUI(Destination.allCases.map(\.label) == ["图录","随机训练","复盘"],"主导航不一致")
        try checkUI(!SearchDestination.allCases.contains { $0.rawValue.contains("路线") },"搜索仍有旧导航")
        let course = app.course
        try await capture("home",1232,800)
        app.openArea("A")
        try checkUI(app.pages == [.gallery,.chapter("A1")],"训练区没有直接显示专题")
        try await capture("chapter",1232,800)
        guard let level = course.level("A101") else { throw LabError("未找到首关") }
        app.openLesson(level)
        try checkUI(app.pages == [.gallery,.chapter("A1"),.level("A101")],"缺少第一关层级")
        try await capture("lesson",1232,800)
        let original = app.pages
        app.openConcept("K001")
        guard case .term("K001") = app.panel else { throw LabError("本关概念没有在原地打开") }
        app.back()
        try checkUI(app.pages == original && app.panel == nil,"关卡在关闭概念后改变")
        let q = try Generator.make(level,catalog:app.catalog,seed:3017682279,transfer:true)
        let s = Session([q],mode:.practice,seed:q.seed,immediate:true)
        try app.user.add(s)
        app.go(.play(s.id))
        app.answer(1,q.solution[1])
        app.draft(\.note,"先比公共牌，再看底牌能否改善。")
        app.back()
        app.navigate(.gallery)
        try checkUI(app.courseProgress.suggestion(in:course.levels)?.id == "A101","未能恢复最近的草稿")
        try await capture("draft",1232,800)
        app.openLesson(level)
        try checkUI(app.session?.id == s.id && app.session?.draft.input(1) == q.solution[1],"恢复了不同的练习")
        try checkUI(app.session?.draft.note == "先比公共牌，再看底牌能否改善。","草稿丢失")
        for i in q.fields.indices { app.answer(i,q.solution[i]) }
        try await capture("answer",1232,800)
        app.submit(s.submissionID)
        try checkUI(app.session?.feedback == true && app.courseProgress.practiced == ["A101"],"已练数量有误")
        try await capture("feedback",1232,800)
        app.next(s.id)
        try checkUI(app.pages == [.gallery,.chapter("A1"),.level("A102")],"未前往第二关")
        try checkUI(app.user.sessions[s.id]?.ended == true && app.continuable.isEmpty,"上一关没有结束")
        try await capture("next",1232,800)
        app.back()
        try await capture("practiced",1232,800)
        app.back()
        try checkUI(app.page == .gallery && app.courseProgress.suggestion(in:course.levels)?.id == "A102","进度未同步")
        try await capture("home-progress",1232,800)
        app.go(.level("A108"))
        try await capture("topic-end",1232,800)
        app.step(from:"A108")
        try checkUI(app.pages == [.gallery,.chapter("A2"),.level("A201")],"跨专题错误")
        app.step(from:"A308")
        try checkUI(app.pages == [.gallery,.chapter("B1"),.level("B101")],"跨区错误")
        app.step(from:"B101",by:-1)
        try checkUI(app.pages == [.gallery,.chapter("A3"),.level("A308")],"向前回看错误")
        app.search()
        app.globalQuery = "A103"
        app.go(.level("A103"))
        app.back()
        try checkUI(app.page == .search && app.globalQuery == "A103","搜索返回丢失")
        app.go(.level("F208"),root:true)
        app.step(from:"F208")
        try checkUI(app.pages == [.gallery],"最后一关出现无效入口")
        for area in course.areas {
            app.openArea(area.id)
            guard case .chapter(let id) = app.page, course.topic(id)?.areaId == area.id else {
                throw LabError("训练区错位 "+area.id)
            }
            app.back()
            try checkUI(app.page == .gallery,"训练区返回路径有误")
        }
        app.openArea("A"); app.go(.level("A101"))
        for item in course.levels {
            try checkUI(app.pages == [.gallery,.chapter(item.moduleId),.level(item.id)],"主线跳过 "+item.id)
            app.step(from:item.id)
        }
        try checkUI(app.pages == [.gallery] && app.user.attempts.count == 1,"浏览不应修改作答")
        let records = app.visibleAttempts
        app.history(records)
        try checkUI(app.historyFilter.linked == Set(records.map(\.id)),"关联复盘的范围不正确")
        app.historyFilter.level = "F208"
        try checkUI(!records.isEmpty && records.allSatisfy { !app.historyFilter.matches($0) },"关卡筛选失效")
        app.history(scope:.review)
        try checkUI(app.historyFilter.scope == .review && app.historyFilter.linked == nil && !app.historyFilter.hasCriteria,
                    "进入复习时遗留旧筛选")
        try app.user.validate(catalog:app.catalog)
        print("COURSE CHECK",course.areas.count,course.topics.count,course.levels.count,"COMPLETE")
    }
}
#endif
