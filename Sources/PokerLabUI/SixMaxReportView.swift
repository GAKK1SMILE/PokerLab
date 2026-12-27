import SwiftUI
import Training
import PokerCore

struct SixMaxReportView: View {
    @ObservedObject var analysis: SixMaxReviewModel
    let initial: Int?
    let revisit: ((SixMaxSpot) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var selected: Int?
    @State private var methods = false
    var width: CGFloat = 894
    var height: CGFloat = 612

    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:16) {
                Text("逐步点评").type(20,.semibold).accessibilityAddTraits(.isHeader)
                Caption(analysis.title)
                Spacer()
                Button("分析方法") { methods = true }.block(.muted,small:true)
                    .popover(isPresented:$methods) { assumptions }
                Tool("xmark","关闭点评") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Hairline()
            if let report = analysis.report, let focus = report.focus {
                let requested = selected ?? initial ?? focus
                let index = report.decisions.indices.contains(requested) ? requested : focus
                let current = report.decisions[index]
                HStack(alignment:.top,spacing:20) {
                    navigation(report,index:index)
                        .frame(width:min(width*0.29,195*zoom))
                    Rectangle().fill(Color.rule).frame(width:1)
                    ScrollView {
                        SixMaxExplanation(comment:current,issue:analysis.issue).padding(.trailing,10)
                            .padding(.bottom,14)
                    }.id(index)
                }.frame(maxHeight:.infinity)
                    .onAppear { if selected == nil { selected = index } }
                Hairline()
                HStack(spacing:18) {
                    Button("← 上一步") { selected = index-1 }.block(.link,small:true)
                        .disabled(index == 0).keyboardShortcut(.leftArrow,modifiers:[])
                    Caption("\(index+1) / \(report.decisions.count)")
                    Button("下一步 →") { selected = index+1 }.block(.link,small:true)
                        .disabled(index+1 == report.decisions.count).keyboardShortcut(.rightArrow,modifiers:[])
                    Spacer()
                    if let revisit {
                        Button("回到牌桌看这一步 ↗") {
                            dismiss()
                            revisit(current.spot)
                        }.block(.dark,small:true)
                    } else {
                        Button("完成") { dismiss() }.block(.dark,small:true)
                    }
                }
            } else {
                SixMaxReviewMessage(analysis:analysis)
            }
        }.padding(.horizontal,26).padding(.vertical,20)
            .frame(width:width,height:height)
            .foregroundStyle(Color.ink).background(Color.paper).tint(Color.ink)
            .modifier(MotionPolicy())
    }

    func navigation(_ report:SixMaxReport,index:Int) -> some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Caption("你的 \(report.decisions.count) 次决策")
                Spacer(minLength:2)
                Label("重点",systemImage:"scope").captionPL()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:4) {
                        ForEach(report.decisions.indices,id:\.self) { i in
                            ReviewStepRow(comment:report.decisions[i],index:i,selected:index == i,focus:report.focus == i) {
                                selected = i
                            }.id(i)
                        }
                    }.padding(.trailing,6)
                }.onChange(of:index,initial:true) { _,i in proxy.scrollTo(i) }
            }
        }
    }

    var assumptions: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Subhead("当时的信息")
                Text("使用你的底牌、当时的公共牌、各家筹码和此前的行动。忽略实际胜负、后来发出的牌及对手亮出的底牌。")
                Text("按仍在局中的电脑对手的打法和已做出的动作，估计不同底牌的可能性。翻前无人入池且有效筹码不少于 20 BB 时，也参考本桌按位置划分的开池范围。")
                Subhead("怎样比较")
                Text("不同选项使用相同的一组可能底牌和后续发牌。电脑按各自风格行动。你的后续分别按稳健打法，或只过牌、遇注就弃来模拟。每个选项取两种打法中较高的平均收益。")
                Text("预计净收益从这次行动前算起，包含后续投入，已投筹码不重复扣除。各步的数值不能相加。")
                Text("如果跟注后单挑直接摊牌，用估计范围计算跟注权益。翻后枚举全部合法组合及发牌，翻前模拟 1,280,000 次。")
                Text("只比较列出的合法选项。估算会考虑抽样波动，开池时还参考位置和有效筹码。若大额下注过于依赖对手弃牌，会单独提醒。对手范围和后续打法都是假设，结论仅适用于这张练习桌。")
            }.type(14).lineSpacing(4).fixedSize(horizontal:false,vertical:true).padding(20)
        }.frame(width:416,height:415)
    }
}

