import SwiftUI

private struct MotionKey: EnvironmentKey {
    static let defaultValue = true
}
extension EnvironmentValues {
    var pokerMotion: Bool {
        get { self[MotionKey.self] }
        set { self[MotionKey.self] = newValue }
    }
}

struct MotionPolicy: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("PL.motion") private var requested = true
    func body(content: Content) -> some View {
        let on = requested && !reduce
        content.environment(\.pokerMotion,on)
            .transaction { t in if !on { t.animation = nil; t.disablesAnimations = true } }
    }
}

enum ResponseKind {
    case button, link, cell, row, card, icon, object
    var contraction: CGFloat {
        switch self {
        case .row: return 0.994
        case .link,.object: return 0.97
        case .cell,.icon: return 0.88
        case .card: return 0.95
        case .button: return 0.957
        }
    }
    var amount: CGFloat {
        switch self {
        case .object,.card: return 2
        case .row: return 0
        case .button,.cell,.icon,.link: return 1
        }
    }
}

/// All motion is local to a view. It never schedules a submission, changes
/// randomness, or postpones a new decision while a transition is running.
struct PressFeedback: ViewModifier {
    let pressed: Bool
    let kind: ResponseKind
    @Environment(\.pokerMotion) private var animate
    @Environment(\.isEnabled) private var enabled
    @State private var over = false
    @State private var wave = 1.0
    func body(content: Content) -> some View {
        let down = pressed && enabled
        let hover = over && enabled && !down
        content
            .background {
                if kind == .link || kind == .row || kind == .icon {
                    RoundedRectangle(cornerRadius:3).fill(Color.ink.opacity(hover ? 0.046 : 0))
                        .padding(.horizontal,kind == .row ? -8 : -5)
                }
            }
            .overlay {
                if animate && (kind == .button || kind == .cell || kind == .icon) {
                    RoundedRectangle(cornerRadius:kind == .icon ? 14 : 4)
                        .stroke(Color.ink.opacity(0.36*(1-wave)),lineWidth:1)
                        .padding(kind == .cell ? 0.5+(1-wave)*3 : -wave*7)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .opacity(!enabled ? 0.36 : down ? 0.74 : 1)
            .scaleEffect(animate && down ? kind.contraction : 1,anchor:.center)
            .offset(y:animate ? down ? kind.amount : hover && kind == .button ? -1 : 0 : 0)
            .animation(animate ? (down ? .easeOut(duration:0.075) : .spring(duration:0.30,bounce:0.32)) : nil,value:down)
            .animation(animate ? .easeOut(duration:0.14) : nil,value:hover)
            .onHover { over = $0 }
            .onChange(of:down) { before,after in
                guard animate, enabled, before && !after else { return }
                var off = Transaction(animation:nil)
                off.disablesAnimations = true
                withTransaction(off) { wave = 0 }
                withAnimation(.easeOut(duration:0.35)) { wave = 1 }
            }
    }
}

struct TouchStyle: ButtonStyle {
    var kind: ResponseKind = .row
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PressFeedback(pressed:configuration.isPressed,kind:kind))
    }
}

enum Entrance {
    case card, feedback, frame, screen, marker
}
struct EnterView: ViewModifier {
    @Environment(\.pokerMotion) private var motion
    @State private var ready = false
    let kind: Entrance
    let delay: Double
    func body(content: Content) -> some View {
        let visible = ready || !motion
        let card = kind == .card
        let sign = Int((delay*1000).rounded()) % 2 == 0 ? 1.0 : -1.0
        content
            .opacity(visible ? 1 : card || kind == .marker ? 0 : 0.35)
            .scaleEffect(visible ? 1 : card ? 0.90 : kind == .marker ? 0.50 : 1)
            .rotationEffect(.degrees(!visible && card ? sign*4.5 : 0),anchor:.bottom)
            .scaleEffect(x:!visible && card ? 0.47 : 1,y:1,anchor:.leading)
            .offset(x:visible ? 0 : card ? -11 : kind == .frame ? 14 : 0,
                    y:visible ? 0 : card ? -16 : kind == .feedback ? 11 : kind == .screen ? 6 : 0)
            .onAppear {
                guard !ready else { return }
                guard motion else { ready = true; return }
                let animation = card ? Animation.spring(duration:0.39,bounce:0.16) :
                    kind == .marker ? .spring(duration:0.40,bounce:0.38) : .easeOut(duration:0.23)
                withAnimation(animation.delay(delay)) { ready = true }
            }
    }
}
private struct ValueChange: ViewModifier {
    @Environment(\.pokerMotion) private var motion
    let value: String
    func body(content: Content) -> some View {
        content.contentTransition(motion ? .numericText() : .identity)
            .animation(motion ? .easeInOut(duration:0.26) : nil,value:value)
    }
}
extension View {
    func responsive(_ type: ResponseKind = .row) -> some View { buttonStyle(TouchStyle(kind:type)) }
    func entrance(_ kind: Entrance,delay: Double = 0) -> some View { modifier(EnterView(kind:kind,delay:delay)) }
    func rolling(_ value: String) -> some View { modifier(ValueChange(value:value)) }
}

struct ReplayProgress: View {
    let total: Int, index: Int
    @Environment(\.pokerMotion) private var motion
    var body: some View {
        HStack(spacing:6) {
            ForEach(0..<total,id:\.self) { i in
                Rectangle().fill(Color.rule).frame(height:3)
                    .overlay(alignment:.leading) {
                        Rectangle().fill(Color.ink)
                            .scaleEffect(x:i <= index ? 1 : 0,y:1,anchor:.leading)
                            .animation(motion ? .easeInOut(duration:0.24) : nil,value:index)
                    }
            }
        }.accessibilityHidden(true)
    }
}
