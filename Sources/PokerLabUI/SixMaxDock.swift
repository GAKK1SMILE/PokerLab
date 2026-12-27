import SwiftUI
import PokerCore
import Training

/// Keep actions visible even when there is very little vertical space.
struct SixMaxDock: View {
    @ObservedObject var model: SixMaxModel
    @EnvironmentObject private var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var showLog = false
    let width: CGFloat, windowHeight: CGFloat
    static func height(_ zoom: CGFloat) -> CGFloat { 54 + 50 * zoom }
    var compact: Bool { width < 690 + 260 * zoom }

    var body: some View {
        VStack(spacing:0) {
            Hairline()
            if let game = model.shown {
                VStack(spacing:9) {
                    statusRow(game)
                    controls(game).frame(minHeight:40*zoom)
                }.frame(maxHeight:.infinity)
            }
        }.frame(width:width,height:Self.height(zoom))
            .sheet(item:$model.reportRequest) { request in
                SixMaxReportView(analysis:request.model,initial:request.index,revisit:jump,
                                 width:min(916,width),height:min(696,max(518,windowHeight-88)))
            }
            .alert("全下跟注 " + SixMaxSession.amount(model.decision?.cost ?? 0) + " BB？",isPresented:$model.confirmingCall) {
                Button("取消",role:.cancel) {}
                Button("确认跟注") { model.callAllIn() }
            } message: { Text("这次跟注将投入你剩余的全部筹码。") }
    }

    func statusRow(_ game:SixMaxSession) -> some View {
        HStack(spacing:15) {
            Text(status(game)).type(15,.semibold)
            if game.hand.result == nil, let name = category(game.hand) {
                Text(name).type(13,.medium).foregroundStyle(Color.quiet)
            }
            Spacer(minLength:0)
            if let live = model.liveReview, live.report != nil {
                SixMaxLiveFeedback(analysis:live,open:model.openReport)
            } else if let analysis = model.analysis, model.replayStep == nil {
                SixMaxTakeaway(analysis:analysis,open:model.openReport)
            } else if let analysis = model.analysis, let i = analysis.report?.decisions.firstIndex(where:{ $0.id == game.hand.actions.count && $0.spot.street == game.hand.street }) {
                Button("本步点评 ↗") { model.openReport(i) }.block(.link,small:true)
            }
            if compact {
                Button("第 \(game.number) 手 · 行动记录 ↗") { showLog.toggle() }
                    .block(.link,small:true)
                    .popover(isPresented:$showLog) {
                        SixMaxLog(game:game).padding(20).frame(width:360,height:430)
                    }
            } else if let turn = model.decision, !model.paused, (model.liveReview?.report == nil || width > 1050*zoom) {
                if let kind = turn.available.first(where:\.usesAmount) {
                    Caption(kind.rawValue + " " + SixMaxSession.amount(turn.minRaiseTo) + " – " + SixMaxSession.amount(turn.maxRaiseTo) + " BB")
                } else if turn.maxRaiseTo > turn.high {
                    if turn.available.contains(.allIn) { Caption("筹码不足完整加注，只能全下加注") }
                    else if turn.stacks.indices.contains(where:{ $0 != turn.seat && turn.stacks[$0] > 0 && !turn.folded.contains($0) }) {
                        Caption("不足额加注，未重开加注权")
                    } else { Caption("其余对手已全下") }
                }
            }
        }.frame(height:23*zoom)
    }

    private var jump: ((SixMaxSpot) -> Void)? {
        if model.analysis == nil { return nil }
        return model.revisit
    }

    func category(_ hand:SixMaxHand) -> String? {
        guard hand.street > 0, !hand.folded.contains(hand.hero), let cards = hand.visibleHands[hand.hero],
              let score = try? Rank.evaluate(cards+hand.board) else { return nil }
        return Cards.categories[score/1_000_000]
    }

    func status(_ game:SixMaxSession) -> String {
        let hand = game.hand
        if let i = model.replayStep {
            let action: String
            if i == 0 { action = "小盲 0.5 BB　大盲 1 BB" }
            else if hand.result != nil { action = "本手 " + signed(Double(game.delta)/100) }
            else if hand.actions.last?.street != hand.street { action = Cards.street(hand.street) }
            else { action = hand.actions.last?.text ?? "" }
            return "回看 \(i) / \(model.lastStep)　" + action
        }
        if let failure = model.failure { return failure }
        if model.paused { return "牌局已暂停" }
        if let result = hand.result {
            let outcome = hand.folded.contains(hand.hero) ? "已弃牌" :
                result.awards[hand.hero] == 0 ? "对手胜出" :
                result.pots.count > 1 ? "分池结算" :
                result.winners.contains { $0.contains(hand.hero) && $0.count > 1 } ? "平分底池" : "你赢了"
            return outcome + "　本手 " + signed(Double(game.delta)/100)
        }
        if model.skipping { return "正在快进…" }
        if let turn = hand.turn {
            if turn.seat == hand.hero { return "轮到你　" + (turn.cost == 0 ? "可过牌" : "待跟 " + SixMaxSession.amount(turn.cost) + " BB") }
            return "轮到 " + ActionLedger.seats[turn.seat] + " 行动"
        }
        return "即将进入" + Cards.street(hand.street == 0 ? 3 : hand.street+1) + "…"
    }

