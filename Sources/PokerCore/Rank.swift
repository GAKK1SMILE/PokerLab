import Foundation

/// A 52-bit mask and a small lookup table, valid for five to seven distinct cards.
/// Category is the millions digit. The remaining base-13 digits encode tie breakers.
public enum Rank {
    private struct Lookup {
        // At most 13², 13³ and 13⁵ possible kicker codes. Keeping
        // this table compact reduces cache pressure in long simulations.
        var flush: UInt32 = 0, five: UInt32 = 0
        var three: UInt16 = 0
        var two: UInt8 = 0, straight: UInt8 = 0
        init(_ m: Int) {
            guard m != 0 else { return }
            var rest = m, digits = 0
            for n in 1...5 {
                guard rest != 0 else { return }
                let r = Rank.top(rest)
                rest ^= 1 << r
                digits = digits * 13 + r
                if n == 2 { two = UInt8(digits) }
                if n == 3 { three = UInt16(digits) }
            }
            five = UInt32(digits)
            let adj = m & (m << 1), run = adj & (adj << 2) & (m << 4)
            straight = run != 0 ? UInt8(Rank.top(run)) : (m & 0x100f == 0x100f ? 3 : 0)
            flush = straight == 0 ? 5_000_000 + five : 8_000_000 + UInt32(straight)
        }
    }
    private static let table = (0..<8192).map(Lookup.init)
    @inline(__always) private static func top(_ n: Int) -> Int { Int.bitWidth - 1 - n.leadingZeroBitCount }
    @inline(__always) static func score(_ mask: Int) -> Int {
        let a = mask & 8191, b = (mask >> 13) & 8191, c = (mask >> 26) & 8191, d = (mask >> 39) & 8191
        let flush = table[a].flush | table[b].flush | table[c].flush | table[d].flush
        if flush != 0 { return Int(flush) }
        let ab = a | b, cd = c | d, ranks = ab | cd, p = a & b, q = c & d
        let quads = p & q
        if quads > 0 { return 7_000_000 + top(quads) * 13 + top(ranks ^ quads) }
        let pairs = p | q | (ab & cd), trips = (p & cd) | (q & ab)
        if trips > 0 {
            let t = top(trips), rest = pairs ^ (1 << t)
            if rest != 0 { return 6_000_000 + t * 13 + top(rest) }
            if table[ranks].straight > 0 { return 4_000_000 + Int(table[ranks].straight) }
            return 3_000_000 + 169 * t + Int(table[ranks ^ (1 << t)].two)
        }
        if table[ranks].straight > 0 { return 4_000_000 + Int(table[ranks].straight) }
        if pairs == 0 { return Int(table[ranks].five) }
        let first = top(pairs), rest = pairs ^ (1 << first)
        if rest == 0 { return 1_000_000 + first * 2197 + Int(table[ranks ^ pairs].three) }
        return 2_000_000 + 13 * Int(table[pairs].two) + top(ranks ^ (1 << first) ^ (1 << top(rest)))
    }
    static func mask(_ cards: [Int]) -> Int { cards.reduce(0) { $0 | (1 << $1) } }
    public static func evaluate(_ cards: [Int]) throws -> Int {
        try Cards.validate(cards)
        guard (5...7).contains(cards.count) else { throw LabError("比较牌力需 5 至 7 张牌") }
        return score(mask(cards))
    }
    public static func bestFive(_ cards: [Int]) throws -> [[Int]] {
        let s = try evaluate(cards)
        return Cards.selections(cards,5).filter { score(mask($0)) == s }
    }
    public static func made(_ cards: [Int]) -> (straight: Bool, flush: Bool) {
        let m = cards.reduce(0) { $0 | (1 << ($1 % 13)) }
        let flush = (0..<4).contains { s in cards.filter { $0/13 == s }.count >= 5 }
        return (table[m].straight > 0, flush)
    }
    public static func outs(_ cards: [Int], dead: [Int] = []) throws -> (straight: Set<Int>, flush: Set<Int>) {
        try Cards.validate(cards + dead)
        var s = Set<Int>(), f = Set<Int>()
        for c in Cards.remaining(cards+dead) {
            let flags = made(cards+[c])
            if flags.straight { s.insert(c) }
            if flags.flush { f.insert(c) }
        }
        return (s,f)
    }
}
