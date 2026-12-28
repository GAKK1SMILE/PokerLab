#if DEBUG
import SwiftUI
import Training
import Content
import PokerCore

/// Interacts with the same Workspace methods as a normal window. Only
/// the isolated in-memory inspection run invokes this harness.
@MainActor enum SubmissionChecks {
    static func run(_ app:Workspace,capture:(String,Int,Int) async throws->Void) async throws {
        func show(_ code:String,_ seed:UInt32 = 812,transfer:Bool = false) throws -> Session {
            guard let level = app.catalog.level(code) else { throw LabError(code) }
            let q = try Generator.make(level,catalog:app.catalog,seed:seed,transfer:transfer)
            let s = Session([q],mode:.practice,seed:seed,immediate:true)
            try app.user.add(s); app.go(.play(s.id),root:true)
            return s
        }
        func verifyMissing(_ target:AnswerTarget,_ token:String) throws {
            let saved = app.user.attempts.count
            app.submit(token)
            guard app.answerJump?.target == target,app.session?.submissionID == token,
                  app.session?.feedback == false,app.user.attempts.count == saved,!app.busy else {
                throw LabError("缺项定位或计分有误 \(target)")
            }
        }
        let first = try show("A101",3017682279,transfer:true)
        let token = first.submissionID
        app.toggleAnswer("对手赢",field:1,token:token)
        app.toggleAnswer("对手赢",field:2,token:token)
        app.draft(\.confidence,.high); app.draft(\.reason,"双方都必须用两张底牌")
        try await capture("submit-missing",1232,800)
        try verifyMissing(.field(0),token)
        try await capture("submit-locate",1232,800)
        for card in first.current.board.prefix(4) { app.toggleAnswer(Cards.label(card),field:0,token:token) }
        try verifyMissing(.field(0),token)
        try await capture("submit-one-left",1232,800)
        app.answer(0,first.current.board.map(Cards.label),token:token)
        guard app.session?.readiness.canSubmit == true else { throw LabError("已填写仍不能提交") }
        try await capture("submit-ready",1232,800)
        app.submit(token); app.submit(token)
        guard app.user.attempts.count == 1,app.session?.feedback == true,
              app.user.attempts[token]?.evaluation.fields == [true,false,true],
              app.user.attempts[token]?.evaluation.reason == false else { throw LabError("错误答案或重复提交处理不正确") }
        try await capture("submit-feedback",1232,800)
        let challenge = try Planner.plan(["A101"],catalog:app.catalog,mode:.challenge,seed:25)
        try app.user.add(challenge); app.go(.play(challenge.id),root:true)
        for (i,answer) in challenge.current.solution.enumerated() { app.answer(i,answer) }
        try await capture("submit-challenge",1232,800)
        try verifyMissing(.reason,challenge.submissionID)
        try await capture("submit-reason",1232,800)
        app.draft(\.reason,challenge.current.reason)
        app.submit(challenge.submissionID)
        guard app.session?.index == 1,app.session?.feedback == false else { throw LabError("挑战无法进入下一题") }
        let numeric = try show("A104",transfer:true)
        app.answer(0,["１２．３％"]); app.answer(1,["abc"])
        try verifyMissing(.field(1),numeric.submissionID)
        try await capture("submit-number",1232,800)
        let ordered = try show("B101")
        try await capture("submit-replay",1232,800)
        app.draft(\.frame,ordered.current.maximumFrame)
        app.answer(0,Array(ordered.current.fields[0].options.prefix(3)))
        try verifyMissing(.field(0),ordered.submissionID)
        try await capture("submit-ordered",1232,800)
        let matrix = try show("A301")
        try verifyMissing(.field(0),matrix.submissionID)
        try await capture("submit-matrix",1232,800)
        let weights = try show("D203",transfer:true)
        var partial = weights.current.fields[0].example
        partial[partial.count-1] = "1.2"
        app.answer(0,partial)
        try verifyMissing(.weight(0,partial.count-1),weights.submissionID)
        try await capture("submit-weights",1232,800)
        let slider = try show("A107")
        app.answer(0,["101"])
        try verifyMissing(.field(0),slider.submissionID)
        try await capture("submit-slider",1232,800)
        let empty = try show("A103")
        guard empty.current.fields[0].allowsEmpty else { throw LabError("未保留空集选项") }
        try await capture("submit-empty",1232,800)
        let old = UserDefaults.standard.object(forKey:"PL.zoom")
        defer { UserDefaults.standard.set(old,forKey:"PL.zoom") }
        UserDefaults.standard.set(1.35,forKey:"PL.zoom")
        let narrow = try show("A101",3017682279,transfer:true)
        app.answer(1,["对手赢"]); app.answer(2,["对手赢"])
        try await capture("submit-narrow",870,610)
        try verifyMissing(.field(0),narrow.submissionID)
        try await capture("submit-narrow-jump",870,610)
        app.answer(0,narrow.current.board.map(Cards.label))
        try await capture("submit-narrow-ready",870,610)
        let transfer = try show("A104",transfer:true)
        for (i,field) in transfer.current.solution.dropLast().enumerated() { app.answer(i,field) }
        try await capture("submit-transfer",870,610)
        try verifyMissing(.field(transfer.current.fields.count-1),transfer.submissionID)
        try await capture("submit-transfer-jump",870,610)
        try app.user.validate(catalog:app.catalog)

        // Exercise the independent random-deal decision entry, including
        // optional percentages, pending price edits and duplicate returns.
        app.go(.lab,root:true); app.selectedLab = .deal
        let table = app.table
        table.restore(Deal(seed:3270699,mode:.any,stage:5))
        table.quiz = true
        for _ in 0..<100 where table.odds == nil { try await Task.sleep(for:.milliseconds(15)) }
        let saved = app.user.lab.count
        table.estimate = "101%"
        table.decide(.call)
        guard table.concealed,table.decisionIssue != nil,app.user.lab.count == saved else { throw LabError("权益越界仍被保存") }
        try await capture("submit-quiz-invalid",1232,800)
        table.estimate = " ２５％ "
        table.pot = "47 BB"
        table.decide(.fold)
        guard table.concealed,table.decisionIssue != nil,app.user.lab.count == saved else { throw LabError("未应用金额被提交") }
        table.amounts()
        guard table.deal.pot == 47,table.estimateValue == 25 else { throw LabError("修改金额后丢失作答") }
        guard table.decisionIssue == nil else { throw LabError("带单位输入被拒绝") }
        table.decide(.call); table.decide(.call)
        guard table.reveal,app.user.lab.count == saved+1,app.user.lab.last?.estimate == 25 else { throw LabError("随机作答重复或估计值错误") }
        try await capture("submit-quiz-ready",1232,800)
        print("SUBMISSION CHECK COMPLETE")
    }
}
#endif
