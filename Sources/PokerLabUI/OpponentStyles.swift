import SwiftUI
import PokerCore
import Training

/// Each fixed opponent remembers both its selected profile and its last
/// custom settings when temporarily switched to one of the five presets.
struct TablePreferences: Codable {
    private static let key = "PL.opponentStyles"
    private(set) var profiles = SixMaxProfile.defaults
    private(set) var customized = [Int:SixMaxProfile]()

    mutating func assign(_ value:SixMaxProfile,to player:Int) {
        profiles[player-1] = value
        if value.preset == nil { customized[player] = value }
    }
    static func load(_ defaults:UserDefaults?) -> Self {
        guard let data = defaults?.data(forKey:key),
              let value = try? JSONDecoder().decode(Self.self,from:data),
              value.profiles.count == 5 else { return Self() }
        return value
    }
    func save(_ defaults:UserDefaults?) {
        if let data = try? JSONEncoder().encode(self) { defaults?.set(data,forKey:Self.key) }
    }
}

struct OpponentAnchors: PreferenceKey {
    static var defaultValue: [Int:Anchor<CGRect>] { [:] }
    static func reduce(value:inout [Int:Anchor<CGRect>],nextValue:()->[Int:Anchor<CGRect>]) {
        value.merge(nextValue(),uniquingKeysWith:{ _,new in new })
    }
}

struct OpponentStyleTag: View {
    @EnvironmentObject private var model: SixMaxModel
    @Environment(\.pokerMotion) private var motion
    @State private var hover = false
    let profile: SixMaxProfile
    let player: Int
    let scale: CGFloat
    let inverted: Bool

    var body: some View {
        let next = model.preferences.profiles[player-1]
        let open = model.panel == .style(player) || model.panel == .custom(player)
        let queued = next != profile
        if model.replayStep != nil {
            Text(profile.label).help(profile.summary)
        } else {
            Button { model.openPanel(.style(player)) } label: {
                HStack(spacing:3*scale) {
                    Text(profile.label).lineLimit(1).minimumScaleFactor(0.65)
                        .font(.system(size:11.5*scale,weight:.medium))
                    Image(systemName:queued ? "clock" : "chevron.down")
                        .font(.system(size:(queued ? 10 : 8)*scale,weight:.medium))
                        .rotationEffect(.degrees(open && !queued ? 180 : 0))
                }
                .padding(.horizontal,4*scale).padding(.vertical,2*scale)
                .background(RoundedRectangle(cornerRadius:3).fill(Color.primary.opacity(open || hover ? 0.085 : 0)))
                .overlay(RoundedRectangle(cornerRadius:3)
                    .stroke((inverted ? Color.paper : Color.ink).opacity(hover || queued || open ? 0.86 : 0.3),lineWidth:0.8))
                .contentShape(Rectangle())
            }.responsive(.cell)
                .anchorPreference(key:OpponentAnchors.self,value:.bounds) { [player:$0] }
                .animation(motion ? .easeOut(duration:0.16) : nil,value:open)
                .onHover { hover = $0 }
                .help(queued ? "本手\(profile.label)，下一手换为\(next.label)" : profile.summary+"。点按切换风格")
                .accessibilityLabel("切换对手 \(player) 的风格，当前\(profile.label)" + (queued ? "，下一手\(next.label)" : ""))
        }
    }
}

struct OpponentMenu: View {
    @ObservedObject var model: SixMaxModel
    let player: Int
    @AppStorage("PL.zoom") private var zoom = 1.0
    private var saved: [SixMaxProfile] {
        let custom = model.preferences.customized
        var items = [SixMaxProfile]()
        for id in [player] + (1...5).filter({ $0 != player }) {
            if let item = custom[id], (id == player || !item.name.isEmpty), !items.contains(item) {
                items.append(item)
            }
        }
        return items
    }

