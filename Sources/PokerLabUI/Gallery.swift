import SwiftUI
import Content
import Training

struct Gallery: View {
    @EnvironmentObject var app: Workspace
    @AppStorage("PL.compact") var compact = false
    @AppStorage("PL.zoom") var zoom = 1.0
    let width: CGFloat, height: CGFloat
    var body: some View {
        let count = compact ? (width/zoom > 1030 ? 6:3) : (width/zoom > 820 ? 3:2)
        let progress = app.courseProgress
        let ordered = app.course.levels
        let next = progress.suggestion(in:ordered)
        let h:CGFloat = min(275,max(152,(height-108-175*CGFloat(zoom))/2))
        let factor:CGFloat = min((width/CGFloat(count)-19)/290,compact ? 0.61:h/216)
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:16) {
                Caption("已练  \(progress.count(in:ordered)) / \(ordered.count) 关")
                Spacer(minLength:2)
                if let item = next {
                    let draft = progress.draft(for:item.id) != nil
                    let verb = draft ? "继续练习":progress.practiced.isEmpty ? "开始学习":"接着学"
                    Button { app.openLesson(item) } label: {
                        HStack(spacing:12) {
                            Text(verb).type(13,.medium)
                            Caption(item.id)
                            if width/zoom >= 745 { Text(item.title).type(14,.medium) }
                            Image(systemName:"arrow.right").font(.system(size:14))
                        }.padding(.vertical,10).contentShape(Rectangle())
                    }.responsive(.link).help(verb+" "+item.title)
                } else {
                    Button("查看学习进度 →") { app.go(.progress) }.block(.link)
                }
            }.frame(height:54)
            Hairline()
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:18),count:count),spacing:26) {
                ForEach(Array(app.course.areas.enumerated()),id:\.element.id) { i,a in
                    let group = app.course.areaLevels(a.id)
                    GalleryEntry(number:i,area:a,count:group.count,topics:app.course.topics(in:a.id).count,practiced:progress.count(in:group),
                                 scale:factor)
                }
            }.padding(.vertical,12).frame(maxWidth:.infinity,minHeight:max(380,height-87),alignment:.center)
        }
    }
}

private struct GalleryEntry: View {
    @EnvironmentObject var app: Workspace
    @Environment(\.pokerMotion) var motion
    @State private var hover = false
    @State private var pointer = CGPoint.zero
    let number: Int, area: Area, count: Int, topics:Int, practiced:Int, scale: CGFloat
    @AppStorage("PL.compact") private var compact = false
    private var focus:String {
        switch area.id {
        case "A": return "比牌力、数补牌、算跟注收益"
        case "B": return "按位置选牌，面对加注做决定"
        case "C": return "从翻牌到河牌，决定何时下注"
        case "D": return "求混合频率，读懂策略报告"
        case "E": return "识别对手偏差，判断何时调整"
        case "F": return "拆分边池，复盘一手完整牌局"
        default: return area.goal
        }
    }
    var body: some View {
        Button { app.openArea(area.id) } label: {
            VStack(spacing:7) {
                ObjectArt(index:number,progress:hover && motion ? 1 : 0,
                          x:motion ? pointer.x : 0,y:motion ? pointer.y : 0)
                    .frame(width:290,height:216)
                    .scaleEffect(scale)
                    .frame(width:290*scale,height:216*scale)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                HStack(spacing:10) { Caption(area.id); Text(area.title).type(16,.medium) }
                if !compact { Text(focus).type(13).foregroundStyle(Color.quiet).multilineTextAlignment(.center) }
                Caption(practiced == 0 ? "\(topics) 专题  /  \(count) 关":"已练 \(practiced) / \(count) 关")
            }.contentShape(Rectangle())
        }
        .responsive(.object)
        // The hit box is fixed. Artwork can move under a stationary pointer
        // without generating a spurious exit/enter pair or moving its label.
        .onContinuousHover { phase in
            guard motion else { return }
            switch phase {
            case .active(let point):
                let x = min(1,max(-1,(point.x/scale-145)/116))
                let y = min(1,max(-1,(point.y/scale-108)/98))
                if !hover {
                    withAnimation(.spring(duration:0.56,bounce:0.12)) { hover = true }
                }
                if abs(pointer.x-x)>0.002 || abs(pointer.y-y)>0.002 {
                    withAnimation(.interactiveSpring(response:0.21,dampingFraction:0.86)) { pointer = CGPoint(x:x,y:y) }
                }
            case .ended:
                withAnimation(.spring(duration:0.43,bounce:0.08)) { hover = false; pointer = .zero }
            }
        }
        .onChange(of:motion) { _,_ in hover = false; pointer = .zero }
        .accessibilityLabel("\(area.title)，"+focus+"，已练 \(practiced) / \(count) 关")
    }
}

