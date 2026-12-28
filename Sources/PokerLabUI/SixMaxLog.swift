import SwiftUI
import PokerCore
import Training

struct SixMaxLog: View {
    let game: SixMaxSession
    var hand: SixMaxHand { game.hand }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(alignment:.firstTextBaseline) {
                Subhead("第 \(game.number) 手")
                Spacer()
                Caption("0.5 / 1 BB")
            }
            HStack {
                Text("本桌净额").type(13).foregroundStyle(Color.quiet)
                Spacer()
                Text(signed(Double(game.net)/100)).type(14,.semibold,mono:true)
            }
            if game.banked[0] > 0 {
                Caption("已结转 \(SixMaxSession.amount(game.banked[0])) BB · 已计入净额")
            }
            Hairline()
            HStack {
                Text("本手行动").type(14,.semibold)
                Spacer()
                Caption("BB")
            }
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment:.leading,spacing:10) {
                        ForEach(game.transferred.indices.filter { game.transferred[$0] > 0 },id:\.self) { seat in
                            Text(game.label(seat)+" 已结转 "+SixMaxSession.amount(game.transferred[seat])+" BB").captionPL()
                        }
                        if !game.reloaded.isEmpty {
                            let names = game.reloaded.sorted().map { game.label($0) }.joined(separator:"、")
                            Text(names + " 已补至 100 BB").captionPL()
                        }
                        ForEach(Cards.stages.filter { $0 <= hand.street },id:\.self) { street in
                            HStack {
                                Text(Cards.street(street)).captionPL()
                                Spacer()
                                if street != 0 {
                                    Text(Cards.show(Array(hand.board.prefix(street)))).captionPL(true)
                                }
                            }.padding(.top,street == 0 ? 0 : 7)
                            if street == 0 {
                                line(4,"小盲",50)
                                line(5,"大盲",100)
                            }
                            ForEach(hand.events.indices.filter { hand.events[$0].street == street },id:\.self) { i in
                                let event = hand.events[i]
                                let kind = event.move.kind
                                let amount = kind == .call ? event.added : event.total
                                let lastCall = kind == .call && hand.stacks[event.seat] == (hand.result?.awards[event.seat] ?? 0)
                                    && !hand.events.dropFirst(i+1).contains { $0.seat == event.seat }
                                line(event.seat,lastCall ? "全下跟注" : kind.rawValue,event.added > 0 ? amount : nil)
                                    .entrance(.feedback)
                            }
                        }
                        if hand.result != nil {
                            Hairline()
                            ForEach(game.distribution,id:\.self) { part in
                                Text(part).type(13,.medium,mono:true).fixedSize(horizontal:false,vertical:true)
                            }
                        }
                        Color.clear.frame(height:1).id("latest")
                    }.padding(.trailing,5)
                }
                .onChange(of:hand.events.count + hand.street,initial:true) { _,_ in
                    reader.scrollTo("latest",anchor:.bottom)
                }
            }
            SixMaxStrength(game:game)
        }.id(game.id)
    }

    func line(_ seat:Int,_ action:String,_ amount:Int?) -> some View {
        HStack(spacing:6) {
            Text(game.label(seat)).frame(maxWidth:.infinity,alignment:.leading)
            Text(action).foregroundStyle(Color.quiet)
            Text(amount.map(SixMaxSession.amount) ?? "–").frame(maxWidth:.infinity,alignment:.trailing)
        }.type(13,seat == hand.hero ? .semibold : .regular,mono:true)
            .lineLimit(1).minimumScaleFactor(0.75)
    }
}

/// Show only the player's own made hand until showdown. Afterwards the
/// same strip can compare each revealed player's best five on the board.
struct SixMaxStrength: View {
    let game: SixMaxSession
    @State private var selected: Int?
    private var hand: SixMaxHand { game.hand }

    var body: some View {
        let showdown = hand.result?.showdown == true
        let seat = showdown ? (selected ?? hand.result?.winners.first?.first ?? hand.hero) : hand.hero
        if let hole = hand.visibleHands[seat], !hand.folded.contains(seat) {
            Hairline()
            if hand.board.isEmpty {
                let name = Cards.handClass(hole[0],hole[1])
                HStack {
                    Text("你的起手牌").type(14,.semibold)
                    Spacer()
                    Text(name).type(20,.semibold,mono:true)
                }
                let group = name.hasSuffix("s") ? "同花" : name.hasSuffix("o") ? "非同花" : "口袋对子"
                Caption(group + "　/　\(Cards.combos(name).count) 种组合")
            } else if let best = try? Rank.bestFive(hole + hand.board).first,
                      let score = try? Rank.evaluate(best) {
                VStack(alignment:.leading,spacing:9) {
                    HStack {
                        if showdown {
                            Menu(game.label(seat)+" · 最佳五张") {
                                ForEach(hand.visibleHands.keys.sorted().filter { !hand.folded.contains($0) },id:\.self) { i in
                                    Button(game.label(i)+"　"+Cards.show(hand.visibleHands[i] ?? [])) { selected = i }
                                }
                            }.menuStyle(.borderlessButton).fixedSize()
                            .help("对照摊牌玩家的最佳五张")
                        } else {
                            Text("你的最佳五张").type(14,.semibold)
                        }
                        Spacer()
                        Text(Cards.categories[score/1_000_000]).type(14,.semibold)
                    }
                    CardRow(best.sorted { $0%13 > $1%13 },36)
                }
            }
        }
    }
}
