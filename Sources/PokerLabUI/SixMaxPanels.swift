import SwiftUI
import PokerCore
import Training

extension View {
    func tablePanel() -> some View {
        foregroundStyle(Color.ink)
            .tint(Color.ink)
            .background(RoundedRectangle(cornerRadius:7).fill(Color.paper)
                .shadow(color:.black.opacity(0.14),radius:16,y:5))
            .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(Color.rule,lineWidth:1))
            .contentShape(Rectangle())
    }
}

struct CloseTablePanel: View {
    let close: () -> Void
    var body: some View {
        Button(action:close) {
            Image(systemName:"xmark").font(.system(size:12,weight:.medium))
                .frame(width:23,height:23).contentShape(Rectangle())
        }.responsive(.icon).accessibilityLabel("关闭").keyboardShortcut(.cancelAction)
    }
}

/// Position the compact selector relative to the clicked label, clamping all
/// sides to the window even on a bottom seat with the largest font setting.
private struct NearSeat: Layout {
    let anchor: CGRect
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        guard let menu = subviews.first else { return }
        let size = menu.sizeThatFits(.unspecified)
        let edge:CGFloat = 14
        let desired = anchor.midX > bounds.width*0.58 ? anchor.minX-size.width-9 : anchor.maxX+9
        let x = min(max(edge,desired),bounds.width-size.width-edge)
        let y = min(max(40,anchor.midY-size.height/2),bounds.height-size.height-edge)
        menu.place(at:CGPoint(x:bounds.minX+x,y:bounds.minY+y),anchor:.topLeading,proposal:ProposedViewSize(size))
    }
}

struct SixMaxPanelLayer: ViewModifier {
    @ObservedObject var model: SixMaxModel
    let active: Bool
    @Environment(\.pokerMotion) private var motion
    var bodyPanel: SixMaxModel.Panel? { active ? model.panel : nil }
    func body(content:Content) -> some View {
        content
            .allowsHitTesting(bodyPanel == nil)
            .accessibilityHidden(bodyPanel != nil)
            .overlayPreferenceValue(OpponentAnchors.self) { locations in
                GeometryReader { proxy in
                    if let panel = bodyPanel {
                        let style = isStyle(panel)
                        ZStack {
                            Color.black.opacity(style ? 0.025 : 0.25).contentShape(Rectangle())
                                .onTapGesture { model.closePanel() }.accessibilityHidden(true)
                            switch panel {
                            case .style(let id),.custom(let id):
                                let rect = locations[id].map { proxy[$0] } ??
                                    CGRect(x:proxy.size.width/2,y:proxy.size.height/2,width:0,height:0)
                                NearSeat(anchor:rect) {
                                    if case .style = panel {
                                        OpponentMenu(model:model,player:id).entrance(.feedback)
                                    } else {
                                        CustomOpponent(model:model,player:id).entrance(.feedback)
                                    }
                                }
                            default:
                                SixMaxConfirmation(model:model,panel:panel)
                            }
                        }.transition(.opacity)
                    }
                }.animation(motion ? .easeOut(duration:0.16) : nil,value:bodyPanel != nil)
            }
    }
    private func isStyle(_ panel:SixMaxModel.Panel) -> Bool {
        switch panel { case .style,.custom: return true; default: return false }
    }
}

private struct SixMaxConfirmation: View {
    @ObservedObject var model: SixMaxModel
    let panel: SixMaxModel.Panel
    @Environment(\.pokerMotion) private var motion
    @AppStorage("PL.zoom") private var zoom = 1.0
    @State private var open = false

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text(title).type(18,.semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                CloseTablePanel { model.closePanel() }
            }
            if panel == .restart {
                Text("当前手牌和本桌净额将清空。每人重新获得 100 BB，保留对手风格和已存牌谱。")
                    .type(14).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
            } else if let turn = model.decision {
                HStack(alignment:.center) {
                    HStack(alignment:.firstTextBaseline,spacing:8) {
                        Text(SixMaxSession.amount(turn.stacks[turn.seat]))
                            .type(34,.semibold,mono:true).lineLimit(1).minimumScaleFactor(0.8)
                        Caption("BB")
                    }
                    Spacer()
                    MovingChips().accessibilityHidden(true)
                }
                Hairline()
                VStack(spacing:10) {
                    LineItem("当前底池",SixMaxSession.amount(turn.pot)+" BB")
                    LineItem("本街累计投入",SixMaxSession.amount(turn.maxRaiseTo)+" BB")
                }
            }
            HStack(spacing:16) {
                Button("取消") { model.closePanel() }.block(.link)
                Spacer()
                Button(confirmTitle) { model.confirmPanel() }.block(.dark)
            }.padding(.top,4)
        }.padding(24)
            .frame(width:350*zoom).tablePanel()
            .scaleEffect(open || !motion ? 1 : 0.955)
            .offset(y:open || !motion ? 0 : 10)
            .onAppear { withAnimation(motion ? .spring(duration:0.24,bounce:0.12) : nil) { open = true } }
            .accessibilityElement(children:.contain)
            .accessibilityAddTraits(.isModal)
    }

    var title: String {
        switch panel {
        case .restart: "重新开桌？"
        case .callAllIn: "跟注将用完剩余筹码"
        default: "全下剩余筹码？"
        }
    }
    var confirmTitle: String {
        switch panel {
        case .restart: "重新开桌"
        case .callAllIn: "确认跟注"
        default: "确认全下"
        }
    }
}

/// Two physical stacks slide together and settle just above the baseline.
private struct MovingChips: View {
    @Environment(\.pokerMotion) private var motion
    @State private var ready = false
    var body: some View {
        ZStack(alignment:.bottomLeading) {
            stack(6).offset(x:motion && !ready ? -10 : 0)
            stack(3).offset(x:motion && !ready ? 48 : 32,y:3)
                .animation(motion ? .spring(duration:0.32,bounce:0.22).delay(0.08) : nil,value:ready)
        }.frame(width:80,height:46,alignment:.bottomLeading)
            .onAppear { withAnimation(motion ? .easeOut(duration:0.2) : nil) { ready = true } }
    }

    func stack(_ count:Int) -> some View {
        Canvas { context,size in
            let ink = DiagramInk(g:context)
            for i in 0..<count {
                ink.chip(size.width/2,size.height-11-Double(i)*4,20,light:false)
            }
        }.frame(width:44,height:44)
    }
}
