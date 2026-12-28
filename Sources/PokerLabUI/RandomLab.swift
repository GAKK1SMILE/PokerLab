import SwiftUI
import PokerCore
import Content
import Training

enum LabPage: String, CaseIterable {
    case deal = "发牌与攻防", sixMax = "六人桌", matrix = "起手牌矩阵"
}

struct RandomLab: View {
    @EnvironmentObject var app: Workspace
    @EnvironmentObject var table: TableModel
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat, height: CGFloat
    var body: some View {
        VStack(alignment:.leading,spacing:app.selectedLab == .sixMax ? 12 : 22) {
            VStack(alignment:.leading,spacing:12) {
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:24) { tabs; Spacer(minLength:8); controls }
                    VStack(alignment:.leading,spacing:8) { tabs; controls }
                }
                Hairline()
            }
            switch app.selectedLab {
            case .sixMax: SixMaxTable(model:app.sixMax,width:width,height:height)
            case .matrix: MatrixView(width:width)
            case .deal:
                Rail(width,portion:0.43,pinTable:true) {
                    DealView(available:width < 890*zoom ? width : width*0.57-30)
                } side: { AnalysisView() }
                PolarView(width:width).id(ScrollTarget.polar.rawValue)
                if let result = table.odds, !table.concealed, [3,4].contains(table.deal.board.count) {
                    RunoutGrid(odds:result,width:width,street:table.deal.board.count,table:table).equatable().id(ScrollTarget.runouts.rawValue)
                }
            }
        }
    }
    var tabs: some View {
        HStack(spacing:26) {
            ForEach(LabPage.allCases,id:\.self) { page in
                TextTab(page.rawValue,active:app.selectedLab == page) {
                    app.selectedLab = page
                    app.scrollToStart()
                }
            }
        }.fixedSize()
    }
    @ViewBuilder var controls: some View {
        if app.selectedLab == .sixMax { SixMaxControls(model:app.sixMax) }
        else {
            HStack(spacing:24) {
                BarAction("自选混练","shuffle") { app.go(.mix) }
                BarAction("连续十手","square.stack.3d.up") { app.tenHands() }
            }.fixedSize()
        }
    }
}

