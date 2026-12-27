import SwiftUI
import PokerCore
import Training

extension Color {
    static func neutral(_ light: Double, _ dark: Double) -> Color {
        Color(nsColor:NSColor(name:nil) { appearance in
            let isDark = appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
            return NSColor(white:(isDark ? dark : light)/255,alpha:1)
        })
    }
    static let ink = neutral(17,241), quiet = neutral(100,176), rule = neutral(229,55)
    static let paper = neutral(255,22), wash = neutral(246,36), soft = neutral(238,48)
    static let heart = Color(red:155/255,green:48/255,blue:45/255)
    static let pip = Color(nsColor:NSColor(name:nil) { a in
        a.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(red:1,green:0.60,blue:0.57,alpha:1)
            : NSColor(red:155/255,green:48/255,blue:45/255,alpha:1)
    })
}
/// Keep the brand optically separate from the action labels. System mono is
/// available offline and scales with the reader's chosen text size.
struct Wordmark: View {
    @AppStorage("PL.zoom") private var zoom = 1.0
    var body: some View {
        Text(verbatim:"POKERLAB")
            .font(.system(size:17 * min(zoom,1.2),weight:.medium,design:.monospaced))
            .tracking(0.6)
            .fixedSize()
            .accessibilityLabel("PokerLab")
    }
}
struct TypeStyle: ViewModifier {
    @AppStorage("PL.zoom") var zoom = 1.0
    let size: CGFloat, weight: Font.Weight, mono: Bool
    func body(content: Content) -> some View {
        content.font(.system(size:size*zoom,weight:weight,design:mono ? .monospaced : .default)).monospacedDigit()
    }
}
extension View {
    func type(_ size: CGFloat = 16, _ weight: Font.Weight = .regular, mono: Bool = false) -> some View {
        modifier(TypeStyle(size:size,weight:weight,mono:mono))
    }
    func captionPL(_ mono: Bool = false) -> some View { type(12,.regular,mono:mono).foregroundStyle(Color.quiet) }
    func reading() -> some View { type().lineSpacing(6).fixedSize(horizontal:false,vertical:true) }
    func frameLeft() -> some View { frame(maxWidth:.infinity,alignment:.leading) }
    func lineBox(_ width: CGFloat? = nil) -> some View {
        textFieldStyle(.plain).type(15).padding(.horizontal,10).padding(.vertical,8).frame(width:width)
            .background(Color.paper).overlay(RoundedRectangle(cornerRadius:3).stroke(Color.rule))
    }
    func block(_ kind: InkButton.Kind = .edge, small: Bool = false) -> some View { buttonStyle(InkButton(kind:kind,small:small)) }
}
struct InkButton: ButtonStyle {
    enum Kind { case dark, edge, link, subtle, active, muted }
    var kind: Kind
    var small = false
    func makeBody(configuration: Configuration) -> some View {
        let box = kind == .dark || kind == .edge || kind == .subtle
        return configuration.label.type(small ? 13 : 14,kind == .dark || kind == .active ? .semibold : .medium)
            .lineLimit(nil).multilineTextAlignment(.leading)
            .foregroundStyle(kind == .dark ? Color.paper : kind == .muted ? Color.quiet : Color.ink)
            .padding(.horizontal,box ? (small ? 11 : 17) : 0)
            .padding(.vertical,box ? (small ? 7 : 10) : 5)
            .background(RoundedRectangle(cornerRadius:3).fill(kind == .dark ? Color.ink : kind == .subtle ? Color.wash : Color.clear))
            .overlay(RoundedRectangle(cornerRadius:3).stroke(kind == .edge ? Color.quiet.opacity(0.6) : .clear,lineWidth:0.8))
            .overlay(alignment:.bottom) { if kind == .active { Rectangle().fill(Color.ink).frame(height:1) } }
            .contentShape(Rectangle()).modifier(PressFeedback(pressed:configuration.isPressed,kind:box ? .button : .link))
    }
}
struct Hairline: View {
    var body: some View { Rectangle().fill(Color.rule).frame(height:1).accessibilityHidden(true) }
}
struct Caption: View {
    let label: String
    init(_ s: String) { label = s }
    var body: some View { Text(label).captionPL(true).fixedSize(horizontal:false,vertical:true) }
}
struct Heading: View {
    let label: String
    init(_ s: String) { label = s }
    var body: some View { Text(label).type(30,.semibold).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader) }
}
struct Subhead: View {
    let label: String
    init(_ s: String) { label = s }
    var body: some View { Text(label).type(18,.semibold).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader) }
}
struct LineItem: View {
    let name: String, value: String
    init(_ name: String, _ value: String) { self.name = name; self.value = value }
    var body: some View {
        HStack(alignment:.firstTextBaseline,spacing:16) {
            Text(name).foregroundStyle(Color.quiet); Spacer(minLength:0); Text(value).rolling(value).fontWeight(.medium).multilineTextAlignment(.trailing)
        }.type(15).accessibilityElement(children:.combine)
    }
}
struct Tool: View {
    let icon: String, label: String
    let run: ()->Void
    init(_ icon: String, _ label: String, run: @escaping ()->Void) { self.icon = icon; self.label = label; self.run = run }
    var body: some View {
        Button(action:run) { Image(systemName:icon).font(.system(size:17,weight:.regular)).frame(width:28,height:32).contentShape(Rectangle()) }
            .responsive(.icon).help(label).accessibilityLabel(label)
    }
}
struct Fold<Body: View>: View {
    var label: String
    @Binding var open: Bool
    var content: ()->Body
    init(_ label: String, open: Binding<Bool>, @ViewBuilder content: @escaping ()->Body) {
        self.label = label; self._open = open; self.content = content
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Button { open.toggle() } label: {
                HStack { Text(label); Spacer(); Image(systemName:open ? "minus" : "plus").font(.system(size:12)) }.contentShape(Rectangle())
            }.block(.link).accessibilityValue(open ? "展开" : "收起")
            if open { content().entrance(.feedback) }
        }
    }
}
struct Flow: Layout {
    var spacing: CGFloat = 9, line: CGFloat = 8
    func arrange(_ width: CGFloat, _ subviews: Subviews) -> ([CGPoint],CGSize) {
        var x = CGFloat.zero, y = CGFloat.zero, h = CGFloat.zero, w = CGFloat.zero, result = [CGPoint]()
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width:width,height:nil))
            let fit = s.sizeThatFits(.unspecified)
            let use = fit.width <= width ? fit : size
            if x > 0 && x + use.width > width + 0.5 { x = 0; y += h+line; h = 0 }
            result.append(CGPoint(x:x,y:y))
            x += use.width+spacing; h = max(h,use.height); w = max(w,x-spacing)
        }
        return (result,CGSize(width:w,height:y+h))
    }
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 2000,subviews).1
    }
    func placeSubviews(in bounds: CGRect,proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) {
        let positions = arrange(proposal.width ?? bounds.width,subviews).0
        for (s,p) in zip(subviews,positions) {
            let width = min(s.sizeThatFits(.unspecified).width,proposal.width ?? bounds.width)
            s.place(at:CGPoint(x:bounds.minX+p.x,y:bounds.minY+p.y),proposal:ProposedViewSize(width:width,height:nil))
        }
    }
}
struct Rail<Main:View,Side:View>: View {
    @AppStorage("PL.zoom") var zoom = 1.0
    var width: CGFloat, portion: CGFloat
    var pinTable: Bool
    let stackAt: CGFloat
    @State private var railHeight: CGFloat = 0
    let main: ()->Main, side: ()->Side
    init(_ width: CGFloat, portion: CGFloat = 0.41, pinTable: Bool = false, stackAt: CGFloat = 890, @ViewBuilder main: @escaping ()->Main, @ViewBuilder side: @escaping ()->Side) {
        self.width = width; self.portion = portion; self.pinTable = pinTable; self.stackAt = stackAt; self.main = main; self.side = side
    }
    var body: some View {
        if width < stackAt*zoom {
            VStack(alignment:.leading,spacing:28) { main().frameLeft().accessibilityElement(children:.contain); Hairline(); side().frameLeft().accessibilityElement(children:.contain) }
        } else {
            HStack(alignment:.top,spacing:0) {
                let limit = pinTable ? railHeight : 0
                main().accessibilityElement(children:.contain).frame(width:(1-portion)*width-30,alignment:.topLeading).padding(.trailing,29)
                    .visualEffect { effect,proxy in
                        let scrollTop = proxy.frame(in:.named("poker-content")).minY
                        let bottom = max(0,limit-proxy.size.height)
                        return effect.offset(y:min(bottom,max(0,18-scrollTop)))
                    }
                Rectangle().fill(Color.rule).frame(width:1)
                side().accessibilityElement(children:.contain).frame(width:portion*width-30,alignment:.topLeading).padding(.leading,30)
            }.fixedSize(horizontal:false,vertical:true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { newHeight in
                    if pinTable { railHeight = newHeight }
                }
        }
    }
}
struct CardFace: View {
    let index: Int
    var w: CGFloat = 65
    var inverted = false
    var art = false
    var color: Color { inverted ? .white : [1,2].contains(index/13) ? .heart : Color(white:0.07) }
    var corner: some View {
        VStack(spacing:-w*0.015) {
            if !art { Text(Cards.ranks[index%13]).font(.system(size:w*0.255,weight:.semibold,design:.default)) }
            Text(Cards.suits[index/13]).font(.system(size:w*0.19))
        }.frame(width:w*0.30)
    }
    var body: some View {
        if (0..<52).contains(index) {
            ZStack {
                RoundedRectangle(cornerRadius:w*0.06).fill(inverted ? Color(white:0.105) : Color(white:0.988))
                RoundedRectangle(cornerRadius:w*0.06).stroke(Color(white:inverted ? 0.44 : 0.65),lineWidth:0.8)
                Text(Cards.suits[index/13]).font(.system(size:w*0.64))
                corner.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).padding(w*0.055)
                corner.rotationEffect(.degrees(180)).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).padding(w*0.055)
            }.foregroundStyle(color).frame(width:w,height:w*1.4)
                .accessibilityElement(children:.ignore).accessibilityLabel(Cards.names[index/13]+Cards.ranks[index%13])
        }
    }
}
struct CardRow: View {
    var cards: [Int]
    var w: CGFloat
    var slots: Int
    var tap: ((Int)->Void)?
    init(_ cards: [Int], _ w: CGFloat = 66, slots: Int = 0, tap: ((Int)->Void)? = nil) { self.cards = cards; self.w = w; self.slots = slots; self.tap = tap }
    var body: some View {
        HStack(spacing:w*0.105) {
            ForEach(0..<max(slots,cards.count),id:\.self) { i in
                if cards.indices.contains(i) {
                    if let tap {
                        Button { tap(cards[i]) } label: { CardFace(index:cards[i],w:w).entrance(.card,delay:Double(i)*0.033).id(cards[i]) }
                            .responsive(.card).help("更换这张牌")
                    } else { CardFace(index:cards[i],w:w).entrance(.card,delay:Double(i)*0.033).id(cards[i]) }
                } else {
                    RoundedRectangle(cornerRadius:w*0.06)
                        .stroke(Color.rule,style:StrokeStyle(lineWidth:1.1,dash:[4,4]))
                        .frame(width:w,height:w*1.4).accessibilityHidden(true)
                }
            }
        }
    }
}
struct MiniTable: View {
    let columns: [String], rows: [[String]]
    var body: some View {
        ScrollView(.horizontal,showsIndicators:true) {
            Grid(alignment:.leading,horizontalSpacing:23,verticalSpacing:9) {
                GridRow { ForEach(columns.indices,id:\.self) { Text(columns[$0]).captionPL() } }
                ForEach(rows.indices,id:\.self) { i in
                    GridRow {
                        ForEach(rows[i].indices,id:\.self) { j in
                            Text(rows[i][j]).type(14,j == 0 ? .medium : .regular).textSelection(.enabled)
                        }
                    }
                }
            }.padding(.bottom,4)
        }
    }
}