private struct SixMaxExplanation: View {
    let comment: SixMaxComment
    let issue: String?
    var spot: SixMaxSpot { comment.spot }
    var turn: SixMaxTurn { spot.turn }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(alignment:.firstTextBaseline,spacing:10) {
                Text(Cards.street(spot.street)+"　"+comment.actual).type(20,.semibold)
                    .lineLimit(1).minimumScaleFactor(0.78)
                Spacer(minLength:0)
                Text(comment.grade.label).type(14,.semibold)
                    .foregroundStyle(comment.grade == .adjust ? Color.pip : Color.ink)
                    .fixedSize()
            }
            HStack(spacing:20) {
                VStack(alignment:.leading,spacing:6) {
                    Caption(spot.position+" · "+spot.handClass)
                    CardRow(turn.hole,39)
                }
                if !turn.board.isEmpty {
                    VStack(alignment:.leading,spacing:6) {
                        Caption("公共牌")
                        CardRow(turn.board,39,slots:5)
                    }
                }
                Spacer(minLength:0)
            }.padding(.leading,1).accessibilityElement(children:.contain)
            HStack(spacing:12) {
                figure("行动前底池",SixMaxSession.amount(turn.pot))
                figure("待跟",SixMaxSession.amount(turn.cost))
                figure("你的后手",SixMaxSession.amount(turn.stacks[spot.hero]))
                figure("在池对手","\(spot.rivals.count)",unit:"人")
            }
            VStack(alignment:.leading,spacing:6) {
                Text(comment.guidance).type(15,.semibold)
                Text(comment.advice).type(14).lineSpacing(4)
            }.fixedSize(horizontal:false,vertical:true).frameLeft()
                .padding(.vertical,10).padding(.horizontal,12).background(Color.wash)
            VStack(alignment:.leading,spacing:8) {
                Text(comment.reason).type(14).lineSpacing(4)
                if let note = comment.calculation {
                    Text(note).type(13).foregroundStyle(Color.quiet).lineSpacing(3)
                }
            }.fixedSize(horizontal:false,vertical:true)
            Hairline()
            if let outlook = comment.outlook {
                SixMaxComparison(comment:comment,outlook:outlook).entrance(.feedback)
            } else if let issue {
                Text(issue).captionPL()
            } else {
                HStack(spacing:9) {
                    ProgressView().controlSize(.small)
                    Text("正在比较不同打法…").captionPL()
                }
            }
        }.frameLeft().textSelection(.enabled)
    }

    func figure(_ title:String,_ amount:String,unit:String = "BB") -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).captionPL()
            HStack(alignment:.firstTextBaseline,spacing:4) {
                Text(amount).type(16,.semibold,mono:true)
                Text(unit).captionPL(true)
            }
        }.lineLimit(1).minimumScaleFactor(0.68).frame(maxWidth:.infinity,alignment:.leading)
    }
}

/// A shared zero line lets the user compare losses as well as positive
/// returns. The numbers are conditional long-run deltas, never hand profit.
private struct SixMaxComparison: View {
    let comment: SixMaxComment
    let outlook: SixMaxOutlook
    @AppStorage("PL.zoom") private var zoom = 1.0
    var body: some View {
        let options = outlook.alternatives.sorted { comment.spot.total($0.move) < comment.spot.total($1.move) }
        let low = min(0,options.map(\.value).min() ?? 0)
        let high = max(0,options.map(\.value).max() ?? 0)
        let span = max(0.01,high-low)
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text("预计净收益").type(14,.semibold)
                Spacer()
                Text("从这一步起 · BB").captionPL(true)
            }
            Text(comment.comparisonNote).captionPL().lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            ForEach(Array(options.enumerated()),id:\.offset) { _,item in
                let actual = item.move == comment.spot.move
                let pick = item.move == comment.preferred
                HStack(spacing:9) {
                    Text(comment.spot.label(item.move)).type(13,actual || pick ? .medium : .regular,mono:true)
                        .lineLimit(1).minimumScaleFactor(0.66).frame(width:127*zoom,alignment:.leading)
                    Text(actual ? "实战" : pick ? "参考" : "").captionPL().frame(width:29*zoom)
                    GeometryReader { area in
                        let anchor = area.size.width*(-low)/span
                        let value = area.size.width*item.value/span
                        ZStack(alignment:.leading) {
                            Rectangle().fill(Color.rule).frame(height:1)
                            Rectangle().fill(actual || pick ? Color.ink : Color.quiet.opacity(0.52))
                                .frame(width:abs(value),height:6).offset(x:anchor+min(0,value))
                            Rectangle().fill(Color.quiet).frame(width:1,height:12).offset(x:max(0,anchor-0.5))
                        }.frame(maxHeight:.infinity)
                    }.frame(height:14).accessibilityHidden(true)
                    Text((item.value >= 0.005 ? "+" : "")+fmt(item.value)).type(13,.medium,mono:true)
                        .frame(width:68*zoom,alignment:.trailing).lineLimit(1).minimumScaleFactor(0.72)
                }.accessibilityElement(children:.combine)
            }
            let closing = outlook.exactClosingEquity ? "跟注权益按估计范围枚举。" : "跟注权益按估计范围抽样。"
            let trials = outlook.liveResponses ? "同一批 \(outlook.samples) 组发牌，含后续行动。" : ""
            Text(trials + (outlook.closingEquity == nil ? "" : closing) + "各步收益不能相加。")
                .captionPL().lineSpacing(3).fixedSize(horizontal:false,vertical:true)
        }
    }
}