/// Every frame is drawn from the same card, chip, and matrix primitives as
/// the resting catalog. Camera coordinates stay fixed when density changes.
struct ObjectArt: View, Animatable {
    let index: Int
    var progress: Double = 0
    var x: Double = 0, y: Double = 0
    var animatableData: AnimatablePair<Double,AnimatablePair<Double,Double>> {
        get { .init(progress,.init(x,y)) }
        set { progress = newValue.first; x = newValue.second.first; y = newValue.second.second }
    }
    private var p: Double { min(1,max(0,progress)) }
    private func ease(_ n: Double) -> Double {
        let t = min(1,max(0,n))
        return t*t*(3-2*t)
    }
    var body: some View {
        ZStack {
            switch index {
            case 0: chips
            case 1,2:
                ForEach(0..<(index == 1 ? 2:3),id:\.self) { i in
                    let pose = cardPose(i)
                    CardFace(index:pose.card,w:pose.width,inverted:index == 1,art:true)
                        .rotationEffect(.degrees(pose.angle))
                        .offset(x:pose.x,y:pose.y)
                }
            case 3: tiles
            case 4: dealer
            default: deck
            }
        }.frame(width:290,height:216)
    }

    struct GalleryCardPose {
        let card:Int, width:CGFloat, angle:Double, x:CGFloat, y:CGFloat
        init(card:Int,width:CGFloat,angle:Double,x:CGFloat,y:CGFloat) {
            self.card = card; self.width = width; self.angle = angle
            let extent = CardFootprint(width:width,height:width*1.4,stroke:0.8,degrees:angle)
            // Leave four points between the actual rim and each tile edge.
            let maxX = 145-extent.x-4, maxY = 108-extent.y-4
            self.x = min(maxX,max(-maxX,x))
            self.y = min(maxY,max(-maxY,y))
        }
    }

    func cardPose(_ i:Int) -> GalleryCardPose {
        let px = min(1,max(-1,x)), py = min(1,max(-1,y))
        if index == 1 {
            let side = i == 0 ? -1.0:1.0
            let lift = (1+side*px)*p
            return GalleryCardPose(card:i == 0 ? 12:45,width:105,
                angle:(i == 0 ? -13.0:11.0)+side*10*p+px*3*p,
                x:side*(29+36*p)+5*px*p,y:-(5*p+lift*6)+py*p*3)
        }
        let side = Double(i-1)
        let spread = ease((p-Double(i)*0.085)/0.83)
        let near = exp(-pow((px*1.35-side)*1.60,2))
        return GalleryCardPose(card:[50,32,6][i],width:77,
            angle:side*(5+8*spread)+3*px*p,x:side*(73+18*spread)+px*4*p,
            y:abs(side)*4-1-(9+20*near)*spread+3*p*py)
    }

    private var deck: some View {
        let cards = [27,14,41,3,30,6,20,47,9,36,24,12]
        return ZStack {
            ForEach(0..<12,id:\.self) { i in
                let j = Double(i), f = min(1,max(0,(j-5)/6))
                let a = ease((p-(11-j)*0.017)/0.813)
                let phi = (f-0.5)*1.06
                let near = exp(-pow((x*1.15-sin(phi)*1.67)*4.2,2))
                let radius = 128+near*10.5
                let dx = (j*0.86-5)*(1-a) + (sin(phi)*radius+x*3)*a
                let dy = (10-j*1.78)*(1-a) + (128-cos(phi)*radius-7+y*3)*a
                CardFace(index:cards[i],w:101)
                    .scaleEffect(1-a*0.12)
                    .rotationEffect(.radians(phi*a))
                    .offset(x:dx,y:dy)
            }
        }.rotationEffect(.degrees(-13*(1-p)+x*3*p))
    }

