import Testing
import Foundation
import Content
import Training
import PokerCore
import Storage

private func submit(_ learner: inout Learner, _ sid: String, _ c: Catalog, correct: Bool = true, reason: Bool = true,
                    hint: Bool = false, flag: Bool = false) throws {
    var s = learner.sessions[sid]!
    var d = Draft()
    let q = s.current
    d.hinted = hint; d.flagged = flag
    d.frame = q.maximumFrame
    d.answers = q.solution
    d.reason = reason ? q.reason : q.reasonOptions.first { $0 != q.reason }!
    if !correct { d.set(0,["-12345"]) }
    s.draft = d; learner.sessions[sid] = s
    _ = try learner.submit(sid,expected:s.submissionID,catalog:c)
    let again = try learner.submit(sid,expected:s.submissionID,catalog:c)
    #expect(again == nil)
}
@Test func challengeAndMastery() throws {
    let c = try Catalog.load()
    var user = Learner()
    for j in 0..<2 {
        let s = try Planner.plan(["E303"],catalog:c,mode:.challenge,seed:UInt32(55+j),avoiding:user.seen)
        try user.add(s)
        for i in 0..<5 { try submit(&user,s.id,c,correct:i != 0,reason:i > 1) }
        let score = Stars(user.records(user.sessions[s.id]!))
        #expect(score.earned == [true,false,true])
        #expect(user.challengeScores("E303").map(\.total).max() == 2)
        if j == 0 { #expect(Competency(user.at("E303")).count == 5) }
    }
    #expect(!Competency(user.at("E303")).stable)
    var clean = Learner()
    let s = try Planner.plan(["A103"],catalog:c,mode:.challenge,seed:2)
    try clean.add(s)
    try submit(&clean,s.id,c,hint:true)
    for _ in 0..<5 { try submit(&clean,s.id,c) }
    #expect(clean.attempts.count == 6)
    #expect(clean.sessions[s.id]?.ended == true)
    #expect(clean.challengeScores("A103").first?.answers == 5)
    #expect(Competency(clean.at("A103")).count == 5)
}
@Test @MainActor func resumeBackupAndRestore() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    defer { try? FileManager.default.removeItem(at:folder) }
    let c = try Catalog.load()
    var u = Learner()
    let a = try Planner.plan(["A204"],catalog:c,mode:.practice,seed:5)
    let b = try Planner.plan(["B104"],catalog:c,mode:.practice,seed:7)
    let mixed = try Planner.plan(["A103","D203"],catalog:c,mode:.mix,count:10,seed:42,immediate:false)
    #expect(Set(mixed.problems.map(\.levelID)) == ["A103","D203"])
    try u.add(a); try u.add(b); try u.add(mixed)
    u.sessions[a.id]!.draft.set(0,["30.4"])
    u.sessions[b.id]!.draft.note = "先看执行区间"
    for i in 0..<10 { try submit(&u,mixed.id,c,flag:i == 2) }
    #expect(u.records(u.sessions[mixed.id]!)[2].draft.flagged)
    #expect(u.challengeScores("D203").isEmpty)
    u.favorites.insert("A103")
    do {
        let store = try LocalStore(directory:folder)
        _ = try store.load(catalog:c)
        try store.save(u)
        try store.save(u)
    }
    let reopened = try LocalStore(directory:folder)
    let read = try reopened.load(catalog:c)
    #expect(read.sessions == u.sessions)
    #expect(read.attempts == u.attempts)
    #expect(read.active("A204",mode:.practice)?.draft.input(0) == ["30.4"])
    #expect(read.active("B104",mode:.practice)?.draft.note == "先看执行区间")
    let data = try Archive(read,catalog:c).data()
    let archive = try Archive.preview(data,catalog:c)
    let target = try LocalStore(directory:folder.appendingPathComponent("second"))
    _ = try target.load(catalog:c)
    try target.restore(archive,catalog:c)
    let saved = try target.restore(archive,catalog:c)
    #expect(FileManager.default.fileExists(atPath:saved.path))
    #expect(throws:(any Error).self) { _ = try Archive.preview(data.dropLast(10),catalog:c) }
    let after = try target.load(catalog:c)
    #expect(after.attempts.count == 10)
    #expect(after.sessions == read.sessions)
    #expect(after.favorites == read.favorites)
}

