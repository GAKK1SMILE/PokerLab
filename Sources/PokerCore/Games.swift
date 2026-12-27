import Foundation

/// A two-row zero-sum game. The row player maximizes a lower envelope
/// of straight lines, so endpoints and pairwise intersections suffice.
public struct ZeroSum: Hashable, Sendable {
    public let top: [Double], bottom: [Double]
    public init(_ top: [Double],_ bottom: [Double]) throws {
        guard top.count == bottom.count, !top.isEmpty, (top+bottom).allSatisfy(\.isFinite) else { throw LabError("收益表尺寸不一致") }
        self.top = top; self.bottom = bottom
    }
    public func columns(at x: Double) -> [Double] {
        top.indices.map { x*top[$0]+(1-x)*bottom[$0] }
    }
    public func guarantee(_ x: Double) -> Double { columns(at:x).min()! }
    public var optimum: (value:Double, x:Double) {
        var points = [0.0,1.0]
        for i in top.indices {
            for j in (i+1)..<top.count {
                let den = top[i]-bottom[i]-top[j]+bottom[j]
                if abs(den) > 1e-12 {
                    let x = (bottom[j]-bottom[i])/den
                    if (0...1).contains(x) { points.append(x) }
                }
            }
        }
        return points.map { (guarantee($0),$0) }.max { $0.0 < $1.0 }!
    }
    public enum Indifference: Sendable, Equatable { case every, none, at(Double) }
    /// Probability of column 0 making the row player indifferent.
    public var indifferent: Indifference {
        guard top.count == 2 else { return .none }
        let d0 = top[0]-bottom[0], d1 = top[1]-bottom[1]
        if abs(d0-d1) < 1e-12 { return abs(d0) < 1e-12 ? .every : .none }
        let y = -d1/(d0-d1)
        return (0...1).contains(y) ? .at(y) : .none
    }
    public func rows(at y: Double) -> [Double] {
        [top,bottom].map { y*$0[0]+(1-y)*$0[1] }
    }
    public var minimizer: Double {
        var points = [0.0,1.0]
        if case .at(let y) = indifferent { points.append(y) }
        return points.min { rows(at:$0).max()! < rows(at:$1).max()! }!
    }
    public func deviations(_ x: Double,_ y: Double) -> (ev:Double,row:Double,column:Double) {
        let v = rows(at:y), ev = v[0]*x+v[1]*(1-x)
        return (ev,max(0,v.max()!-ev),max(0,ev-guarantee(x)))
    }
    public func regret(history: [Int]) -> (totals: [Double],next:Double,mean:Double) {
        var cumulative = [0.0,0.0], weight = 0.5, sum = 0.0
        for j in history {
            sum += weight
            let ev = columns(at:weight)[j]
            cumulative[0] += top[j]-ev
            cumulative[1] += bottom[j]-ev
            let positive = cumulative.map { max(0,$0) }
            weight = positive[0]+positive[1] > 0 ? positive[0]/(positive[0]+positive[1]) : 0.5
        }
        return (cumulative,weight,history.isEmpty ? 0.5 : sum/Double(history.count))
    }
}
