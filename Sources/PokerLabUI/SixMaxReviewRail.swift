import SwiftUI
import PokerCore
import Training

struct SixMaxRecap: View {
    @ObservedObject var analysis: SixMaxReviewModel
    let game: SixMaxSession
    let open: (Int?) -> Void
    @State private var actions = false

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(spacing:18) {
                TextTab("逐步点评",active:!actions) { actions = false }
                TextTab("行动记录",active:actions) { actions = true }
            }
            if actions { SixMaxLog(game:game) }
            else {
                HStack {
                    Caption("第 \(game.number) 手")
                    Spacer()
                    Text("本桌 " + signed(Double(game.net)/100)).type(12,.medium,mono:true)
                }
                Hairline()
                if let report = analysis.report, !report.decisions.isEmpty {
                    ScrollView {
                        VStack(alignment:.leading,spacing:0) {
                            ForEach(report.decisions.indices,id:\.self) { i in
                                ReviewStepRow(comment:report.decisions[i],index:i,selected:false,focus:report.focus == i) { open(i) }
                            }
                        }.padding(.trailing,5)
                    }
                } else {
                    SixMaxReviewMessage(analysis:analysis)
                }
                SixMaxStrength(game:game)
            }
        }
    }
}

struct ReviewStepRow: View {
    let comment: SixMaxComment
    let index: Int
    let selected: Bool
    let focus: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.pokerMotion) private var motion
    var body: some View {
        Button(action:action) {
            HStack(alignment:.top,spacing:10) {
                Text(String(format:"%02d",index+1)).type(12,.medium,mono:true)
                    .foregroundStyle(selected ? Color.paper : Color.quiet)
                    .padding(.top,1)
                VStack(alignment:.leading,spacing:6) {
                    HStack(alignment:.firstTextBaseline,spacing:8) {
                        Text(Cards.street(comment.spot.street)).type(14,.semibold)
                        Spacer(minLength:0)
                        Text(comment.grade.label).type(12,comment.grade == .adjust ? .semibold : .regular)
                            .foregroundStyle(selected ? Color.paper : comment.grade == .adjust ? Color.pip : Color.quiet)
                        Image(systemName:focus && !hovering ? "scope" : "chevron.right")
                            .font(.system(size:11)).frame(width:12)
                            .offset(x:hovering && motion ? 2 : 0)
                    }
                    Text(comment.actual).type(13,.medium,mono:true).lineLimit(1).minimumScaleFactor(0.75)
                    if comment.grade == .initial {
                        Text(comment.advice).type(12).lineLimit(2)
                            .foregroundStyle(selected ? Color.paper : Color.quiet)
                    } else if comment.preferred != comment.spot.move {
                        Text("→ " + comment.option).type(12,.regular,mono:true)
                            .foregroundStyle(selected ? Color.paper.opacity(0.86) : Color.quiet)
                            .lineLimit(1).minimumScaleFactor(0.72)
                    }
                }
            }.foregroundStyle(selected ? Color.paper : Color.ink)
                .padding(.horizontal,8).padding(.vertical,10)
                .background(RoundedRectangle(cornerRadius:4).fill(selected ? Color.ink : hovering ? Color.wash : Color.clear))
                .contentShape(Rectangle())
        }.responsive(.link)
            .accessibilityLabel("第 \(index+1) 步，" + comment.summary + "，" + comment.grade.label + (focus ? "，本手重点" : ""))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .onHover { over in withAnimation(motion ? .easeOut(duration:0.14) : nil) { hovering = over } }
            .help(focus ? "本手重点 · 查看判断依据" : "查看判断依据")
    }
}

struct SixMaxReviewMessage: View {
    @ObservedObject var analysis: SixMaxReviewModel
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            if let error = analysis.issue {
                Text(error).type(14).lineSpacing(4)
            } else if let report = analysis.report {
                Text(report.overview).type(14).lineSpacing(4)
            } else {
                HStack(spacing:9) {
                    ProgressView().controlSize(.small)
                    Text("正在比较不同打法…").type(14,.medium)
                }
                Text("按你行动时可见的牌和已发生的行动估算。").captionPL().lineSpacing(4)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
    }
}

struct SixMaxTakeaway: View {
    @ObservedObject var analysis: SixMaxReviewModel
    let open: (Int?) -> Void
    var body: some View {
        if let report = analysis.report {
            if let focus = report.focus {
                let step = report.decisions[focus]
                Button { open(focus) } label: {
                    HStack(spacing:9) {
                        Text(Cards.street(step.spot.street)).foregroundStyle(Color.quiet)
                        Text(step.summary).lineLimit(1).minimumScaleFactor(0.75)
                        Image(systemName:"arrow.up.right").font(.system(size:11))
                    }.type(13,.medium)
                }.responsive(.link).entrance(.feedback)
            } else {
                Text(report.walk ? "大盲直接收池，无需行动" : "盲注全下，无需行动").captionPL()
            }
        } else if let error = analysis.issue {
            Text(error).captionPL().lineLimit(1)
        } else {
            Text("正在分析本手…").captionPL()
        }
    }
}

/// While play continues this always names the *last committed* choice.
struct SixMaxLiveFeedback: View {
    @ObservedObject var analysis: SixMaxReviewModel
    let open: (Int?) -> Void
    var body: some View {
        if let report = analysis.report, let last = report.decisions.last {
            Button { open(report.decisions.count-1) } label: {
                HStack(spacing:8) {
                    Text("上一步").foregroundStyle(Color.quiet)
                    Text(last.summary).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(last.grade == .adjust ? Color.pip : Color.ink)
                    Image(systemName:"arrow.up.right").font(.system(size:11))
                }.type(13,.medium)
            }.responsive(.link).help(last.summary + "。点按查看已完成的决策")
        }
    }
}
