import SwiftUI
import PokerCore
import Training

struct LedgerEditor: View {
    @Binding var h: HandHistory
    @State private var editStacks = false
    @State private var amount = ""
    var actions: [HandAction] { h.actions ?? [] }
    var body: some View {
        let audit = h.audit
        VStack(alignment:.leading,spacing:14) {
            Fold("六人桌 · 0.5/1 · 编辑各位置起始筹码",open:$editStacks) {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3)) {
                    ForEach(ActionLedger.seats,id:\.self) { seat in
                        HStack {
                            Text(seat).type(13,mono:true)
                            TextField("100",text:Binding(get:{ h.startingBB?[seat] ?? "100" },set:{ value in
                                var stacks = h.startingBB ?? [:]; stacks[seat] = value; h.startingBB = stacks
                            })).lineBox(82).accessibilityLabel(seat+" 起始筹码")
                        }
                    }
                }
            }
            ForEach(Array(actions.enumerated()),id:\.element.id) { i,a in
                HStack(spacing:12) {
                    Caption(String(i+1))
                    Text(Cards.street(a.street)+"　"+a.position).type(13,.medium,mono:true)
                    Menu(a.kind.rawValue) {
                        ForEach(HandAction.Kind.allCases,id:\.self) { kind in
                            Button(kind.rawValue) { h.actions?[i].kind = kind }
                        }
                    }.fixedSize()
                    if a.kind.usesAmount {
                        TextField("未知",text:Binding(get:{a.amount},set:{ value in
                            if actions.indices.contains(i) { h.actions?[i].amount = value }
                        })).lineBox(85).accessibilityLabel("第 \(i+1) 步本街投入总额")
                    }
                    Spacer()
                    if audit.states.indices.contains(i+1) { Caption("池 "+bb(audit.states[i+1].pot)) }
                    else { Caption("待核对") }
                }
            }
            if !actions.isEmpty {
                Button("撤回最后一步") { _ = h.actions?.popLast() }.block(.muted,small:true)
            }
            if let issue = audit.issue { Text(issue).type(14,.medium).lineSpacing(4) }
            else if let state = audit.last {
                VStack(alignment:.leading,spacing:10) {
                    if let who = state.next {
                        LineItem(Cards.street(state.street)+" · 轮到 "+who,"底池 "+bb(state.pot)+"　待跟 "+bb(state.cost))
                        if state.canRaise {
                            HStack {
                                TextField("本街总额，未知可留空",text:$amount).lineBox(205)
                                Caption(state.maxRaiseTo >= state.minRaiseTo ? "最小 \(bb(state.minRaiseTo))，最大 \(bb(state.maxRaiseTo))" : "只能不足额全下")
                            }
                        }
                        Flow {
                            ForEach(state.available+[.unknown],id:\.self) { kind in
                                Button(kind.rawValue) {
                                    h.actions?.append(HandAction(who,kind,kind.usesAmount ? amount : "",street:state.street))
                                    amount = ""
                                }.block(kind == .unknown ? .muted : .edge,small:true)
                            }
                        }
                    } else {
                        LineItem("下注已结束","底池 "+bb(state.pot))
                        let returned = state.refunds.reduce(0,+)
                        if returned > 0 { Caption("已退回未匹配的 "+bb(returned)) }
                    }
                }.padding(13).background(Color.wash)
            }
            Text("在自己的决策点停下即可保存。加到为本街累计额。未知金额和动作原样保存，补齐前暂停推算。").captionPL().lineSpacing(4)
        }
    }
}

struct HandPlayback: View {
    let hand: HandHistory
    let reveal: Bool
    @State private var index = 0
    @State private var guessPot = ""
    @State private var guessCost = ""
    @State private var evaluated = false
    var body: some View {
        let audit = hand.audit
        let actions = hand.actions ?? []
        let n = min(index,max(0,audit.states.count-1))
        let state = audit.states.indices.contains(n) ? audit.states[n] : nil
        let board = (try? Cards.parse(hand.board)) ?? []
        VStack(alignment:.leading,spacing:12) {
            if let state {
                let visible = Array(board.prefix(reveal ? board.count : state.street))
                if !visible.isEmpty { CardRow(visible,54,slots:5) }
                ReplayProgress(total:audit.states.count,index:n)
                Flow(spacing:15) {
                    Button("← 前一步") { set(n-1) }.block(.edge,small:true).disabled(n == 0)
                    Caption("\(n) / \(actions.count)  ·  "+Cards.street(state.street))
                    Button("后一步 →") { set(n+1) }.block(.edge,small:true).disabled(n+1 >= audit.states.count)
                    Button("跳到录入处") { set(audit.states.count-1) }.block(.link,small:true)
                }
                if n > 0 {
                    Text(actions.prefix(n).map(\.text).joined(separator:"\n")).type(14).lineSpacing(4).textSelection(.enabled)
                } else { Caption("六人桌 0.5/1 BB，已扣双盲，无前注、无抽水。") }
                if let player = state.next {
                    Subhead("轮到 "+player)
                    Flow {
                        HStack { Text("底池").type(14); TextField("BB",text:$guessPot).lineBox(85).accessibilityLabel("估计底池") }
                        HStack { Text("待跟").type(14); TextField("BB",text:$guessCost).lineBox(85).accessibilityLabel("估计待跟额") }
                        Button("核对账本") { evaluated = true }.block(.dark,small:true)
                    }
                }
                if evaluated || reveal || state.finished {
                    VStack(alignment:.leading,spacing:8) {
                        LineItem("当前底池",check(guessPot,state.pot))
                        if !state.finished {
                            LineItem("待跟",check(guessCost,state.cost))
                            Text("可选　"+state.available.map(\.rawValue).joined(separator:" / ")).type(14)
                            if state.closesInvestment,let price = state.quote { LineItem("跟后无新投入的门槛",pct(price.threshold)) }
                        } else if let pots = try? MathModel.sidePots(state.paid,folded:state.folded) {
                            ForEach(pots.pots.indices,id:\.self) { i in
                                let pot = pots.pots[i]
                                LineItem((i == 0 ? "主池" : "边池 \(i)")+" · "+pot.eligible.map { ActionLedger.seats[$0] }.joined(separator:"/"),bb(pot.amount))
                            }
                            if state.refunds.reduce(0,+) > 0 { LineItem("已退回",bb(state.refunds.reduce(0,+))) }
                        }
                    }.entrance(.feedback)
                }
                if n+1 == audit.states.count,let issue = audit.issue { Text(issue).captionPL() }
            } else if let issue = audit.issue { Text(issue).type(14) }
        }
    }
    func set(_ n: Int) { index = n; guessPot = ""; guessCost = ""; evaluated = false }
    func check(_ input: String,_ actual: Double) -> String {
        guard let n = Double(input) else { return bb(actual) }
        return (abs(n-actual) < 0.0051 ? "✓ 正确　" : "核对　")+bb(actual)
    }
}
