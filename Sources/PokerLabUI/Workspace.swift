import SwiftUI
import AppKit
import Combine
import PokerCore
import Content
import Training
import Storage

enum Page: Hashable {
    case lab, gallery, chapter(String), level(String)
    case mix, play(String), report(String), history, record(String), progress, settings, hands, search
    var section: Destination? {
        switch self {
        case .lab: return .table
        case .gallery,.chapter,.level,.play,.mix,.report: return .gallery
        case .history,.record,.progress,.hands: return .review
        default: return nil
        }
    }
    var navigationTitle: String {
        switch self {
        case .play: return "练习"
        case .report: return "本轮复盘"
        case .record: return "复盘详情"
        case .chapter: return "本专题"
        case .level: return "本关讲解"
        case .mix: return "混练"
        case .progress: return "学习进度"
        case .hands: return "个人牌谱"
        case .settings: return "设置"
        case .search: return "搜索"
        default: return section?.label ?? "返回"
        }
    }
    var isReviewHome: Bool { self == .history || self == .hands || self == .progress }
}
enum Panel: Identifiable {
    case term(String), restore, table, history(String?), card(Int), code
    var id: String { String(describing:self) }
}
struct Listing {
    var query = "", area = "", module = "", street = "", difficulty = 0, state = ""
    var favorites = false
    var active: Bool { !query.isEmpty || !area.isEmpty || !module.isEmpty || !street.isEmpty || difficulty != 0 || !state.isEmpty || favorites }
}

struct AnswerJump: Equatable {
    let token: String
    let target: AnswerTarget
    let id = UUID()
}