@Test func everyQuickTemplateHasAnActionAndTenRoundsCoverAllAreas() throws {
    let c = try Catalog.load()
    for template in Planner.decisionTemplates {
        let session = try Planner.plan([template],catalog:c,mode:.quick,seed:70)
        #expect(session.current.fields.count == 1)
        #expect(session.current.fields[0].kind == .single)
    }
    let ten = try Planner.plan(c.levels.map(\.id),catalog:c,mode:.ten,seed:738)
    #expect(Set(ten.problems.map(\.levelID)).count == 10)
    #expect(Set(ten.problems.map { $0.levelID.prefix(1) }).count == 6)
    #expect(ten.problems.allSatisfy { $0.fields.count == 1 && $0.fields[0].kind == .single })
    #expect(!ten.immediate)
    var u = Learner()
    try u.add(ten)
    for i in 0..<3 { try submit(&u,ten.id,c,flag:i == 2) }
    #expect(u.visible.isEmpty)
    u.sessions[ten.id]!.ended = true
    #expect(u.visible.count == 3)
    #expect(u.priority(u.sessions[ten.id]!).first?.draft.flagged == true)
    for id in ten.problems.map(\.levelID) { #expect(u.challengeScores(id).isEmpty) }
}

@Test func independentAttemptsAndSpacedRechecks() throws {
    let catalog = try Catalog.load()
    var user = Learner()
    let s = try Planner.plan(["E303"],catalog:catalog,mode:.practice,seed:88)
    let q = s.current
    let origin = Date(timeIntervalSince1970:1_700_000_000)
    var ids = [String]()
    for (i,offset) in [0,12,90000,90001].enumerated() {
        var round = Session([q],mode:i == 0 ? .practice : .retry,seed:88,immediate:false,now:origin)
        round.draft.answers = q.solution
        round.draft.reason = q.reason
        if i == 0 { round.draft.confidence = .low }
        try user.add(round)
        _ = try user.submit(round.id,expected:round.submissionID,catalog:catalog,at:origin.addingTimeInterval(TimeInterval(offset)))
        ids.append(round.submissionID)
    }
    #expect(user.ordered.filter(\.first).count == 1)
    #expect(user.ordered.filter(\.recheck).count == 1)
    #expect(user.review[ids[0]]?.interval == 1)
    #expect(Competency(user.ordered).count == 1)
    user.spaced = true; user.spaced = false
    #expect(user.review.count == 1)
    let archive = try Archive(user,catalog:catalog).data()
    let restored = try Archive.preview(archive,catalog:catalog)
    #expect(restored.learner.review == user.review)
}
@Test func allLevelsOpenAndDoNotShareStars() throws {
    let c = try Catalog.load()
    var u = Learner()
    let round = try Planner.plan(["E303"],catalog:c,mode:.challenge,seed:193)
    try u.add(round)
    for _ in 0..<5 { try submit(&u,round.id,c,correct:false,reason:false) }
    #expect(u.challengeScores("E303").first?.total == 0)
    let hard = try Planner.plan(["F108"],catalog:c,mode:.challenge,seed:194)
    try u.add(hard)
    #expect(u.active("F108",mode:.challenge) != nil)
    #expect(u.challengeScores("F108").isEmpty)
    let export = try Archive(u,catalog:c).data()
    let restored = try Archive.preview(export,catalog:c)
    #expect(restored.learner.challengeScores("E303").first?.total == 0)
}

@Test @MainActor func deleteTrainingRoundAndReopen() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:folder) }
    let catalog = try Catalog.load()
    let store = try LocalStore(directory:folder)
    var user = try store.load(catalog:catalog)
    let challenge = try Planner.plan(["E303"],catalog:catalog,mode:.challenge,seed:65)
    let pending = try Planner.plan(["A103"],catalog:catalog,mode:.practice,seed:10)
    try user.add(challenge)
    try user.add(pending)
    for _ in 0..<5 { try submit(&user,challenge.id,catalog,reason:false) }
    user.notes["E303"] = "保留"
    user.favorites.insert("E303")
    try store.save(user)
    #expect(!user.review.isEmpty && user.attempts.count == 5)
    let original = user
    #expect(throws:LabError.self) { try user.deleteRounds([challenge.id,pending.id]) }
    #expect(user == original)
    try user.deleteRounds([challenge.id])
    try user.validate(catalog:catalog)
    try store.save(user)
    let after = try LocalStore(directory:folder).load(catalog:catalog)
    #expect(after.review.isEmpty && after.attempts.isEmpty && after.challengeScores("E303").isEmpty)
    #expect(after.sessions[pending.id] == pending)
    #expect(after.notes["E303"] == "保留" && after.favorites.contains("E303"))
}
