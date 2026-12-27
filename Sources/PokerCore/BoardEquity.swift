import Foundation

extension Odds {
    /// Uniform, unconstrained opponent after the flop. For a given set of
    /// missing cards the opponent plays the same seven-card hand whichever
    /// two are their hole cards. Score that union once, then visit each
    /// assignment. All weights here are integer ones. Ranges and blocked
    /// candidates go through the ordered, weighted enumerator instead.
    static func publicBoard(hero:Int,board:Int,unseen:[Int],street:Int,
                            cancelled:()->Bool) throws -> Odds {
        let n = unseen.count, bits = unseen.map { 1 << $0 }
        let base = hero | board
        var result = Counts(), categories = [Double](repeating:0,count:9)
        var next = [Counts](repeating:Counts(),count:52)
        let opponents = n*(n-1)/2
        switch street {
        case 3:
            // 47 choose 4 unions. Each has six choices for the two
            // community cards, each of which can arrive first.
            var scores = [Int](repeating:0,count:n*n)
            let repetitions = Double((n-2)*(n-3)/2)
            for i in 0..<(n-1) {
                let first = base | bits[i]
                for j in (i+1)..<n {
                    let value = Rank.score(first | bits[j])
                    scores[i*n+j] = value
                    categories[value/1_000_000] += repetitions
                }
            }
            @inline(__always) func pair(_ i:Int,_ j:Int,_ rival:Int) {
                let delta = scores[i*n+j]-rival
                result.add(delta,1)
                next[unseen[i]].add(delta,1)
                next[unseen[j]].add(delta,1)
            }
            for i in 0..<(n-3) {
                for j in (i+1)..<(n-2) {
                    if cancelled() { throw CancellationError() }
                    let first = board | bits[i] | bits[j]
                    for k in (j+1)..<(n-1) {
                        let three = first | bits[k]
                        for l in (k+1)..<n {
                            let rival = Rank.score(three | bits[l])
                            pair(i,j,rival); pair(i,k,rival); pair(i,l,rival)
                            pair(j,k,rival); pair(j,l,rival); pair(k,l,rival)
                        }
                    }
                }
            }
        case 4:
            let scores = bits.map { Rank.score(base | $0) }
            let repetitions = Double((n-1)*(n-2)/2)
            for score in scores { categories[score/1_000_000] += repetitions }
            @inline(__always) func single(_ i:Int,_ rival:Int) {
                let delta = scores[i]-rival
                result.add(delta,1)
                next[unseen[i]].add(delta,1)
            }
            for i in 0..<(n-2) {
                if cancelled() { throw CancellationError() }
                for j in (i+1)..<(n-1) {
                    let first = board | bits[i] | bits[j]
                    for k in (j+1)..<n {
                        let rival = Rank.score(first | bits[k])
                        single(i,rival); single(j,rival); single(k,rival)
                    }
                }
            }
        case 5:
            let score = Rank.score(base)
            categories[score/1_000_000] = Double(opponents)
            for i in 0..<(n-1) {
                if cancelled() { throw CancellationError() }
                let first = board | bits[i]
                for j in (i+1)..<n { result.add(score-Rank.score(first | bits[j]),1) }
            }
        default: throw LabError("公共牌数量不合法")
        }
        return Odds(counts:result,categories:categories,next:next,opponents:opponents,trials:Int(result.total),exact:true)
    }
}