@MainActor final class Workspace: ObservableObject {
    let catalog: Catalog
    let course: Course
    let store: LocalStore
    let table = TableModel()
    let matrix = MatrixInspection()
    let sixMax: SixMaxModel
    @Published var user: Learner {
        didSet {
            cachedVisible = nil
            cachedStars = nil
            cachedCourseProgress = nil
        }
    }
    // These summaries are only built when their pages need them. A new
    // answer, a restored profile or a changed session invalidates both.
    private var cachedCourseProgress: CourseProgress?
    var courseProgress: CourseProgress {
        if let cachedCourseProgress { return cachedCourseProgress }
        let progress = CourseProgress(user)
        cachedCourseProgress = progress
        return progress
    }
    private var cachedVisible: [Attempt]?
    private var cachedStars: [String:Int]?
    var visibleAttempts:[Attempt] {
        if let cachedVisible { return cachedVisible }
        let value = user.visible
        cachedVisible = value
        return value
    }
    var highestStars:[String:Int] {
        if let cachedStars { return cachedStars }
        var best = [String:Int]()
        for s in user.sessions.values where s.mode == .challenge && s.ended && !s.abandoned {
            best[s.level] = max(best[s.level] ?? 0,Stars(user.records(s)).total)
        }
        cachedStars = best
        return best
    }
    @Published var pages: [Page] = [.gallery]
    @Published var panel: Panel?
    @Published var listing = Listing()
    @Published var globalQuery = ""
    @Published var mixIDs = [String]()
    @Published var preference: Set<String> = []
    @Published var mixCount = 10
    @Published var instant = true
    @Published var error: String?
    @Published var notice: String?
    @Published var busy = false
    @Published var archive: Archive?
    @Published var importTable: TeachingTable?
    @Published var example: Exercise?
    @Published var selectedLab: LabPage = .deal
    @Published var polarToken = 0
    @Published var reviewScope = ""
    @Published var showLabHistory = false
    @Published var historyID = ""
    @Published var historyStreet = ""
    @Published var historyConfidence = ""
    @Published var historyIssue = ""
    @Published var visibleRecords: Set<String>?
    var scrollPositions: [Page:String] = [:]
    @Published var scrollToken = 0
    func scrollToStart() { scrollPositions[page] = nil; scrollToken += 1 }
    @Published var expansionToken = 0
    @Published var answerToken = 0
    @Published private(set) var answerJump: AnswerJump?
    let lessonHover = LessonHover()
    let lessonCommands = PassthroughSubject<LessonCommand,Never>()
    @Published var runoutToken = 0
    @Published var derivationToken = 0
    private var lastUnfinished: String?
    private var generation: Task<Void,Never>?
    private var generationID = UUID()
    private var toastTask: Task<Void,Never>?
    private var saveTask: Task<Void,Never>?
    var page: Page { pages.last ?? .lab }
    var backLabel: String {
        let origin = pages.dropLast().last
        if case .chapter(let id) = origin, let chapter = course.topic(id) {
            return course.area(chapter.areaId)?.title ?? "本专题"
        }
        return origin?.navigationTitle ?? "返回"
    }
    var destination: Destination? {
        switch page {
        case .play(let id),.report(let id):
            guard let s = user.sessions[id] else { return .gallery }
            if s.mode == .ten { return .table }
            if s.mode == .retry || s.mode == .variant {
                return pages.dropLast().last?.section ?? .gallery
            }
            return .gallery
        default: return page.section
        }
    }
    var continuable: [Session] {
        user.sessions.values.filter { $0.isActive && !($0.feedback && $0.hasNextLessonAction) && page != .play($0.id) }
            .sorted { $0.created > $1.created }
    }
    func sessionLabel(_ s:Session) -> String {
        let order = s.problems.count > 1 ? "　\(s.index+1)/\(s.problems.count)" : ""
        return "\(s.current.levelID)　\(s.current.title) · \(s.mode.displayName)"+order
    }
    func navigate(_ target: Destination) {
        if target == .review {
            if !page.isReviewHome { history(root:true) }
            else if page != .history { reviewTab(.history) }
            return
        }
        if target == .table && page == .lab { selectedLab = .deal }
        go(target.page,root:true)
    }
    func reviewTab(_ next: Page) {
        guard next.isReviewHome else { return }
        if page.isReviewHome {
            persist()
            pages[pages.count-1] = next
        } else { go(next) }
    }
    func tenHands() { start(catalog.levels.map(\.id),.ten) }
    var session: Session? { if case .play(let id) = page { return user.sessions[id] }; return nil }
    init(memory: Bool = false, directory: URL? = nil) throws {
        sixMax = SixMaxModel(defaults:memory ? nil : .standard)
        let c = try Catalog.load()
        catalog = c
        course = Course(c)
        Task.detached(priority:.utility) { c.prepareSearch() }
        store = try LocalStore(directory:directory,memory:memory)
        user = try store.load(catalog:c)
        table.onSave = { [weak self] item in
            guard let self else { return }
            self.user.lab.append(item); self.persist()
        }
    }
    func toast(_ text: String) {
        toastTask?.cancel(); notice = text
        toastTask = Task {
            try? await Task.sleep(for:.seconds(2.5))
            if !Task.isCancelled { notice = nil }
        }
    }
    func persist(deferred: Bool = false) {
        saveTask?.cancel()
        if deferred {
            saveTask = Task {
                try? await Task.sleep(for:.milliseconds(200))
                if !Task.isCancelled { doSave() }
            }
        } else { doSave() }
    }
    private func doSave() {
        do { try store.save(user) } catch { self.error = "保存失败，已保留原库。\n\(error.localizedDescription)" }
    }
    func go(_ next: Page, root: Bool = false) {
        answerJump = nil
        if let s = session, s.isActive, !s.feedback { lastUnfinished = s.id }
        persist()
        generation?.cancel(); generationID = UUID(); busy = false
        panel = nil
        // Direct links and sequential steps converge on the same parent
        // topic. Stepping through 144 lessons never builds 144 back pages.
        switch next {
        case .gallery: pages = [.gallery]
        case .chapter(let id):
            guard course.topic(id) != nil else { return }
            pages = [.gallery,next]
        case .level(let id):
            guard let lesson = course.level(id) else { return }
            if !root && [.search,.mix,.lab,.hands,.history,.progress].contains(page) {
                pages.append(next)
            } else { pages = [.gallery,.chapter(lesson.moduleId),next] }
        default:
            if root { pages = [next] }
            else if next != page { pages.append(next) }
        }
        if case .level(let id) = next, example?.levelID != id { example = nil }
    }
    func back() {
        if panel != nil { panel = nil; return }
        answerJump = nil
        persist(); generation?.cancel(); generationID = UUID(); busy = false
        if pages.count > 1 { pages.removeLast() }
        else if page != .gallery { pages = [.gallery] }
    }
    func openArea(_ area: String) {
        let lessons = course.areaLevels(area)
        guard let start = courseProgress.suggestion(in:lessons) ?? lessons.first else { return }
        go(.chapter(start.moduleId))
    }
    func openLesson(_ lesson:Level) {
        if let s = courseProgress.draft(for:lesson.id) { resume(s) }
        else { go(.level(lesson.id),root:true) }
    }
    func resume(_ session:Session) {
        guard session.isActive else { return }
        if session.isCourseSession { go(.level(session.level),root:true) }
        go(.play(session.id))
    }
    func step(from id:String,by offset:Int = 1) {
        if let lesson = course.neighbor(of:id,offset:offset) {
            go(.level(lesson.id),root:true)
        } else { go(.gallery,root:true) }
    }
    func nextLabel(_ id:String) -> String {
        guard let current = course.level(id),let next = course.neighbor(of:id,offset:1) else { return "回到图录" }
        return course.nextLabel(after:current)+"  "+next.id+" →"
    }
    func search() { globalQuery = ""; go(.search) }
    func favorite(_ id: String) {
        if !user.favorites.insert(id).inserted { user.favorites.remove(id) }
        persist()
    }
    func openConcept(_ id: String) {
        recordHelp(id); persist()
        panel = .term(id)
    }
    private func recordHelp(_ id: String) {
        guard let s = session ?? lastUnfinished.flatMap({ user.sessions[$0] }),
              s.isActive, !s.feedback, catalog.level(s.current.levelID)?.conceptIds.contains(id) == true else { return }
        user.sessions[s.id]?.draft.hinted = true
    }
    func history(_ items: [Attempt]? = nil, scope: String = "", root: Bool = false) {
        showLabHistory = false
        visibleRecords = items.map { Set($0.map(\.id)) }; reviewScope = scope
        historyID = ""; historyStreet = ""; historyConfidence = ""; historyIssue = ""
        go(.history,root:root)
    }
    func draft<T>(_ key: WritableKeyPath<Draft,T>, _ value: T) {
        guard let s = session, s.isActive, !s.feedback else { return }
        user.sessions[s.id]?.draft[keyPath:key] = value; persist(deferred:true)
    }
    func answer(_ index: Int, _ input: [String], token:String? = nil) {
        guard let s = session, !s.feedback, s.isActive, !busy,
              token == nil || token == s.submissionID, s.current.fields.indices.contains(index),
              s.draft.frame == s.current.maximumFrame else { return }
        user.sessions[s.id]?.draft.set(index,input)
        persist(deferred:true)
    }
    func toggleAnswer(_ option:String, field index:Int, token:String) {
        guard let s = session, s.submissionID == token, s.current.fields.indices.contains(index) else { return }
        let input = s.draft.input(index)
        let field = s.current.entryField(index)
        let changed = field.toggling(option,in:input)
        if changed != input { answer(index,changed,token:token) }
        else if let count = field.requiredCount, input.count >= count && !input.contains(option) {
            toast("最多选 \(count) 张，请先取消一张。")
        }
    }
    func locateMissing(_ token:String) {
        guard let s = session, s.isActive, !s.feedback, s.submissionID == token,
              let item = s.readiness.first else { return }
        if item.target == .replay { scrollToStart(); return }
        answerJump = AnswerJump(token:token,target:item.target)
    }
    func mark() {
        if let s = session {
            user.sessions[s.id]?.draft.flagged.toggle()
            if s.feedback, let rid = s.recordIDs.last { user.attempts[rid]?.draft.flagged.toggle() }
            persist()
        } else if case .record(let id) = page { user.attempts[id]?.draft.flagged.toggle(); persist() }
        else if page == .lab && selectedLab == .sixMax { saveTableHand() }
        else if page == .lab && selectedLab == .deal { table.mark(); toast("牌局已存入个人记录") }
        else if case .level(let id) = page { favorite(id) }
    }
    func submit(_ token: String, skip: Bool = false) {
        guard let s = session, s.isActive, s.submissionID == token, !s.feedback, !busy else { return }
        if !skip && !s.readiness.canSubmit { locateMissing(token); return }
        answerJump = nil
        if s.mode == .challenge && s.draft.hinted, let level = catalog.level(s.current.levelID) {
            let c = catalog, used = user.seen, question = s.current
            generate {
                try Planner.unique(level,catalog:c,seed:question.seed ^ 0x59cc861a,transfer:question.transfer,avoiding:used)
            } done: { [weak self] q in self?.commitAnswer(s.id,token,skip:skip,replacement:q) }
        } else { commitAnswer(s.id,token,skip:skip) }
    }
    private func commitAnswer(_ id: String,_ token: String,skip: Bool,replacement: Exercise? = nil) {
        guard let s = session, s.id == id, s.submissionID == token else { return }
        do {
            guard try user.submit(s.id,expected:token,catalog:catalog,skip:skip,replacement:replacement) != nil else { return }
            persist()
            if user.sessions[s.id]?.ended == true {
                if (s.mode == .practice || s.mode == .quick) && skip { start([s.level],s.mode,fresh:true) }
                else { pages[pages.count-1] = .report(s.id) }
            }
        } catch { self.error = error.localizedDescription }
    }
    func next(_ sid: String, repeatLevel:Bool = false) {
        guard let s = user.sessions[sid], s.feedback else { return }
        user.sessions[sid]?.advance(); persist()
        if user.sessions[sid]?.ended == true {
            if !repeatLevel && s.hasNextLessonAction { step(from:s.level) }
            else if [.practice,.variant,.retry,.quick].contains(s.mode) { start([s.level],s.mode == .quick ? .quick : .practice,fresh:true) }
            else { pages[pages.count-1] = .report(sid) }
        }
    }
    func end(_ s: Session, abandon: Bool = false) {
        user.sessions[s.id]?.abandoned = abandon
        user.sessions[s.id]?.ended = true
        persist()
        if abandon || s.recordIDs.isEmpty { back() }
        else { pages[pages.count-1] = .report(s.id) }
    }
    func start(_ ids: [String], _ mode: Mode, fresh: Bool = false) {
        guard !ids.isEmpty else { return }
        if !fresh && ([Mode.practice,.challenge,.quick].contains(mode)), let s = user.active(ids[0],mode:mode) {
            if s.feedback && s.hasNextLessonAction { user.sessions[s.id]?.advance(); persist() }
            else { go(.play(s.id)); return }
        }
        let prior = user.seen, c = catalog, count = mode == .mix ? mixCount : 1, now = instant
        let list = mode == .ten ? c.levels.map(\.id) : ids
        generate {
            try Planner.plan(list,catalog:c,mode:mode,count:count,immediate:now,avoiding:prior)
        } done: { [weak self] s in
            guard let self else { return }
            if fresh && ([Mode.practice,.challenge,.quick].contains(mode)), let old = self.user.active(s.level,mode:mode) {
                if old.feedback && old.hasNextLessonAction { self.user.sessions[old.id]?.advance() }
                else { self.user.sessions[old.id]?.abandoned = true }
            }
            self.present(s)
        }
    }
    func replay(_ q: Exercise, variant: Bool) {
        guard let l = catalog.level(q.levelID) else { return }
        let c = catalog
        generate {
            var question = q
            if variant {
                if let id = q.routeID {
                    guard let route = c.route(id) else { throw LabError("原综合练习只支持按原题重做") }
                    question = try Generator.capstone(route,catalog:c,seed:q.seed,variant:!q.variant)
                } else {
                    question = try Generator.make(l,catalog:c,seed:q.seed,transfer:q.transfer,variant:!q.variant)
                }
            }
            return Session([question],mode:variant ? .variant : .retry,seed:q.seed,immediate:q.routeID == nil)
        } done: { [weak self] s in self?.present(s) }
    }
    func loadExample(_ l: Level, variant: Bool = false) {
        let c = catalog
        let previous = example, seen = user.seen
        generate {
            if variant, let existing = previous, existing.levelID == l.id {
                return try Generator.make(l,catalog:c,seed:existing.seed,variant:true)
            }
            return try Planner.unique(l,catalog:c,seed:.random(in:.min ... .max),transfer:false,avoiding:seen)
        } done: { [weak self] q in
            guard let self else { return }
            self.example = q
            self.user.exampleKeys = (self.user.exampleKeys ?? []).union(q.exposure)
            self.persist()
        }
    }
    func resetExample(_ l: Level,_ seed: UInt32) {
        let c = catalog
        generate { try Generator.make(l,catalog:c,seed:seed) } done: { [weak self] in self?.example = $0 }
    }
    private func present(_ s: Session) {
        user.sessions[s.id] = s
        if case .play(let old) = page, user.sessions[old]?.isActive == false {
            pages[pages.count-1] = .play(s.id); persist()
        } else { go(.play(s.id)) }
    }
    private func generate<T: Sendable>(_ work: @Sendable @escaping () throws -> T, done: @escaping (T)->Void) {
        generation?.cancel(); let tag = UUID(); generationID = tag; busy = true
        generation = Task {
            let task = Task.detached(priority:.userInitiated,operation:work)
            do {
                let value = try await withTaskCancellationHandler(operation:{ try await task.value },onCancel:{ task.cancel() })
                guard !Task.isCancelled, generationID == tag else { return }
                busy = false; done(value)
            } catch {
                guard !Task.isCancelled, generationID == tag else { return }
                busy = false; self.error = error.localizedDescription
            }
        }
    }
}
