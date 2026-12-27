import SwiftUI
import Training
import PokerCore

/// The large table cards and the compact choices edit the same draft.
/// Other cards (for example, an opponent's hand in A101) stay read-only.
struct CardSelection {
    let field:Field
    let input:[String]
    let toggle:(String)->Void
    func allows(_ cards:[Int]) -> Bool { cards.allSatisfy { field.options.contains(Cards.label($0)) } }
    @ViewBuilder func button(_ card:Int,width:CGFloat,large:Bool) -> some View {
        let name = Cards.label(card), on = input.contains(name)
        let full = field.requiredCount.map { input.count >= $0 } ?? false
        let label = full && !on ? "已选满，先取消一张" : on ? "取消选择":"选择这张牌"
        Button { toggle(name) } label: {
            CardFace(index:card,w:width,inverted:on && !large)
                .overlay {
                    if on && large {
                        RoundedRectangle(cornerRadius:width*0.06).strokeBorder(Color.ink,lineWidth:2)
                    }
                }
                .overlay(alignment:large ? .topTrailing:.bottomLeading) {
                    if on {
                        Image(systemName:"checkmark").font(.system(size:large ? 9:8,weight:.bold))
                            .foregroundStyle(.white).frame(width:large ? 16:12,height:large ? 16:12)
                            .background(Circle().fill(large ? Color.ink:Color.clear))
                            .padding(large ? 3:2).entrance(.marker)
                    }
                }
                .contentShape(Rectangle())
        }.responsive(.card)
            .accessibilityLabel((large ? "题面 ":"选项 ")+Cards.names[card/13]+Cards.ranks[card%13])
            .accessibilityAddTraits(on ? .isSelected:[])
            .help(label).accessibilityHint(label)
    }
}

