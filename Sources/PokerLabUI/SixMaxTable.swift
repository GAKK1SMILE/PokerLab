import SwiftUI
import PokerCore
import Training

struct SixMaxControls: View {
    @ObservedObject var model: SixMaxModel
    @State private var showGuide = false
    var body: some View {
        HStack(spacing:20) {
            Tool("info.circle","牌桌说明") { showGuide.toggle() }
                .popover(isPresented:$showGuide) {
                    VStack(alignment:.leading,spacing:13) {
                        Subhead("六人桌 · 离线练习")
                        Text("每人 100 BB，盲注 0.5 / 1 BB。庄位每手顺时针移动。筹码不足 1 BB 时，下一手自动补至 100 BB，补码不计入净额。超过 100,000 BB 的部分将自动转出，保留本桌累计净额。")
                        Text("跟注显示还需投入的筹码。下注、加到和全下显示本街累计额。加注时，底池比例按跟注后的底池计算。")
                        Text("电脑只看自己的手牌和公开信息。点击对手的风格框切换打法，也可以自定义。离开页面会暂停，结算后会自动逐步点评。存入个人牌谱后可以重新查看。")
                    }.type(14).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                        .frame(width:355,alignment:.leading).padding(22)
                }
            BarAction(model.quick ? "快速" : "常速",model.quick ? "forward.fill" : "forward") { model.toggleSpeed() }
                .help("切换电脑行动和发牌速度").disabled(model.replayStep != nil)
            BarAction(model.paused ? "继续" : "暂停",model.paused ? "play" : "pause") { model.togglePause() }
                .disabled(model.session?.hand.result != nil)
            BarAction("重新开桌","arrow.counterclockwise") { model.openPanel(.restart) }
        }.fixedSize()
    }
}

struct SixMaxTable: View {
    @EnvironmentObject private var app: Workspace
    @ObservedObject var model: SixMaxModel
    @AppStorage("PL.zoom") private var zoom = 1.0
    let width: CGFloat, height: CGFloat
    static func showsSidebar(_ width:CGFloat,_ zoom:CGFloat) -> Bool { width >= 690 + 260 * zoom }
    var body: some View {
        let wide = Self.showsSidebar(width,zoom)
        let sidebar = min(320,max(235 * zoom,width * 0.241))
        let w = wide ? width - sidebar - 45 : width
        let h = min(w * 0.71, max(304, height - 75 - SixMaxDock.height(zoom) - 24 * zoom))
        HStack(spacing:22) {
            if let game = model.shown {
                SixMaxFelt(game:game,w:w,h:h).environmentObject(model).id(game.id)
                if wide {
                    Rectangle().fill(Color.rule).frame(width:1)
                    if model.replayStep == nil, let analysis = model.analysis {
                        SixMaxRecap(analysis:analysis,game:game,open:model.openReport)
                            .frame(width:sidebar).id(game.id)
                    } else { SixMaxLog(game:game).frame(width:sidebar) }
                }
            }
        }.frame(width:width,height:h)
        .onChange(of:model.preferences.profiles) { before,after in
            guard let game = model.session, let i = after.indices.first(where:{ before[$0] != after[$0] }) else { return }
            let position = ActionLedger.seats[game.seat(for:i+1)]
            let timing = game.profiles[i] == after[i] ? "当前" : "下一手"
            app.toast("\(position) 对手 · \(timing)使用\(after[i].label)")
        }
        .onAppear { model.display(true) }
        .onDisappear { model.display(false) }
    }
}

private struct SixMaxFelt: View {
    @Environment(\.pokerMotion) var motion
    let game: SixMaxSession
    let w: CGFloat, h: CGFloat
    var hand: SixMaxHand { game.hand }
    var scale: CGFloat { min(1.15,w/780,h/409) }
    // Physical players start at the bottom and go clockwise. Each wager
    // has its own lane between the rail and the community cards.
    let seats: [(CGFloat,CGFloat)] = [(0.5,0.883),(0.132,0.724),(0.132,0.276),
                                     (0.5,0.106),(0.868,0.276),(0.868,0.724)]
    let bets: [(CGFloat,CGFloat)] = [(0.5,0.718),(0.311,0.685),(0.311,0.315),
                                    (0.5,0.237),(0.689,0.315),(0.689,0.685)]
    var body: some View {
        let felt = Capsule(style:.circular)
        let cardWidth = min(w * 0.072,h * 0.135)
        ZStack {
            felt.fill(Color.wash)
                .overlay(felt.strokeBorder(Color.quiet.opacity(0.35),lineWidth:0.8))
                .overlay(felt.inset(by:7).strokeBorder(Color.quiet.opacity(0.19),lineWidth:0.8))
                .frame(width:w*0.895,height:h*0.80)
            potLabel
            CardRow(hand.board,cardWidth,slots:5)
                .position(x:w/2,y:h*0.515)
            ForEach(0..<6,id:\.self) { player in
                playerView(player)
            }
        }.frame(width:w,height:h)
            .animation(motion ? .spring(duration:0.28,bounce:0.11) : nil,value:hand.events.count)
            .animation(motion ? .easeOut(duration:0.18) : nil,value:hand.street)
    }