    @ViewBuilder func controls(_ game:SixMaxSession) -> some View {
        if let index = model.replayStep {
            HStack(spacing:18) {
                Button("← 上一步") { model.review(index-1) }.block(.edge,small:compact).disabled(index == 0)
                Slider(value:Binding(get:{ Double(index) },set:{ model.review(Int($0.rounded())) }),
                       in:0...Double(max(1,model.lastStep))).accessibilityLabel("本手回放进度")
                Button("下一步 →") { model.review(index+1) }.block(.edge,small:compact).disabled(index == model.lastStep)
                Button("退出回看") { model.review(nil) }.block(.dark,small:compact)
            }
        } else if model.failure != nil || model.paused {
            HStack {
                if model.failure != nil {
                    Button("重新开桌") { model.confirmingRestart = true }.block(.dark)
                } else {
                    Button("继续牌局") { model.togglePause() }.block(.dark)
                }
                Spacer()
            }
        } else if game.hand.result != nil {
            HStack(spacing:22) {
                BarAction("逐步点评","text.magnifyingglass") { model.openReport() }
                if model.lastStep > 0 {
                    BarAction("回看本手","gobackward") { model.review(0) }
                }
                let saved = app.user.hands[game.id] != nil
                Button(saved ? "查看个人牌谱 ↗" : "存入牌谱") {
                    if saved { app.go(.hands) }
                    else { app.saveTableHand() }
                }.block(.edge,small:compact)
                if !compact {
                    if game.hand.stacks[game.hand.hero] < 100 { Caption("下一手补至 100 BB") }
                    else { Caption("下一手 " + ActionLedger.seats[(game.hand.hero+5)%6]) }
                }
                Spacer()
                Button("下一手  →") { model.next() }.block(.dark,small:compact)
            }.entrance(.feedback)
        } else if let turn = model.decision {
            SixMaxDecision(turn:turn,compact:compact,model:model)
                .id("\(game.id)-\(game.hand.events.count)-\(game.hand.street)")
        } else {
            HStack {
                Caption(game.hand.folded.contains(game.hand.hero) ? "你已弃牌，正在旁观本手" :
                        model.canSkip ? "无需再行动，等待结算" : game.hand.needsDeal ? "本轮下注结束" : "电脑行动中")
                Spacer()
                if model.canSkip && !model.skipping {
                    BarAction("快进到结果","forward.end") { model.skip() }
                }
            }
        }
    }
}

private struct SixMaxDecision: View {
    let turn: SixMaxTurn
    let compact: Bool
    @ObservedObject var model: SixMaxModel
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var input: String
    @State private var confirmShove = false

    init(turn:SixMaxTurn,compact:Bool,model:SixMaxModel) {
        self.turn = turn
        self.compact = compact
        self.model = model
        let sizing = SixMaxSizing(turn:turn)
        _input = State(initialValue:SixMaxSession.amount(sizing.presets.dropFirst().first?.1 ?? turn.minRaiseTo))
    }

    var sizing: SixMaxSizing { SixMaxSizing(turn:turn) }
    var amount: Int? { sizing.parse(input) }
    var callingAll: Bool { turn.cost == turn.stacks[turn.seat] }
    var matchLabel: String {
        if turn.cost == 0 { return "过牌" }
        return (callingAll ? "全下跟注 " : "跟注 ") + SixMaxSession.amount(turn.cost) + " BB"
    }