    /// The largest chip silhouette is 145 × 63 pt including its rim.
    /// Clamp spring overshoot, center the separated piles and keep a visible
    /// margin inside the fixed 290 × 216 hit region, even at the far corners.
    func chipPose(_ i: Int) -> (center: CGPoint, spin: Double) {
        let right = i >= 6
        let travel = right ? ease((p-Double(i-6)*0.073)/0.85) : ease(p)
        let px = min(1,max(-1,x)), py = min(1,max(-1,y))
        let xx = (right ? 65.0 : -65.0)*travel+px*3*p
        let level = 48-12.0*Double(i)
        let arc = right ? 84*travel-39*sin(Double.pi*travel) : -5*travel
        let yy = level+arc+py*4*p
        return (CGPoint(x:xx,y:yy),Double(i)*5+(right ? 44*travel : -13*travel)+7*p*px)
    }
    private static let faceMarks: Path = {
        var path = Path()
        for j in 0..<14 {
            let angle = Double(j)*Double.pi/7
            path.addRect(CGRect(x:-6,y:-71,width:12,height:12),transform:CGAffineTransform(rotationAngle:angle))
        }
        return path
    }()
    private var chips: some View {
        Canvas { context,size in
            context.translateBy(x:size.width/2,y:size.height/2)
            let stamp = context.resolve(Text("100").font(.system(size:37,weight:.semibold)).foregroundStyle(.white))
            for i in 0..<9 {
                let pose = chipPose(i)
                var chip = context
                chip.translateBy(x:pose.center.x,y:pose.center.y)
                drawChip(&chip,offset:pose.spin,stamp:stamp)
            }
        }
        // Give the renderer bleed without changing the grid or the pointer target.
        .frame(width:326,height:248)
        .frame(width:290,height:216)
    }
    private func drawChip(_ chip: inout GraphicsContext,offset: Double,stamp:GraphicsContext.ResolvedText) {
        let side = Color(white:0.075)
        let base = Path(ellipseIn:CGRect(x:-72,y:-16,width:144,height:52))
        chip.fill(base,with:.color(side))
        chip.fill(Path(CGRect(x:-72,y:0,width:144,height:10)),with:.color(side))
        var piece = Path()
        for j in 0..<14 {
            let angle = (Double(j)*360/14-offset)*Double.pi/180
            if cos(angle) > 0 {
                let a = angle-0.082, b = angle+0.082
                let left = CGPoint(x:72*sin(a),y:26*cos(a))
                let right = CGPoint(x:72*sin(b),y:26*cos(b))
                piece.move(to:left); piece.addLine(to:right)
                piece.addLine(to:CGPoint(x:right.x,y:right.y+9))
                piece.addLine(to:CGPoint(x:left.x,y:left.y+9))
                piece.closeSubpath()
            }
        }
        chip.fill(piece,with:.color(Color(white:0.78)))
        chip.stroke(Path(ellipseIn:CGRect(x:-72,y:-26,width:144,height:52)),with:.color(Color(white:0.11)),lineWidth:0.8)
        chip.scaleBy(x:1,y:0.36)
        chip.fill(Path(ellipseIn:CGRect(x:-72,y:-72,width:144,height:144)),with:.color(Color(white:0.115)))
        var patch = chip
        patch.rotate(by:.degrees(offset))
        patch.fill(Self.faceMarks,with:.color(Color(white:0.93)))
        for rad in [47.0,52] {
            chip.stroke(Path(ellipseIn:CGRect(x:-rad,y:-rad,width:rad*2,height:rad*2)),
                        with:.color(.white.opacity(rad == 47 ? 0.4 : 0.95)),lineWidth:1.2)
        }
        chip.rotate(by:.degrees(12*x*p))
        chip.draw(stamp,at:.zero)
    }

    private var tiles: some View {
        Canvas { context,size in
            for i in 0..<169 {
                let a = i%13, b = i/13
                let value = a == b ? 18 : a > b ? (a+b < 13 ? 44 : 145) : (a+b < 7 ? 69 : a+b < 13 ? 158 : 225)
                let u = Double(a-6), v = Double(b-6)
                let distance = hypot(u-x*8,v-y*8)
                let near = exp(-distance*distance/6.5)
                let wave = sin(max(0,min(1,p*1.6-hypot(u,v)*0.065))*Double.pi)
                let pitch = 12.0+1.35*p+wave
                let side = 10.8+1.4*p*near-wave*0.6
                let left = size.width/2+u*pitch-side/2
                let top = size.height/2+v*pitch-side/2-6.0*wave-2.5*p*near
                let hue = Double(value)*(1-0.78*p*near)
                context.fill(Path(CGRect(x:left,y:top,width:side,height:side)),with:.color(Color.neutral(hue,255-hue)))
            }
        }
    }
    private var dealer: some View {
        ZStack {
            Ellipse().fill(.black).frame(width:168,height:158).offset(y:8+2*p)
            Ellipse().fill(Color(white:0.115)).frame(width:168,height:158)
            Ellipse().stroke(Color(white:0.33)).frame(width:152,height:142)
            Ellipse().stroke(.black).frame(width:144,height:134)
            ZStack {
                Canvas { context,size in
                    context.translateBy(x:size.width/2,y:size.height/2)
                    context.rotate(by:.degrees(p*(67+x*22)))
                    for j in 0..<60 {
                        context.rotate(by:.degrees(6))
                        context.fill(Path(CGRect(x:-0.5,y:-68,width:1,height:j%5 == 0 ? 7 : 3)),with:.color(Color(white:0.78)))
                    }
                }.frame(width:150,height:150)
                Text("DEALER").font(.system(size:27,weight:.bold)).tracking(0.6).foregroundStyle(.white)
                    .rotationEffect(.degrees(9*sin(Double.pi*p)+x*7*p))
            }.scaleEffect(x:1,y:0.94)
        }
        .scaleEffect(x:1+0.035*p,y:1+p*(0.018+y*0.06))
        .rotationEffect(.degrees(p*x*3))
        .offset(x:x*12*p,y:(y*9-9)*p)
    }
}
