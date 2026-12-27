import Foundation
import Testing
import Content
import PokerCore
import Training
import Storage

private func photographedQuestion(_ c:Catalog) throws -> Exercise {
    try Generator.make(#require(c.level("A101")),catalog:c,seed:3017682279,transfer:true)
}
private func photographedDraft() -> Draft {
    var d = Draft()
    d.set(1,["对手赢"])
    d.set(2,["对手赢"])
    d.reason = "双方都必须用两张底牌"
    d.confidence = .high
    return d
}

@Test func missingFiveOnPhotographedHand() throws {
    let c = try Catalog.load(), q = try photographedQuestion(c)
    #expect(Cards.show(q.hero) == "6♠ 2♠")
    #expect(Cards.show(q.board) == "7♣ 8♣ 4♣ A♣ K♣")
    #expect(Cards.show(q.other) == "2♣ 7♥")
    #expect(q.fields.count == 3)
    let f = q.entryField(0)
    #expect(f.requiredCount == 5)
    var s = Session([q],mode:.practice,seed:q.seed,immediate:true)
    s.draft = photographedDraft()
    #expect(!s.requiresReason)
    var learner = Learner()
    try learner.add(s)
    let token = s.submissionID
    for n in 0...4 {
        s.draft.set(0,Array(q.board.prefix(n)).map(Cards.label))
        learner.sessions[s.id] = s
        #expect(s.readiness.pending.count == 1)
        #expect(s.readiness.first?.target == .field(0))
        #expect(s.readiness.first?.instruction == "还需选 \(5-n) 张")
        #expect(throws:LabError.self) { try learner.submit(s.id,expected:token,catalog:c) }
        #expect(learner.attempts.isEmpty)
        #expect(learner.sessions[s.id] == s)
    }
    let board = q.board.map(Cards.label)
    s.draft.set(0,board)
    #expect(s.readiness.canSubmit)
    #expect(f.toggling("6♠",in:board) == board)
    #expect(f.toggling("7♣",in:board).count == 4)
    #expect(!f.isComplete(board+["6♠"]))
    #expect(!f.isComplete(["7♣","7♣","8♣","4♣","A♣"]))
    learner.sessions[s.id] = s
    let result = try learner.submit(s.id,expected:token,catalog:c)
    let a = try #require(result)
    #expect(a.evaluation.fields == [true,false,true])
    #expect(a.evaluation.reason == false)
    #expect(learner.sessions[s.id]?.feedback == true)
    let duplicate = try learner.submit(s.id,expected:token,catalog:c)
    #expect(duplicate == nil)
    #expect(learner.attempts.count == 1)
    try learner.validate(catalog:c)
}

@Test func validWrongAnswersAreNeverBlocked() throws {
    let c = try Catalog.load(), q = try photographedQuestion(c)
    var d = photographedDraft()
    d.reason = ""
    d.confidence = .none
    d.set(0,Array(q.fields[0].options.prefix(5)))
    #expect(d.complete(for:q,requireReason:false))
    #expect(!q.result(d).correct)
    #expect(!d.complete(for:q,requireReason:true))
    #expect(d.readiness(for:q,requireReason:true).first?.target == .reason)
    d.reason = q.reasonOptions.first { $0 != q.reason }!
    #expect(d.complete(for:q,requireReason:true))
    #expect(q.result(d).reason == false)
    d.set(2,[])
    let issue = d.readiness(for:q,requireReason:true).first
    #expect(issue?.target == .field(2))
    #expect(issue?.title == "对照后 · 摊牌结果")
}

@Test func decisionsAndInputsAcrossAllTemplates() throws {
    let catalog = try Catalog.load()
    var exercised = Set<String>(), kinds = Set<String>(), submitted = 0
    for level in catalog.levels {
        for transfer in [false,true] {
            for variant in [false,true] {
                let q = try Generator.make(level,catalog:catalog,seed:3017682279,transfer:transfer,variant:variant)
                var session = Session([q],mode:.practice,seed:q.seed,immediate:true)
                if q.maximumFrame > 0 {
                    #expect(session.readiness.first?.target == .replay)
                    session.draft.frame = q.maximumFrame
                }
                // Build a structurally complete answer without consulting the solution.
                for i in q.fields.indices {
                    let field = q.entryField(i)
                    kinds.insert(field.kind.rawValue)
                    let input:[String]
                    switch field.kind {
                    case .number,.slider: input = ["0"]
                    case .single: input = [try #require(field.options.first)]
                    case .multiple,.cards,.matrix:
                        input = field.allowsEmpty ? [] : Array(field.options.prefix(field.requiredCount ?? 1))
                    case .ordered: input = Array(field.options.reversed())
                    case .allocation: input = Array(repeating:"0",count:field.options.count)
                    }
                    #expect(field.isComplete(input),"\(level.id) · \(field.title)")
                    session.draft.set(i,input)
                }
                #expect(session.readiness.canSubmit,"\(level.id) · \(String(describing:session.readiness.first))")
                for i in q.fields.indices {
                    let field = q.entryField(i)
                    var gap = session.draft
                    gap.set(i,[])
                    let status = gap.readiness(for:q,requireReason:false)
                    if field.allowsEmpty { #expect(status.canSubmit && status.unselectedSets>0) }
                    else {
                        #expect(!status.canSubmit && status.first?.target.fieldIndex == i,"\(level.id) field \(i)")
                    }
                }
                var learner = Learner()
                try learner.add(session)
                let saved = try learner.submit(session.id,expected:session.submissionID,catalog:catalog)
                #expect(saved != nil)
                #expect(learner.attempts.count == 1)
                #expect(learner.sessions[session.id]?.feedback == true)
                try learner.validate(catalog:catalog)
                exercised.insert(level.id)
                submitted += 1
            }
        }
    }
    #expect(exercised.count == 144 && submitted == 576 && kinds.count == 8)
    print("SUBMIT TEMPLATE COVERAGE",exercised.count,submitted,kinds.sorted())
}

@Test func numericAndAllocationReadiness() throws {
    let c = try Catalog.load()
    let numeric = try Generator.make(#require(c.level("A104")),catalog:c,seed:2).fields[0]
    #expect(numeric.number(from:"  ２５．５％\n") == 25.5)
    #expect(numeric.number(from:"−3.2") == -3.2)
    for input in [""," ", "NaN","-inf","%","18%%","-","1.2.3","abc"] {
        #expect(!numeric.isComplete([input]))
    }
    #expect(numeric.accepts([" "+numeric.example[0]+"% "]))
    #expect(numeric.formattedInput(["２５％"]) == "25%")
    let slider = try Generator.make(#require(c.level("A107")),catalog:c,seed:2).fields[0]
    #expect(slider.isComplete(["0"]) && slider.isComplete(["100%"]))
    #expect(!slider.isComplete(["100.1"]) && !slider.isComplete(["-1"]))
    let weights = try Generator.make(#require(c.level("D203")),catalog:c,seed:62).fields[0]
    var values = Array(repeating:"0",count:weights.options.count)
    #expect(weights.isComplete(values))
    #expect(!weights.accepts(values))
    for index in values.indices {
        for bad in ["","1.1","-0.25","NaN","abc"] {
            values[index] = bad
            #expect(weights.issue(values,at:7)?.target == .weight(7,index))
        }
        values[index] = "０．５"
    }
    #expect(weights.isComplete(values))
}

@Test func reasonRequirementsAndReplay() throws {
    let c = try Catalog.load()
    let q = try Generator.make(#require(c.level("B101")),catalog:c,seed:222)
    for mode in [Mode.practice,.challenge,.mix,.quick,.retry,.variant,.ten] {
        var s = Session([q],mode:mode,seed:q.seed,immediate:mode == .practice)
        s.draft.answers = q.solution
        #expect(s.readiness.first?.target == .replay)
        s.draft.frame = q.maximumFrame
        #expect(s.readiness.canSubmit == (mode != .challenge))
        s.draft.reason = q.reason
        #expect(s.readiness.canSubmit)
        s.draft.set(0,Array(q.fields[0].options.dropLast()))
        #expect(s.readiness.first?.instruction == "还需依次选择 1 项")
    }
    for route in c.routes {
        let problem = try Generator.capstone(route,catalog:c,seed:32)
        var s = Session([problem],mode:.route,seed:problem.seed,immediate:false)
        s.draft.answers = problem.solution
        s.draft.frame = problem.maximumFrame
        #expect(s.readiness.first?.target == .reason)
        s.draft.reason = problem.reason
        #expect(s.readiness.canSubmit)
        var learner = Learner()
        try learner.add(s)
        _ = try learner.submit(s.id,expected:s.submissionID,catalog:c)
        #expect(learner.sessions[s.id]?.ended == true)
    }
}

@Test func archivedPartialSelectionAndResumedDraft() throws {
    let c = try Catalog.load()
    var original = try photographedQuestion(c)
    original.fields[0].requiredCount = nil
    var s = Session([original],mode:.practice,seed:456,immediate:true)
    s.draft = photographedDraft()
    s.draft.set(0,["7♣"])
    var state = Learner()
    try state.add(s)
    let data = try Archive(state,catalog:c).data()
    var resumed = try Archive.preview(data,catalog:c).learner
    #expect(resumed.sessions[s.id]?.readiness.first?.instruction == "还需选 4 张")
    #expect(throws:LabError.self) { try resumed.submit(s.id,expected:s.submissionID,catalog:c) }
    resumed.sessions[s.id]?.draft.set(0,original.board.map(Cards.label))
    let result = try resumed.submit(s.id,expected:s.submissionID,catalog:c)
    let record = try #require(result)
    #expect(record.evaluation.fields == [true,false,true])
    // Simulate the wire format of a previously accepted one-card mistake.
    let wire = try Archive(resumed,catalog:c).data()
    var json = try #require(JSONSerialization.jsonObject(with:wire) as? [String:Any])
    var user = try #require(json["learner"] as? [String:Any])
    var attempts = try #require(user["attempts"] as? [String:[String:Any]])
    var attempt = try #require(attempts[record.id])
    attempt["draft"] = try JSONSerialization.jsonObject(with:JSONEncoder().encode(s.draft))
    attempt["evaluation"] = try JSONSerialization.jsonObject(with:JSONEncoder().encode(original.result(s.draft)))
    attempts[record.id] = attempt
    user["attempts"] = attempts; json["learner"] = user
    let old = try Archive.preview(JSONSerialization.data(withJSONObject:json),catalog:c)
    #expect(old.learner.attempts[record.id]?.evaluation.fields.first == false)
}