struct DealView: View {
    @EnvironmentObject var table: TableModel
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.zoom") private var zoom = 1.0
    var available: CGFloat
    var deal: Deal { table.deal }
    var w: CGFloat { min(104,(available-4)/5.42) }
    var edited: Bool { table.pot != fmt(deal.pot,5) || table.bet != fmt(deal.bet,5) }
    var body: some View {
        VStack(alignment:.leading,spacing:22) {
            ViewThatFits(in:.horizontal) {
                HStack(spacing:12) { stages; Spacer(minLength:4); deckControls }
                VStack(alignment:.leading,spacing:12) { stages; deckControls }
            }
            VStack(spacing:26) {
                CardRow(deal.board,w,slots:5) { app.panel = .card($0) }
                HStack(spacing:24) {
                    CardRow(deal.hero,w*0.79) { app.panel = .card($0) }
                        .accessibilityElement(children:.contain).accessibilityLabel("你的手牌")
                    Spacer(minLength:0)
                    HStack(spacing:22) {
                        amount("下注前底池",$table.pot)
                        amount(deal.board.count == 5 ? "对手下注 · 待跟" : "对手全下 · 待跟",$table.bet)
                    }.frame(maxWidth:318*zoom)
                }.frame(width:w*5.42)
            }.padding(.top,5).frame(maxWidth:.infinity)
            if edited {
                HStack(spacing:15) {
                    Button("应用金额") { table.amounts() }.block(.dark,small:true)
                    Button("还原") { table.pot = fmt(deal.pot,5); table.bet = fmt(deal.bet,5); table.failure = nil }.block(.link,small:true)
                    Caption("回车应用，牌面与样本保持不变")
                }.entrance(.feedback)
            }
            if let message = table.failure { Text(message).type(14,.medium).lineSpacing(4) }
            ViewThatFits(in:.horizontal) {
                HStack(spacing:18) { shuffleActions; Spacer(minLength:2); dealMenu }
                VStack(alignment:.leading,spacing:8) { shuffleActions; dealMenu }
            }
            Hairline()
            VStack(alignment:.leading,spacing:14) {
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:18) { Subhead("对手模型"); Spacer(minLength:4); modelControls }
                    VStack(alignment:.leading,spacing:10) { Subhead("对手模型"); modelControls }
                }
                opponent
            }
            Text("单挑 · 无抽水 · \(deal.board.count == 5 ? "河牌只比较跟弃" : "跟注即全下，之后不再投入")。点牌面可换牌，切换街道会重设决策点。")
                .captionPL().lineSpacing(4).fixedSize(horizontal:false,vertical:true)
        }
    }
    var stages: some View {
        HStack(spacing:4) {
            ForEach(Cards.stages,id:\.self) { n in
                let current = n == deal.board.count
                Button { if !current { table.shift(.stage(n)) } } label: {
                    Text(Cards.street(n)).type(14,current ? .medium : .regular)
                        .foregroundStyle(current ? Color.ink : Color.quiet)
                        .padding(.vertical,7).padding(.horizontal,10)
                        .background(current ? Color.soft : Color.clear,in:RoundedRectangle(cornerRadius:3))
                        .contentShape(Rectangle())
                }.responsive(.link).accessibilityAddTraits(current ? .isSelected : [])
            }
        }.fixedSize().padding(.leading,-4)
    }
    var deckControls: some View {
        HStack(spacing:14) {
            Menu {
                Picker("换整局时的街道",selection:$table.lock) {
                    Text("随机街道").tag(-1)
                    ForEach(Cards.stages,id:\.self) { Text("固定"+Cards.street($0)).tag($0) }
                }.pickerStyle(.inline)
            } label: {
                HStack(spacing:6) {
                    Text(table.lock < 0 ? "随机街道" : "固定"+Cards.street(table.lock)).type(13)
                    Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))
                }.foregroundStyle(Color.quiet)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("选择换整局时的发牌街道")
            .onChange(of:table.lock) { _,n in if n >= 0 && n != deal.board.count { table.shift(.stage(n)) } }
            Tool("arrow.uturn.backward","撤回") { table.undo() }.disabled(table.previous.isEmpty)
            Button { table.newDeal() } label: {
                HStack(spacing:15) { Text("换整局"); Text("N").opacity(0.65).fontDesign(.monospaced) }
            }.block(.dark)
        }.fixedSize()
    }
    var shuffleActions: some View {
        Flow(spacing:17,line:5) {
            Button("只换手牌") { table.shift(.hero) }.block(.link,small:true)
            Button(deal.board.isEmpty ? "发翻牌" : "重发公共牌") { table.shift(.board) }.block(.link,small:true)
            Button(deal.board.count == 5 ? "只换河牌" : "发至河牌") { table.shift(.river) }.block(.link,small:true)
            Button("只换金额") { table.shift(.prices) }.block(.link,small:true)
        }
    }
    var dealMenu: some View {
        HStack(spacing:13) {
            Tool("flag","标记这手牌  M") { app.mark() }
            Menu {
                Button("复制牌局码") { table.copy(); app.toast("已复制，可用牌局码恢复") }
                Button("复现牌局…") { app.panel = .code }
                Button("查看随机牌局") { app.history(scope:.lab) }
            } label: {
                Image(systemName:"ellipsis.circle").font(.system(size:17)).frame(width:28,height:30)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("牌局").help("复制、复现或查看记录")
        }.fixedSize()
    }
    func amount(_ title:String,_ binding:Binding<String>) -> some View {
        VStack(alignment:.leading,spacing:9) {
            Text(title).type(13).foregroundStyle(Color.quiet).lineLimit(1).minimumScaleFactor(0.82)
            HStack(alignment:.center,spacing:5) {
                TextField("金额",text:binding)
                    .accessibilityLabel(title).textFieldStyle(.plain)
                    .type(binding.wrappedValue.count > 6 ? 16 : 23,.medium,mono:true)
                    .fixedSize(horizontal:false,vertical:true)
                    .onSubmit { table.amounts() }.frame(height:35*zoom)
                    .help("以 BB 输入，回车应用")
                Text("BB").captionPL(true)
            }
            Rectangle().fill(Color.quiet.opacity(0.53)).frame(height:0.75)
        }.frameLeft()
    }
    var modelControls: some View {
        HStack(spacing:19) {
            ForEach(Opponent.allCases,id:\.self) { mode in
                TextTab(mode.rawValue,active:mode == deal.mode) {
                    if mode != deal.mode { table.shift(.opponent(mode)) }
                }
            }
            if deal.mode != .any {
                Tool("arrow.clockwise","重抽对手") { table.shift(.opponent(deal.mode)) }
            }
        }.fixedSize()
    }
    @ViewBuilder var opponent: some View {
        switch deal.mode {
        case .any:
            Text("\(deal.legalCount.formatted()) 个合法组合等可能，下注额不改变对手范围。").type(14).foregroundStyle(Color.quiet).lineSpacing(4)
        case .known:
            HStack(spacing:16) { CardRow(deal.known,40) { app.panel = .card($0) }; Caption("明牌已排除，按剩余牌计算。") }
        case .range:
            let legal = deal.legal
            Caption("\(legal.count) / \(deal.base?.count ?? 0) 组可用  ·  已剔除冲突牌")
            Flow(spacing:12) { ForEach(legal,id:\.key) { c in Text(c.text+(c.weight == 1 ? "" : " ×"+fmt(c.weight))).type(13,mono:true) } }
        }
    }
}

