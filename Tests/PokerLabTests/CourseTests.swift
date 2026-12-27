import Foundation
import Testing
import Content
import Training
import Storage

private func exampleSession(_ id:String,catalog:Catalog,at date:TimeInterval,mode:Mode = .practice) throws -> Session {
    let q = try Generator.make(#require(catalog.level(id)),catalog:catalog,seed:147)
    return Session([q],mode:mode,seed:q.seed,immediate:true,now:Date(timeIntervalSinceReferenceDate:date))
}
private func recordLesson(_ id:String,catalog:Catalog,user:inout Learner,at time:TimeInterval,
                          mode:Mode = .practice,skip:Bool = false,wrong:Bool = false) throws {
    var s = try exampleSession(id,catalog:catalog,at:time,mode:mode)
    let q = s.current
    s.draft.answers = q.solution
    if wrong { s.draft.set(0,["0"]) }
    s.draft.frame = q.maximumFrame
    try user.add(s)
    try user.submit(s.id,expected:s.submissionID,catalog:catalog,skip:skip,at:Date(timeIntervalSinceReferenceDate:time+1))
    if !skip { user.sessions[s.id]?.advance() }
}

@Test func courseIsOneCompleteOrderedSequence() throws {
    let c = try Catalog.load()
    let sequence = Course(c)
    #expect(sequence.areas.map(\.id) == ["A","B","C","D","E","F"])
    #expect(sequence.topics.count == 18)
    #expect(sequence.levels.count == 144)
    #expect(Set(sequence.levels.map(\.id)) == Set(c.levels.map(\.id)))
    for a in c.areas {
        let lessons = sequence.areaLevels(a.id)
        #expect(lessons.allSatisfy { $0.areaId == a.id })
        #expect(lessons.count == sequence.topics(in:a.id).count*8)
    }
    for topic in sequence.topics {
        let chapter = sequence.levels(in:topic.id)
        #expect(chapter.count == 8)
        #expect(chapter.map(\.id) == chapter.map(\.id).sorted())
        #expect(chapter.allSatisfy { $0.moduleId == topic.id })
        #expect(sequence.followingTopic(topic.id)?.id == sequence.neighbor(of:chapter.last!.id,offset:1)?.moduleId)
    }
    var visited = [String](), next = sequence.levels.first
    while let current = next, visited.count <= sequence.levels.count {
        visited.append(current.id)
        next = sequence.neighbor(of:current.id,offset:1)
        if let n = next { #expect(sequence.neighbor(of:n.id,offset:-1) == current) }
    }
    #expect(visited == sequence.levels.map(\.id))
    #expect(sequence.neighbor(of:"A101",offset:-1) == nil)
    #expect(sequence.neighbor(of:"A108",offset:1)?.id == "A201")
    #expect(sequence.neighbor(of:"A308",offset:1)?.id == "B101")
    #expect(sequence.neighbor(of:"F208",offset:1) == nil)
    #expect(sequence.neighbor(of:"R01",offset:1) == nil)
}

@Test func termsAreAvailableWithinTheTeachingLevel() throws {
    let c = try Catalog.load()
    var terms = Set<String>()
    for lesson in c.levels {
        let data = CourseTerms(level:lesson,terms:lesson.conceptIds.compactMap(c.concept))
        let ids = (data.core+data.more).map(\.id)
        #expect((1...3).contains(data.core.count))
        #expect(ids.count == Set(ids).count)
        #expect(Set(ids) == Set(lesson.conceptIds))
        terms.formUnion((data.core+data.more).filter { $0.levelId==lesson.id }.map(\.id))
        if lesson.id == "A101" { #expect(data.core.map(\.id) == ["K001","K011","K265"]) }
    }
    #expect(terms == Set(c.concepts.map(\.id)))
    #expect(terms.count == 288)
}

@Test func courseProgressUsesRealAnswersAndKeepsTheCurrentLesson() throws {
    let c = try Catalog.load(), course = Course(c)
    var user = Learner()
    #expect(CourseProgress(user).suggestion(in:course.levels)?.id == "A101")
    try recordLesson("A101",catalog:c,user:&user,at:10,skip:true)
    #expect(CourseProgress(user).practiced.isEmpty)
    try recordLesson("A101",catalog:c,user:&user,at:20)
    try recordLesson("A101",catalog:c,user:&user,at:30)
    #expect(CourseProgress(user).count(in:course.levels)==1)
    #expect(CourseProgress(user).suggestion(in:course.levels)?.id=="A102")
    try recordLesson("E303",catalog:c,user:&user,at:40,mode:.mix)
    try recordLesson("C101",catalog:c,user:&user,at:50,mode:.retry)
    #expect(CourseProgress(user).suggestion(in:course.levels)?.id=="A102")
    try recordLesson("A104",catalog:c,user:&user,at:55,wrong:true)
    #expect(CourseProgress(user).practiced.contains("A104"))
    #expect(CourseProgress(user).suggestion(in:course.levels)?.id=="A105")
    var paused = try exampleSession("A206",catalog:c,at:60)
    paused.draft.note = "保留草稿"
    try user.add(paused)
    let progress = CourseProgress(user)
    #expect(progress.suggestion(in:course.levels)?.id=="A206")
    #expect(progress.suggestion(in:course.levels(in:"A1"))?.id=="A105")
    #expect(progress.suggestion(in:course.areaLevels("B"))?.id=="B101")
    #expect(progress.draft(for:"A206")?.draft.note=="保留草稿")
    try recordLesson("A308",catalog:c,user:&user,at:70)
    #expect(CourseProgress(user).suggestion(in:course.levels)?.id=="B101")
    let restored = try Archive.preview(Archive(user,catalog:c).data(),catalog:c).learner
    #expect(CourseProgress(restored).practiced == CourseProgress(user).practiced)
    #expect(CourseProgress(restored).draft(for:"A206")?.id == paused.id)
}

@Test func completeTopicAndFinalLessonHaveSafeDestinations() throws {
    let c = try Catalog.load(), course = Course(c)
    var learner = Learner()
    for (i,item) in course.levels.enumerated() {
        try recordLesson(item.id,catalog:c,user:&learner,at:Double(i*3))
        if item.id == "A108" {
            let p = CourseProgress(learner)
            #expect(p.suggestion(in:course.levels(in:"A1")) == nil)
            #expect(p.suggestion(in:course.areaLevels("A"))?.id=="A201")
        }
    }
    let p = CourseProgress(learner)
    #expect(p.practiced.count == 144)
    #expect(p.suggestion(in:course.levels) == nil)
    #expect(p.suggestion(in:[]) == nil)
    #expect(course.nextLabel(after:course.levels.last!) == "回到图录")
}

@Test func historicalComprehensiveSessionsArePreserved() throws {
    let c = try Catalog.load()
    var learner = Learner()
    for route in c.routes {
        let q = try Generator.capstone(route,catalog:c,seed:44)
        var s = Session([q],mode:.route,seed:44,immediate:false)
        if route.id == "R01" {
            try learner.add(s)
        } else {
            s.draft.answers = q.solution; s.draft.frame = q.maximumFrame; s.draft.reason = q.reason
            try learner.add(s)
            try learner.submit(s.id,expected:s.submissionID,catalog:c)
        }
    }
    let restored = try Archive.preview(Archive(learner,catalog:c).data(),catalog:c).learner
    #expect(restored.sessions.count == c.routes.count)
    #expect(restored.attempts.count == c.routes.count-1)
    #expect(restored.sessions.values.filter(\.isActive).count == 1)
    #expect(CourseProgress(restored).practiced.isEmpty)
    #expect(Mode.route.displayName == "综合练习")
}

@Test func galleryAndLessonsWorkWithoutLegacyPaths() throws {
    let source = try #require(Catalog.dataURL)
    let data = try Data(contentsOf:source)
    var doc = try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    doc.removeValue(forKey:"routes")
    var lessons = try #require(doc["levels"] as? [[String:Any]])
    for i in lessons.indices { lessons[i].removeValue(forKey:"routeId") }
    doc["levels"] = lessons
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".json")
    defer { try? FileManager.default.removeItem(at:url) }
    try JSONSerialization.data(withJSONObject:doc).write(to:url)
    let c = try Catalog.load(from:url)
    #expect(c.routes.isEmpty)
    #expect(Course(c).levels.map(\.id) == c.levels.map(\.id))
    let session = try Planner.plan(["A101"],catalog:c,mode:.practice,seed:327)
    #expect(session.current.levelID=="A101" && session.current.routeID == nil)
    #expect(c.searchConcepts("K024").first?.id == "K024")
}
