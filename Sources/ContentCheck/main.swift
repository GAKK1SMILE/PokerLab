import Foundation
import Content
import Training
import PokerCore
import Storage

func audit(_ catalog: Catalog, _ l: Level, samples: Int) throws -> Int {
    guard catalog.guide(for:l) != nil else { throw LabError("缺少本关讲解") }
    var seen = Set<String>()
    for i in 0..<samples {
        let seed = UInt32(i) &* 2654435761 &+ 911
        do {
            let a = try Generator.make(l,catalog:catalog,seed:seed,transfer:i%2 == 1)
            let b = try Generator.make(l,catalog:catalog,seed:seed,transfer:i%2 == 1,variant:true)
            if l.id == "F203" {
                guard a.scenario == b.scenario, a.showdown != b.showdown, a.solution == b.solution else { throw LabError("未来牌改变了历史判分") }
            } else if a.scenario == b.scenario { throw LabError("变式与原题相同") }
            seen.insert(a.scenario)
            if i < 3 {
                let replay = try Generator.make(l,catalog:catalog,seed:seed,transfer:i%2 == 1)
                guard replay == a else { throw LabError("随机流不可复现") }
            }
            for q in [a,b] {
                var d = Draft(); d.answers = q.solution; d.reason = q.reason; d.frame = q.maximumFrame
                guard d.complete(for:q,requireReason:true), q.result(d).both else { throw LabError("未通过标准解") }
                // Completeness is a form constraint. A wrong reason is
                // still a valid submission, and a missing reason is fine in
                // a free exercise. Missing required data must name its field.
                d.reason = ""
                guard d.complete(for:q,requireReason:false),
                      d.readiness(for:q,requireReason:true).first?.target == .reason else {
                    throw LabError("练习与挑战的依据要求不一致")
                }
                for index in q.fields.indices {
                    var gap = d
                    gap.set(index,[])
                    let status = gap.readiness(for:q,requireReason:false)
                    if q.fields[index].allowsEmpty {
                        guard status.canSubmit else { throw LabError("允许空集时不能提交") }
                    } else if status.first?.target.fieldIndex != index {
                        throw LabError("缺失输入未定位到第 \(index+1) 项")
                    }
                }
                d.reason = q.reasonOptions.first { $0 != q.reason }!
                guard d.complete(for:q,requireReason:true),q.result(d).reason == false else { throw LabError("错误依据的提交或评分有误") }
                d.set(0,["无效答案"])
                guard !q.result(d).correct else { throw LabError("无效答案被接受") }
            }
        } catch { throw LabError("\(l.id) seed \(seed) · \(error.localizedDescription)") }
    }
    var user = Learner()
    for i in 0..<2 {
        let s = try Planner.plan([l.id],catalog:catalog,mode:.challenge,seed:UInt32(2107+i),avoiding:user.seen)
        try user.add(s)
        for q in s.problems {
            var d = Draft(); d.answers = q.solution; d.reason = q.reason; d.frame = q.maximumFrame
            user.sessions[s.id]!.draft = d
            let submission = user.sessions[s.id]!.submissionID
            _ = try user.submit(s.id,expected:submission,catalog:catalog)
            let repeatAttempt = try user.submit(s.id,expected:submission,catalog:catalog)
            if repeatAttempt != nil { throw LabError("重复提交") }
        }
    }
    let data = try Archive(user,catalog:catalog).data()
    let u = try Archive.preview(data,catalog:catalog).learner
    guard u.attempts.count == 10, u.seen.count >= 10, u.challengeScores(l.id).map(\.total) == [3,3],
          Competency(u.at(l.id)).stable else { throw LabError("挑战或恢复失败 \(l.id)") }
    return seen.count
}
do {
    let catalog = try Catalog.load()
    let args = Array(CommandLine.arguments.dropFirst())
    if args.first == "--benchmark" {
        try MainActor.assumeIsolated { try Performance.run(catalog) }
        exit(0)
    }
    let n = args.compactMap { Int($0) }.first ?? 100
    guard n > 0 else { throw LabError("测试次数必须大于零") }
    let target = args.filter { !$0.hasPrefix("--") && Int($0) == nil }
    guard target.allSatisfy({ id in catalog.level(id) != nil || catalog.buildBatches.contains { $0.id == id } }) else {
        throw LabError("找不到指定的批次或关卡")
    }
    var report = ["# 逐关覆盖记录", "", "内容版本 \(catalog.contentVersion)。下表由 ContentCheck 在本地生成。", "",
                  "每关检查 \(n) 个固定种子与对应对照题，验证牌张、有效解、错误输入拒绝、重放与独立两轮挑战。复盘列验证题目复原、记录去重和星级。自动检查不替代逐题教学审阅。", "",
                  "|批次|关卡|题型|讲解|练习|评分|变式|复盘|测试样本 / 不同场景|", "|---|---|---|---|---|---|---|---|---|"]
    var count = 0, failed = 0
    for batch in catalog.buildBatches {
        for id in batch.levelIds {
            guard let l = catalog.level(id) else { throw LabError("未找到 \(id)") }
            let prefix = "|\(batch.id)|\(id) \(l.title)|\(catalog.interactionLegend[l.interaction]!)|"
            if !target.isEmpty && !target.contains(id) && !target.contains(batch.id) {
                report.append(prefix+"—|—|—|—|—|本次未测|")
                continue
            }
            do {
                let unique = try audit(catalog,l,samples:n)
                report.append(prefix+"✓|✓|✓|✓|✓|\(n) / \(unique)|"); count += 1
                print("✓ \(id) \(unique)/\(n)")
            } catch {
                failed += 1; print("✕ \(id) \(error.localizedDescription)")
                report.append(prefix+"待核|待核|待核|待核|待核|\(error.localizedDescription)|")
            }
            fflush(stdout)
        }
    }
    if args.contains("--report") {
        try (report.joined(separator:"\n")+"\n").write(toFile:"docs/coverage.md",atomically:true,encoding:.utf8)
    }
    print("内容检查 · 通过 \(count) 关 · 失败 \(failed) 关")
    if failed > 0 { exit(1) }
} catch { print(error.localizedDescription); exit(1) }