    var potLabel: some View {
        HStack(alignment:.center,spacing:9) {
            Text(hand.result == nil ? Cards.street(hand.street) : (hand.result?.showdown == true ? "摊牌" : "结算"))
                .font(.system(size:max(12,13*scale),weight:.medium)).foregroundStyle(Color.quiet)
            Rectangle().fill(Color.quiet.opacity(0.35)).frame(width:1,height:13)
            Text("底池").font(.system(size:max(12,13*scale),weight:.medium))
            Text(SixMaxSession.amount(hand.pot))
                .font(.system(size:max(19,24*scale),weight:.semibold,design:.monospaced))
                .rolling(String(hand.pot))
            Text("BB").font(.system(size:max(12,13*scale),weight:.medium,design:.monospaced))
        }.lineLimit(1).minimumScaleFactor(0.74).frame(maxWidth:w*0.277).accessibilityElement(children:.ignore)
            .accessibilityLabel("\(Cards.street(hand.street)) 底池 \(SixMaxSession.amount(hand.pot)) BB")
            .help("当前底池").position(x:w/2,y:h*0.339)
    }

    @ViewBuilder func playerView(_ player:Int) -> some View {
        let seat = game.seat(for:player)
        let station = seats[player]
        let bet = bets[player]
        let chips = hand.contributions[seat]
        if hand.result == nil && chips > 0 {
            let start = AnyTransition.offset(x:w*(station.0-bet.0)*0.6,y:h*(station.1-bet.1)*0.6)
            let end = AnyTransition.offset(x:w*(0.5-bet.0)*0.7,y:h*(0.36-bet.1)*0.65)
            TableWager(amount:chips,scale:scale)
                .id("\(seat)-\(hand.street)-\(chips)")
                .transition(.asymmetric(insertion:start.combined(with:.opacity),removal:end.combined(with:.opacity)))
                .position(x:w*bet.0,y:h*bet.1)
        }
        SixMaxSeat(game:game,seat:seat,scale:scale)
            .position(x:w*station.0,y:h*station.1)
    }
}

private struct TableWager: View {
    let amount: Int
    let scale: CGFloat
    var body: some View {
        HStack(spacing:6) {
            Canvas { ctx,size in
                let ink = DiagramInk(g:ctx)
                let n = amount < 100 ? 1 : amount < 300 ? 2 : amount < 1000 ? 3 : 4
                for k in 0..<n {
                    ink.chip(size.width/2, size.height - 5 - CGFloat(k)*3, 9, light:amount<100)
                }
            }.frame(width:20,height:21)
            Text(SixMaxSession.amount(amount))
                .font(.system(size:max(11,12*scale),weight:.medium,design:.monospaced))
        }.fixedSize().accessibilityLabel("本轮投入 \(SixMaxSession.amount(amount)) BB")
    }
}

