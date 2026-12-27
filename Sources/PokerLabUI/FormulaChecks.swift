#if DEBUG
import SwiftUI
import PokerCore
import ImageIO
import UniformTypeIdentifiers

/// Uses exactly the same fixed-size row for the definition, hover and pin
/// states. An entry or exit must not move any neighboring formula.
private struct ProofRows: View {
    let values: FormulaValues, index: Int
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("计算过程与假设").type(15,.medium)
                Spacer()
                Image(systemName:"minus").font(.system(size:12))
            }
            HStack {
                Text("悬停查看代入过程，点击固定").captionPL()
                Spacer()
                Text(index == 4 ? "还原公式" : "全部代入").type(13,.medium)
            }
            VStack(spacing:0) {
                ForEach(FormulaStep.allCases) { step in
                    if step != .equity { Hairline() }
                    FormulaRow(step:step,values:values,revealed:index == 4 || index == step.id,pinned:index == 4)
                }
            }
            Hairline()
        }
        .padding(20)
        .frame(width:495)
        .background(Color.white)
        .foregroundStyle(Color.ink)
        .environment(\.colorScheme,.light)
    }
}

@MainActor enum FormulaChecks {
    /// Layout regression: look for the first actual ink in the variable
    /// and equality columns in both views, so a trailing frame cannot pass.
    private static func checkColumns(_ values: FormulaValues) throws {
        let first = FormulaMetrics.inset + FormulaMetrics.label
        let equals = first + FormulaMetrics.symbol + FormulaMetrics.gap
        var cases = 0
        for width: CGFloat in [355,455,560] {
            for step in FormulaStep.allCases {
                var restingHeight = 0
                for reveal in [false,true] {
                    let view = FormulaRow(step:step,values:values,revealed:reveal,pinned:reveal)
                        .frame(width:width).background(Color.white)
                        .environment(\.colorScheme,.light)
                    let renderer = ImageRenderer(content:view)
                    renderer.scale = 2
                    guard let image = renderer.cgImage else { throw LabError("无法渲染公式") }
                    let bitmap = NSBitmapImageRep(cgImage:image)
                    if reveal {
                        guard image.height == restingHeight else { throw LabError("代入状态改变了行高") }
                    } else { restingHeight = image.height }
                    func hasInk(at anchor: CGFloat) -> Bool {
                        let x0 = Int(anchor*2)
                        for x in x0..<(x0+9) {
                            for y in 10..<(image.height-10) {
                                guard let color = bitmap.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB) else { continue }
                                if color.redComponent < 0.23 && color.alphaComponent > 0.65 { return true }
                            }
                        }
                        return false
                    }
                    guard hasInk(at:first),hasInk(at:equals) else {
                        throw LabError("公式列未对齐 \(step.title) · \(width) pt · \(reveal)")
                    }
                    cases += 1
                }
            }
        }
        print("FORMULA COLUMNS",cases)
    }

    static func draw(_ root: URL) throws {
        let deal = Deal(seed:1434985350), odds = try Odds.calculate(deal.signature)
        guard odds.counts.values == [496,1,493] else { throw LabError("牌面回归输入不符") }
        let v = FormulaValues(odds:odds,p:odds.price(pot:deal.pot,bet:deal.bet))
        try checkColumns(v)
        let sample = Deal(seed:3270699,mode:.any,stage:0)
        let simulated = try Odds.calculate(sample.signature)
        try checkColumns(FormulaValues(odds:simulated,p:simulated.price(pot:sample.pot,bet:sample.bet)))
        var height: Int?
        let url = root.appendingPathComponent("formula.gif") as CFURL
        guard let gif = CGImageDestinationCreateWithURL(url,UTType.gif.identifier as CFString,6,nil) else { throw LabError("动图初始化失败") }
        CGImageDestinationSetProperties(gif,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for state in -1...4 {
            let r = ImageRenderer(content:ProofRows(values:v,index:state))
            r.scale = 2
            guard let cg = r.cgImage else { throw LabError("公式渲染失败") }
            guard height == nil || height == cg.height else { throw LabError("切换公式时高度发生了变化") }
            height = cg.height
            let png = NSBitmapImageRep(cgImage:cg)
            try png.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("formula-\(state).png"))
            let delay = state < 0 ? 2.2 : state < 4 ? 1.25 : 1.75
            CGImageDestinationAddImage(gif,cg,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(gif) else { throw LabError("未能保存公式预览") }
        print("FORMULA LAYOUT",height ?? 0)
    }
}
#endif