    var body: some View {
        HStack(spacing:compact ? 11 : 16) {
            if turn.available.contains(.fold) {
                Button("弃牌") { model.play(.init(.fold)) }.block(.edge,small:compact)
            }
            Spacer(minLength:compact ? 24 : 48)
            Button(matchLabel) { model.match() }.block(.edge,small:compact)
            if let kind = turn.available.first(where:\.usesAmount) {
                Rectangle().fill(Color.rule).frame(width:1,height:22)
                if !compact && zoom <= 1.1 {
                    ForEach(sizing.presets,id:\.0) { name,total in
                        Button(name) { input = SixMaxSession.amount(total) }
                            .block(total == amount ? .active : .muted,small:true)
                            .help(kind.rawValue + " " + SixMaxSession.amount(total) + " BB")
                    }
                } else {
                    Menu("尺度") {
                        ForEach(sizing.presets,id:\.0) { name,total in
                            Button(name + " · " + SixMaxSession.amount(total) + " BB") { input = SixMaxSession.amount(total) }
                        }
                    }.menuStyle(.borderlessButton).fixedSize()
                }
                if turn.minRaiseTo < turn.maxRaiseTo {
                    // A stepped NSSlider creates a tick view for every chip.
                    // Round a continuous, quadratic slider in the binding instead.
                    Slider(value:Binding(get:{ sizing.progress(amount) },
                                         set:{ input = SixMaxSession.amount(sizing.total($0)) }))
                        .frame(minWidth:65,maxWidth:compact ? 106 : 170)
                        .accessibilityLabel("本街累计下注").accessibilityValue(input + " BB")
                }
                TextField("BB",text:$input)
                    .multilineTextAlignment(.trailing).lineBox(compact ? 86 : 100)
                    .overlay(RoundedRectangle(cornerRadius:3).stroke(amount == nil ? Color.pip : .clear))
                    .accessibilityLabel("本街累计下注，单位 BB")
                    .help("本街累计投入，范围 \(SixMaxSession.amount(turn.minRaiseTo)) 至 \(SixMaxSession.amount(turn.maxRaiseTo)) BB，最多两位小数")
                Button(amount == turn.maxRaiseTo ? "全下" : kind.rawValue + (amount.map { " " + SixMaxSession.amount($0) + " BB" } ?? "…")) {
                    guard let amount else { return }
                    if amount == turn.maxRaiseTo { confirmShove = true }
                    else { model.play(.init(kind,to:amount)) }
                }.block(.dark,small:compact).disabled(amount == nil)
            }
            if turn.available.contains(.allIn) && !callingAll && amount != turn.maxRaiseTo {
                Button("全下") { confirmShove = true }.block(.edge,small:compact)
            }
        }.fixedSize(horizontal:false,vertical:true)
            .alert("全下 " + SixMaxSession.amount(turn.stacks[turn.seat]) + " BB？",isPresented:$confirmShove) {
                Button("取消",role:.cancel) {}
                Button("确认全下") { model.play(.init(.allIn)) }
            } message: { Text("本街累计将投入 " + SixMaxSession.amount(turn.maxRaiseTo) + " BB。") }
    }
}

struct SixMaxSizing {
    let turn: SixMaxTurn
    var presets: [(String,Int)] {
        let open = turn.street == 0 && turn.high == 100
        let amounts: [(String,Int)]
        if open { amounts = [("2.5 BB",250),("3 BB",300),("4 BB",400)] }
        else {
            amounts = [("1/3 池",1.0/3),("半池",0.5),("3/4 池",0.75),("满池",1.0)].map { label,fraction in
                (label, turn.high + Int((Double(turn.pot+turn.cost)*fraction).rounded()))
            }
        }
        return [("最小",turn.minRaiseTo)] + amounts.filter { $0.1 > turn.minRaiseTo && $0.1 < turn.maxRaiseTo }
    }

    func progress(_ value: Int?) -> Double {
        sqrt(Double((value ?? turn.minRaiseTo)-turn.minRaiseTo)/Double(max(1,turn.maxRaiseTo-turn.minRaiseTo)))
    }

    func total(_ progress: Double) -> Int {
        if progress <= 0 { return turn.minRaiseTo }
        if progress >= 1 { return turn.maxRaiseTo }
        let units = progress * progress * Double(turn.maxRaiseTo-turn.minRaiseTo)
        return min(turn.maxRaiseTo,turn.minRaiseTo + Int((units / 25).rounded()) * 25)
    }

    func parse(_ text: String) -> Int? {
        let clean = text.folding(options:.widthInsensitive,locale:nil).trimmingCharacters(in:.whitespaces)
        let parts = clean.split(separator:".",omittingEmptySubsequences:false)
        guard parts.count == 1 || parts.count == 2, let first = parts.first,
              !first.isEmpty, first.count <= 6, first.allSatisfy(\.isNumber),
              let whole = Int(first) else { return nil }
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= 2, fraction.allSatisfy(\.isNumber),
              let cents = Int((fraction+"00").prefix(2)) else { return nil }
        let total = whole*100+cents
        guard total >= turn.minRaiseTo && total <= turn.maxRaiseTo else { return nil }
        return total
    }
}