private struct SixMaxSeat: View {
    let game: SixMaxSession
    let seat: Int
    let scale: CGFloat
    var hand: SixMaxHand { game.hand }
    @State private var hovered = false
    @Environment(\.pokerMotion) private var motion
    var hero: Bool { seat == hand.hero }
    var folded: Bool { hand.folded.contains(seat) }
    var acting: Bool { hand.turn?.seat == seat }
    var award: Int { hand.result?.awards[seat] ?? 0 }
    var highlighted: Bool { acting || award > 0 }
    var style: SixMaxProfile? { game.profile(at:seat) }
    var status: String {
        if folded { return "已弃牌" }
        if hand.result != nil {
            if hand.result?.showdown == true, let cards = hand.visibleHands[seat],
               let score = try? Rank.evaluate(cards + hand.board) {
                return Cards.categories[score/1_000_000] + (award > 0 ? " +" + SixMaxSession.amount(award) : "")
            }
            return award > 0 ? "赢得 " + SixMaxSession.amount(award) : "已结束"
        }
        if acting { return hero ? "轮到你" : "行动中" }
        if hand.stacks[seat] == 0 || hand.events.last(where:{ $0.seat == seat })?.move.kind == .allIn { return "全下" }
        if hand.needsDeal && !hand.stacks.indices.contains(where:{ $0 != seat && hand.stacks[$0] > 0 && !hand.folded.contains($0) }) { return "等待摊牌" }
        if let event = hand.events.last(where:{ $0.seat == seat && $0.street == hand.street }) {
            return event.move.kind == .raise ? "加注" : event.move.kind.rawValue
        }
        if hand.street == 0 && seat >= 4 { return seat == 4 ? "小盲" : "大盲" }
        return "待行动"
    }
    var body: some View {
        let s = max(0.88,scale)
        let width = (hero ? 54.0 : 34.0)*scale
        let stack = SixMaxSession.amount(hand.stacks[seat])
        HStack(spacing:9*s) {
            if let cards = hand.visibleHands[seat] {
                CardRow(cards,width)
                    .offset(y:hovered && motion ? -5 : 0)
            } else if !folded {
                CardBackPair(size:width,spread:hovered && motion).entrance(.card,delay:Double(game.player(at:seat))*0.04)
            }
            VStack(alignment:.leading,spacing:3*s) {
                HStack(spacing:5*s) {
                    Text(ActionLedger.seats[seat]).fontWeight(.semibold).fixedSize()
                    if let style {
                        OpponentStyleTag(profile:style,player:game.player(at:seat),scale:s,inverted:highlighted)
                    } else { Text("你") }
                }.font(.system(size:12*s,design:.monospaced))
                Text(stack + " BB").font(.system(size:14*s,weight:.semibold,design:.monospaced)).rolling(stack)
                Text(status).font(.system(size:11.5*s,weight:highlighted ? .medium : .regular))
                    .foregroundStyle(highlighted ? Color.paper : Color.quiet)
            }.lineLimit(1).minimumScaleFactor(0.74)
                .frame(width:(hero ? 90 : (style?.label.count ?? 0) > 4 ? 102 : 88)*s,alignment:.leading)
        }.fixedSize(horizontal:false,vertical:true)
            .padding(.vertical,7*s).padding(.horizontal,10*s)
            .background(RoundedRectangle(cornerRadius:8).fill(highlighted ? Color.ink : Color.paper))
            .foregroundStyle(highlighted ? Color.paper : Color.ink)
            .overlay(RoundedRectangle(cornerRadius:8).stroke(highlighted ? Color.ink : Color.rule,lineWidth:1))
            .overlay { if folded { RoundedRectangle(cornerRadius:8).fill(Color.paper.opacity(0.35)).allowsHitTesting(false) } }
            .overlay(alignment:.topTrailing) {
                if seat == 3 {
                    Text("D").font(.system(size:12,weight:.bold,design:.monospaced))
                        .frame(width:25,height:25).foregroundStyle(Color.ink)
                        .background(Circle().fill(Color.paper)).overlay(Circle().stroke(Color.ink,lineWidth:1.2))
                        .overlay(Circle().inset(by:2.8).stroke(Color.quiet,style:.init(lineWidth:1,dash:[1.2,2])))
                        .offset(x:8,y:-4).accessibilityLabel("庄位")
                }
            }
            .accessibilityElement(children:.contain)
            .contentShape(Rectangle())
            .onHover { over in
                withAnimation(motion ? .spring(duration:0.29,bounce:0.19) : nil) { hovered = over }
            }
            .help(style?.summary ?? "你的位置固定在下方，每手顺时针轮换庄位")
    }
}

private struct CardBackPair: View {
    let size: CGFloat
    let spread: Bool
    var body: some View {
        ZStack {
            ForEach(0..<2,id:\.self) { i in
                let back = RoundedRectangle(cornerRadius:size*0.09)
                back.fill(Color(white:0.11)).overlay(back.stroke(Color(white:0.76),lineWidth:0.75))
                    .overlay(back.inset(by:3).stroke(.white.opacity(0.5),lineWidth:0.65))
                    .overlay(Text(i == 0 ? "♠" : "♣").font(.system(size:size*0.56)).foregroundStyle(.white))
                    .frame(width:size,height:size*1.4)
                    .rotationEffect(.degrees((i == 0 ? -1 : 1) * (spread ? 17 : 8)))
                    .offset(x:size*(i == 0 ? -1 : 1)*(spread ? 0.46 : 0.33),y:spread ? -3 : 0)
            }
        }.frame(width:size*1.9,height:size*1.65)
            .accessibilityElement(children:.ignore).accessibilityLabel("两张暗牌")
    }
}