struct FieldEditor: View {
    @EnvironmentObject private var app:Workspace
    let f:Field
    let index:Int
    let input:[String]
    let available:CGFloat
    let token:String
    let board:[Int]
    @FocusState private var focused:AnswerTarget?
    private var issue:AnswerIssue? { f.issue(input,at:index) }
    private var highlighted:Bool {
        app.answerJump?.token == token && app.answerJump?.target.fieldIndex == index && issue != nil
    }
    private func edit(_ value:[String]) { app.answer(index,value,token:token) }
    private func choose(_ option:String) { app.toggleAnswer(option,field:index,token:token) }
    private var binding:Binding<String> {
        Binding(get:{input.first ?? ""},set:{edit([$0])})
    }
    private var typeLabel:String {
        switch f.kind {
        case .number: return "必填"
        case .slider: return "输入或拖动"
        case .allocation: return "每项 0–1"
        case .single: return "单选"
        case .ordered: return "已排 \(input.count) / \(f.options.count)"
        case .cards,.matrix,.multiple:
            if let count = f.requiredCount { return "已选 \(input.count) / \(count)" }
            return f.allowsEmpty ? "可留空":"必选"
        }
    }
    private var entered:Bool { input.contains(where:{ !$0.isEmpty }) }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(alignment:.firstTextBaseline,spacing:10) {
                Text(f.title).type(15,.medium).lineSpacing(4).fixedSize(horizontal:false,vertical:true).frameLeft()
                Text(typeLabel).captionPL().fixedSize()
            }
            if let missing = issue, highlighted || (entered && (f.kind == .number || f.kind == .slider)) {
                Label(missing.instruction,systemImage:"exclamationmark.circle").type(13,.medium)
            }
            switch f.kind {
            case .number,.slider: numberEntry
            case .cards: cards
            case .matrix:
                ScrollView(.horizontal) {
                    HandGrid(eligible:Set(f.options),chosen:Set(input),width:max(432,min(available-8,580)),select:choose)
                }
                selectionNote
            case .allocation: allocation
            case .single,.multiple,.ordered: options
            }
        }
        .frameLeft()
        .overlay(alignment:.leading) {
            if highlighted { Rectangle().fill(Color.ink).frame(width:2).offset(x:-10).allowsHitTesting(false) }
        }
        .onChange(of:app.answerJump) { _,jump in
            guard let jump,jump.token == token,jump.target.fieldIndex == index else { return }
            if f.kind == .number || f.kind == .slider || f.kind == .allocation { focused = jump.target }
        }
    }
    @ViewBuilder private var numberEntry:some View {
        HStack {
            TextField("输入数值",text:binding).lineBox(135)
                .focused($focused,equals:.field(index)).accessibilityLabel(f.title)
                .onSubmit { app.submit(token) }
            Text(f.unit).type(14).foregroundStyle(Color.quiet)
        }
        if f.kind == .slider,let upper = f.upper {
            let highText = fmt(upper,5)
            let right = (Double(highText) ?? upper)>upper ? String(upper):highText
            Slider(value:Binding(get:{ min(upper,max(0,f.number(from:binding.wrappedValue) ?? 0)) },
                                 set:{edit([$0 >= upper ? right:fmt($0,5)])}),in:0...upper)
                .accessibilityLabel(f.title)
            HStack {
                Button("0") { edit(["0"]) }.block(.muted,small:true).help("填入 0")
                Spacer()
                Button(highText+" "+f.unit) { edit([right]) }.block(.muted,small:true).help("填入上限")
            }
        }
    }
    @ViewBuilder private var cards:some View {
        if f.options.count <= 9 {
            let selection = CardSelection(field:f,input:input,toggle:choose)
            Flow(spacing:7) {
                ForEach(f.options,id:\.self) { name in
                    if let card = Cards.deck.first(where:{ Cards.label($0)==name }) {
                        selection.button(card,width:41,large:false)
                    }
                }
            }
        } else {
            let valid = Set(f.options)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:3),count:13),spacing:4) {
                ForEach(0..<52,id:\.self) { i in
                    let card = i/13*13+12-i%13
                    let name = Cards.label(card)
                    let on = input.contains(name)
                    if valid.contains(name) {
                        Button { choose(name) } label: {
                            Text(name).font(.system(size:13,weight:.medium))
                                .foregroundStyle(on ? Color.paper : [1,2].contains(card/13) ? Color.pip : Color.ink)
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth:.infinity,minHeight:30).background(on ? Color.ink:Color.wash)
                                .contentShape(Rectangle())
                        }.responsive(.cell).accessibilityAddTraits(on ? .isSelected:[])
                    } else { Text("·").foregroundStyle(Color.quiet).frame(maxWidth:.infinity,minHeight:30).accessibilityHidden(true) }
                }
            }
        }
        selectionNote
    }
    private var allocation:some View {
        let values = f.options.indices.map { input.indices.contains($0) ? input[$0]:"" }
        let unfilled = values.contains { $0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
        return VStack(alignment:.leading,spacing:10) {
            ForEach(f.options.indices,id:\.self) { i in
                let row = AnswerTarget.weight(index,i)
                let name = f.options[i]
                let invalid = f.number(from:values[i]).map { !(0...1).contains($0) } ?? !values[i].isEmpty
                let update:(String)->Void = { text in
                    var changed = input.isEmpty ? Array(repeating:"0",count:values.count):values
                    changed[i] = text
                    edit(changed)
                }
                HStack(spacing:10) {
                    Text(name).type(13,.medium,mono:true)
                    Slider(value:Binding(get:{ min(1,max(0,f.number(from:values[i]) ?? 0)) },set:{ n in
                        update(fmt(n,5))
                    }),in:0...1).accessibilityLabel(f.title+" "+name)
                    TextField("0–1",text:Binding(get:{values[i]},set:update))
                        .lineBox(90).focused($focused,equals:row).accessibilityLabel(f.title+" "+name)
                        .onSubmit { app.submit(token) }
                }.padding(.vertical,3)
                    .background((invalid || (highlighted && issue?.target == row)) ? Color.wash:Color.clear)
                    .id(row)
            }
            if input.isEmpty { Text("先设置一项，其余权重自动填 0，仍可逐项修改。").captionPL() }
            HStack {
                Text("合计  "+fmt(values.compactMap(f.number(from:)).reduce(0,+),5)).type(14,.medium,mono:true)
                Spacer()
                if unfilled {
                    Button(entered ? "其余填 0":"全部填 0") {
                        edit(values.map { $0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "0":$0 })
                    }.block(.link,small:true)
                }
            }
        }
    }
    @ViewBuilder private var options:some View {
        Flow(spacing:8) {
            ForEach(Array(f.options.enumerated()),id:\.offset) { i,name in
                let on = input.contains(name)
                let order = f.kind == .ordered ? (input.firstIndex(of:name).map { "\($0+1)  " } ?? "") :
                    index == 0 && i < 9 ? "\(i+1)  " : ""
                Button(order+name) { choose(name) }
                    .block(on ? .dark:.edge,small:true).accessibilityAddTraits(on ? .isSelected:[])
            }
        }
        if f.kind != .single { selectionNote }
    }
    private var selectionNote:some View {
        let publicCards = board.map(Cards.label)
        let canUseBoard = f.kind == .cards && f.requiredCount == 5 && board.count == 5 &&
            Set(publicCards).isSubset(of:f.options)
        return HStack(spacing:12) {
            if f.kind == .ordered {
                Text(input.isEmpty ? "按顺序点选全部选项，再点一次可撤销":input.joined(separator:" → ")).captionPL()
                    .fixedSize(horizontal:false,vertical:true)
            } else if let count = f.requiredCount {
                Text(input.count >= count ? (input.count == count ? "已选满，换牌请先取消一张":"请取消多选的牌") :
                     "从 \(f.options.count) 张里选 \(count) 张，点牌即可选择").captionPL()
                    .fixedSize(horizontal:false,vertical:true)
            } else {
                Text("已选 \(input.count)"+(f.allowsEmpty ? "  ·  无匹配可留空":"")).rolling(String(input.count)).captionPL()
            }
            Spacer(minLength:0)
            if canUseBoard {
                Button("仅用公共牌") { edit(publicCards) }.block(.link,small:true).fixedSize()
                    .help("用当前的五张公共牌替换选择")
            }
            if !input.isEmpty { Button("清空") { edit([]) }.block(.muted,small:true).fixedSize() }
        }.frame(minHeight:26)
    }
}
