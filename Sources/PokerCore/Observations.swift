import Foundation

/// Sample-only mode never reads the fixed fold rate after generating
/// the observations. Its conclusion depends exclusively on the interval.
public struct FoldStudy: Sendable {
    public enum Evidence: String, CaseIterable, Sendable {
        case profitable = "全区间盈利", insufficient = "证据不足", losing = "全区间亏损"
    }
    public let n: Int, folds: Int
    public let interval: ClosedRange<Double>
    public let threshold: Double
    public let ev: ClosedRange<Double>
    public var evidence: Evidence {
        if ev.lowerBound > 1e-9 { return .profitable }
        if ev.upperBound < -1e-9 { return .losing }
        return .insufficient
    }
    public init?(n: Int,folds: Int,pot: Double,bet: Double) {
        guard pot > 0, bet > 0, let bounds = MathModel.wilson(folds,n) else { return nil }
        self.n = n; self.folds = folds; interval = bounds; threshold = bet/(pot+bet)
        ev = MathModel.bluff(pot,bet,bounds.lowerBound)...MathModel.bluff(pot,bet,bounds.upperBound)
    }
}

public extension Polar {
    func history(n: Int,seed: UInt32) -> FoldStudy? {
        guard (1...100_000).contains(n) else { return nil }
        var source = DealRandom(seed)
        let folds = (0..<n).reduce(0) { count,_ in count+(source.unit() < foldRate ? 1 : 0) }
        return FoldStudy(n:n,folds:folds,pot:pot,bet:bet)
    }
    var counter: Self {
        var result = self
        if abs(catchEV) > 1e-9 { result.foldRate = catchEV > 0 ? 0 : 1 }
        return result
    }
}