struct AnalysisView: View {
    @EnvironmentObject var table: TableModel
    @EnvironmentObject var app: Workspace
    var deal: Deal { table.deal }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:19) {
                ForEach([false,true],id:\.self) { isQuiz in
                    TextTab(isQuiz ? "先答后看" : "即时分析",active:table.quiz == isQuiz) {
                        if table.quiz != isQuiz { table.quiz = isQuiz; table.reveal = false; table.answer = nil; table.showdown = nil }
                    }
                }
                Spacer()
                if let odds = table.odds {
                    Text("\(odds.exact ? "精确枚举" : "随机模拟")  \(odds.trials.formatted())").captionPL(true).multilineTextAlignment(.trailing)
                }
            }
            if table.concealed { quiz }
            else if let odds = table.odds { analysis(odds) }
            else if table.failure == nil { HStack { ProgressView().controlSize(.small); Text("正在比较所有相容对局…").captionPL() }.padding(.top,38) }
        }
    }
    var quiz: some View {
        VStack(alignment:.leading,spacing:24) {
            Heading("这个价格，你会跟吗？")
            Text("先估计能分到多少底池，再选行动。平局按半份计入权益。").reading()
            HStack { Text("估计权益").type(15); TextField("选填",text:$table.estimate).lineBox(96); Text("%") }
            if let issue = table.decisionIssue {
                Label(issue,systemImage:"exclamationmark.circle").type(14,.medium).fixedSize(horizontal:false,vertical:true)
            }
            if table.odds == nil {
                if let message = table.failure { Text(message).type(14) }
                else { HStack { ProgressView().controlSize(.small); Caption("正在计算，完成后即可作答") } }
            }
            Flow(spacing:12) {
                Button("1　弃牌") { table.decide(.fold) }.block()
                Button("2　跟注 \(bb(deal.bet))") { table.decide(.call) }.block(.dark)
                Button("看计算") { table.decide(nil) }.block(.muted)
            }.disabled(table.odds == nil || table.decisionIssue != nil)
            Caption("本次选择会保存在个人记录中。平价接受两种行动，模拟区间跨零时不判对错。")
        }.padding(.top,32)
    }
    @ViewBuilder func analysis(_ odds: Odds) -> some View {
        let p = odds.price(pot:deal.pot,bet:deal.bet)
        if table.quiz, let a = table.answer {
            let verdict = p.accepts(a).map { $0 ? "判断正确" : "再看一次价格" } ?? "本题不判对错"
            Text("选了\(a.rawValue) · \(verdict)" + (table.estimateValue.map { " · 估计相差 \(fmt(abs($0-odds.equity*100))) 个百分点" } ?? "")).type(14,.medium)
        }
        VStack(alignment:.leading,spacing:10) {
            HStack(alignment:.firstTextBaseline,spacing:14) {
                Text(String(format:"%.2f%%",odds.equity*100)).rolling(fmt(odds.equity,6)).type(54,.medium).tracking(-2).lineLimit(1).minimumScaleFactor(0.7)
                Text("摊牌权益").type(14).foregroundStyle(Color.quiet).fixedSize()
            }
            if !odds.exact {
                Caption("约 95% 区间  \(pct(max(0,odds.equity-odds.margin))) – \(pct(min(1,odds.equity+odds.margin)))\nEV ±\(bb(p.error))  ·  仅计抽样噪声")
            }
            HStack(spacing:10) {
                ForEach(0..<3,id:\.self) { i in
                    VStack(alignment:.leading,spacing:4) {
                        Text(["胜率","平局","败率"][i]).captionPL()
                        Text(pct(odds.counts.values[i]/odds.counts.total)).rolling(fmt(odds.counts.values[i])).type(19,.medium)
                    }.frameLeft()
                }
            }
            GeometryReader { geo in
                HStack(spacing:0) {
                    ForEach(0..<3,id:\.self) { i in
                        [Color.ink,Color.quiet,Color.rule][i].frame(width:geo.size.width*odds.counts.values[i]/odds.counts.total)
                    }
                }
            }.frame(height:5).accessibilityHidden(true)
        }
        VStack(spacing:12) {
            LineItem("跟注保本权益",pct(p.threshold))
            LineItem("跟注 EV",signed(p.ev))
            LineItem("弃牌 EV","0.00 BB")
        }
        VStack(alignment:.leading,spacing:7) {
            Subhead(p.action.headline).entrance(.feedback).id(p.action)
            Text(p.action == .uncertain ? "模拟区间跨过保本线，仅展示估计结果。" :
                 "权益\(p.action == .equal ? "等于" : p.ev > 0 ? "高于" : "低于")保本线\(p.action == .equal ? "" : " "+fmt(abs(odds.equity-p.threshold)*100)+" 个百分点")。按未舍入值比较。")
                .type(14).foregroundStyle(Color.quiet).lineSpacing(4)
            if let old = table.priorEquity {
                Caption("上次权益 \(pct(old))  ·  变化 \(old < odds.equity ? "+" : "")\(fmt((odds.equity-old)*100)) 个百分点")
            }
        }
        VStack(spacing:10) {
            Hairline()
            Button { app.scroll.send(.polar) } label: {
                HStack(alignment:.firstTextBaseline,spacing:10) {
                    Text("攻防模型 ↓").type(14,.medium).fixedSize()
                    Spacer(minLength:0)
                    Text(table.followsDeal ? "纯诈唬保本弃牌率" : "独立参数 · 保本弃牌率")
                        .captionPL().lineLimit(1).minimumScaleFactor(0.8)
                    let g = table.polar
                    Text(pct(g.bet/(g.pot+g.bet))).type(15,.medium,mono:true).fixedSize()
                }.padding(.vertical,4).contentShape(Rectangle())
            }.responsive(.link).help("到下方比较诈唬与抓诈策略")
            Hairline()
            Fold("计算过程与假设",open:$table.expanded) { Calculation(deal:deal,odds:odds) }.id(ScrollTarget.derivation.rawValue)
            Hairline()
            Fold("最终牌型分布",open:$table.distribution) {
                ForEach((0...8).reversed(),id:\.self) { i in
                    LineItem(Cards.categories[i],fmt(odds.categories[i])+"  ·  "+pct(odds.categories[i]/odds.counts.total,3))
                }
            }
            Hairline()
        }
        Flow(spacing:20) {
            Button("模拟一次摊牌") { table.draw() }.block()
            if [3,4].contains(table.deal.board.count) {
                Button("逐张权益 ↓") { app.scroll.send(.runouts) }.block(.link)
            }
            Button("跟注数学 ↗") { app.go(.level("A204")) }.block(.link)
        }
        if let s = table.showdown {
            VStack(alignment:.leading,spacing:10) {
                Caption("独立模拟  /  原判断保留").entrance(.feedback)
                CardRow(s.board,47)
                Text("\(s.result) · 你的\(Cards.categories[s.mine/1_000_000])\n对手 \(Cards.show(s.opponent)) · \(Cards.categories[s.theirs/1_000_000])").type(15).lineSpacing(4)
            }
        }
    }
}
struct RunoutGrid: View, Equatable {
    let odds: Odds, width: CGFloat, street: Int, table: TableModel
    nonisolated static func == (lhs:Self,rhs:Self) -> Bool {
        lhs.street == rhs.street && lhs.width == rhs.width && lhs.table === rhs.table && lhs.odds == rhs.odds
    }
    @AppStorage("PL.zoom") var zoom = 1.0
    var body: some View {
        let total = odds.nextTotal
        VStack(alignment:.leading,spacing:14) {
            Hairline()
            Subhead("逐张比较"+(street == 3 ? "转牌" : "河牌"))
            Text("上行是这张牌发出后的条件权益，下行是出现概率。点选可建立新的决策点。").captionPL()
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:width/zoom > 850 ? 13 : 7),spacing:5) {
                ForEach(0..<52,id:\.self) { i in
                    let card = i/13*13+12-i%13, x = odds.next[card]
                    if x.total == 0 { Color.clear.frame(height:76) }
                    else {
                        Button { table.shift(.next(card)) } label: {
                            VStack(spacing:4) {
                                Text(Cards.label(card)).type(15,.medium).foregroundStyle([1,2].contains(card/13) ? Color.pip : Color.ink)
                                Text(pct(x.equity,1)).type(13,.medium)
                                Text(pct(x.total/total,2)).captionPL()
                            }.frame(maxWidth:.infinity,minHeight:76).background(Color.ink.opacity(0.025+x.equity*0.10))
                        }.responsive(.cell).accessibilityLabel("\(Cards.label(card))，权益 \(pct(x.equity))，出现概率 \(pct(x.total/total))")
                    }
                }
            }
        }
    }
}