    var body: some View {
        let profile = model.preferences.profiles[player-1]
        VStack(alignment:.leading,spacing:4) {
            HStack {
                if let game = model.session {
                    let pos = ActionLedger.seats[game.seat(for:player)]
                    Text(pos + (model.canAdjustNow ? " · 风格" : " · 下手生效")).captionPL()
                }
                Spacer()
                CloseTablePanel { model.closePanel() }
            }.padding(.horizontal,8)
            ForEach(SixMaxStyle.allCases,id:\.self) { style in
                choice(style.rawValue, selected:profile.preset == style) {
                    model.setStyle(SixMaxProfile(style),player:player)
                }.help(style.summary)
            }
            Hairline().padding(.vertical,3)
            ForEach(saved,id:\.self) { item in
                choice(item.name.isEmpty ? "已存自定" : item.label, selected:profile == item) {
                    model.setStyle(item,player:player)
                }.help(item.summary)
            }
            choice(profile.preset == nil ? "编辑自定义" : "自定义",selected:false,editor:true) {
                model.openPanel(.custom(player))
            }
        }.padding(9).frame(width:170 * zoom).tablePanel()
    }

    func choice(_ title:String,selected:Bool,editor:Bool = false,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:7) {
                Text(title).type(13,selected ? .semibold : .regular).lineLimit(1)
                Spacer(minLength:3)
                if selected { Image(systemName:"checkmark").font(.system(size:11,weight:.semibold)) }
                if editor { Image(systemName:"slider.horizontal.3").font(.system(size:12)) }
            }.padding(.horizontal,9).padding(.vertical,6)
                .foregroundStyle(selected ? Color.paper : Color.ink)
                .background(RoundedRectangle(cornerRadius:3).fill(selected ? Color.ink : Color.clear))
                .contentShape(Rectangle())
        }.responsive(.row).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CustomOpponent: View {
    @ObservedObject var model: SixMaxModel
    let player: Int
    @State private var name: String
    @State private var width: Double
    @State private var aggression: Double
    @State private var bluff: Double
    @AppStorage("PL.zoom") private var zoom = 1.0

    init(model:SixMaxModel,player:Int) {
        self.model = model
        self.player = player
        let initial = model.preferences.customized[player] ?? model.preferences.profiles[player-1]
        _name = State(initialValue:initial.name)
        _width = State(initialValue:Double(initial.width))
        _aggression = State(initialValue:Double(initial.aggression))
        _bluff = State(initialValue:Double(initial.bluff))
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button { model.openPanel(.style(player)) } label: {
                    Label("自定义",systemImage:"chevron.left").type(15,.semibold)
                }.responsive(.link)
                Spacer()
                CloseTablePanel { model.closePanel() }
            }
            TextField("名称（可选，最多 6 个字）",text:$name)
                .lineBox().accessibilityLabel("风格名称")
                .onChange(of:name) { _,s in if s.count > 6 { name = String(s.prefix(6)) } }
            slider("入池宽度",$width,range:50...180)
            slider("进攻倾向",$aggression)
            slider("诈唬倾向",$bluff)
            Text("入池宽度以各位置常规范围为 100%。进攻和诈唬还会参考牌力与价格。命名后可给其他对手选用。")
                .captionPL().lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            HStack {
                Caption(model.canAdjustNow ? "本手生效" : "下一手生效")
                Spacer()
                Button("应用") {
                    model.setStyle(SixMaxProfile(width:Int(width),aggression:Int(aggression),bluff:Int(bluff),name:name),player:player)
                }.block(.dark,small:true)
            }
        }.padding(18).frame(width:280*zoom).tablePanel()
    }

    func slider(_ label:String,_ binding:Binding<Double>,range:ClosedRange<Double> = 0...100) -> some View {
        VStack(spacing:4) {
            HStack {
                Text(label).type(13,.medium)
                Spacer()
                Text("\(Int(binding.wrappedValue))%").type(13,.medium,mono:true)
            }
            Slider(value:Binding(get:{ binding.wrappedValue },set:{ binding.wrappedValue = $0.rounded() }),in:range)
                .controlSize(.small).accessibilityLabel(label).accessibilityValue("\(Int(binding.wrappedValue))%")
        }
    }
}
