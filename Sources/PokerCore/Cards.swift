import Foundation

public struct LabError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Mulberry32, matching the sample stream in the supplied offline prototype.
public struct DealRandom: Sendable {
    public private(set) var state: UInt32
    public init(_ seed: UInt32 = .random(in: .min ... .max)) { state = seed }
    public mutating func next() -> UInt32 {
        state &+= 0x6d2b79f5
        var z = state
        z = (z ^ (z >> 15)) &* (z | 1)
        z ^= z &+ ((z ^ (z >> 7)) &* (z | 61))
        return z ^ (z >> 14)
    }
    public mutating func unit() -> Double { Double(next()) / 4294967296 }
    public mutating func index(_ n: Int) -> Int { Int(unit() * Double(n)) }
    public mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + index(r.count) }
    public mutating func pick<T>(_ a: [T]) -> T { a[index(a.count)] }
    public mutating func sample<T>(_ choices: [T], _ n: Int) -> [T] {
        precondition(n >= 0 && n <= choices.count)
        var a = choices
        for i in 0..<n { a.swapAt(i, i + index(a.count - i)) }
        return Array(a.prefix(n))
    }
    public mutating func shuffle<T>(_ a: [T]) -> [T] { sample(a, a.count) }
    public mutating func weighted(_ weights: [Double]) -> Int {
        var x = unit() * weights.reduce(0,+)
        for (i,w) in weights.enumerated() { x -= w; if x < 0 { return i } }
        return weights.lastIndex(where: { $0 > 0 }) ?? 0
    }

    /// Repeated draws from a nonempty, precomputed cumulative distribution.
    @inline(__always) mutating func weightedIndex(cumulative: [Double]) -> Int {
        var lo = 0, hi = cumulative.count-1
        let value = unit() * cumulative[hi]
        while lo < hi {
            let mid = (lo+hi)/2
            if cumulative[mid] > value { hi = mid } else { lo = mid+1 }
        }
        return lo
    }
}

/// 0...51, ranks 2 through A, suits in the order used by the sample UI.
public enum Cards {
    public static let deck = Array(0..<52)
    public static let ranks = Array("23456789TJQKA").map(String.init)
    public static let suits = ["♠","♥","♦","♣"]
    public static let names = ["黑桃","红桃","方块","梅花"]
    public static let categories = ["高牌","一对","两对","三条","顺子","同花","葫芦","四条","同花顺"]
    public static let stages = [0,3,4,5]
    public static func street(_ n: Int) -> String { [0:"翻前",3:"翻牌",4:"转牌",5:"河牌"][n] ?? "未发牌" }
    public static func label(_ c: Int) -> String {
        guard (0..<52).contains(c) else { return "？" }
        return ranks[c%13] + suits[c/13]
    }
    public static func show(_ a: [Int]) -> String { a.map(label).joined(separator:" ") }
    public static func parse(_ text: String) throws -> [Int] {
        let s = text.lowercased().replacingOccurrences(of: "10", with: "t")
        let chars = Array(s.filter { !$0.isWhitespace && !",，/".contains($0) })
        guard chars.count % 2 == 0 else { throw LabError("请用 As Kh 这样的格式填写牌张") }
        var out: [Int] = []
        for i in stride(from: 0, to: chars.count, by: 2) {
            guard let rank = ranks.firstIndex(of: chars[i].uppercased()),
                  let suit = ["s","h","d","c"].firstIndex(of: String(chars[i+1])) ?? suits.firstIndex(of: String(chars[i+1])) else {
                throw LabError("无法识别牌张，请用 s h d c 表示黑桃、红桃、方块、梅花")
            }
            out.append(suit * 13 + rank)
        }
        try validate(out)
        return out
    }
    public static func validate(_ cards: [Int]) throws {
        guard cards.allSatisfy({ (0..<52).contains($0) }), Set(cards).count == cards.count else {
            throw LabError("牌张冲突或超出 52 张牌的范围")
        }
    }
    public static func remaining(_ used: [Int]) -> [Int] {
        let used = Set(used)
        return deck.filter { !used.contains($0) }
    }
    public static func pairs(_ deck: [Int]) -> [Combo] {
        var pairs = [Combo]()
        pairs.reserveCapacity(deck.count * (deck.count - 1) / 2)
        for i in deck.indices { for j in (i+1)..<deck.count { pairs.append(Combo(deck[i],deck[j])) } }
        return pairs
    }
    public static let allPairs = pairs(deck)
    public static func handClass(_ a: Int, _ b: Int) -> String {
        let hi = max(a%13,b%13), lo = min(a%13,b%13)
        return ranks[hi] + ranks[lo] + (hi == lo ? "" : (a/13 == b/13 ? "s" : "o"))
    }
    public static let grid: [String] = (0..<169).map {
        let r = 12 - $0/13, c = 12 - $0%13
        return ranks[max(r,c)] + ranks[min(r,c)] + (r == c ? "" : r > c ? "s" : "o")
    }
    public static let classes = Dictionary(grouping: allPairs, by: \.name)
    public static func combos(_ name: String, excluding: [Int] = []) -> [Combo] {
        (classes[name] ?? []).filter { !$0.conflicts(excluding) }
    }
    public static func choose(_ n: Int, _ k: Int) -> Int {
        if k < 0 || k > n { return 0 }
        let m = min(k,n-k)
        return (0..<m).reduce(1) { $0 * (n-$1) / ($1+1) }
    }
    public static func selections(_ cards: [Int], _ count: Int) -> [[Int]] {
        if count == 0 { return [[]] }
        guard count > 0, count <= cards.count else { return [] }
        return (0...(cards.count-count)).flatMap { i in
            selections(Array(cards.dropFirst(i+1)), count-1).map { [cards[i]] + $0 }
        }
    }
}

public struct Combo: Hashable, Codable, Sendable {
    public let a: Int
    public let b: Int
    public var weight: Double
    public init(_ a: Int, _ b: Int, _ weight: Double = 1) {
        self.a = min(a,b); self.b = max(a,b); self.weight = weight
    }
    public var key: Int { min(a,b) * 52 + max(a,b) }
    public var cards: [Int] { [a,b] }
    public var name: String { Cards.handClass(a,b) }
    public var text: String { Cards.label(a) + Cards.label(b) }
    public func conflicts(_ list: [Int]) -> Bool { list.contains(a) || list.contains(b) }
    public static func validate(_ combos: [Combo]) throws {
        var keys = Set<Int>()
        for c in combos {
            try Cards.validate(c.cards)
            guard c.weight.isFinite, c.weight >= 0, c.weight <= 1e8, keys.insert(c.key).inserted else {
                throw LabError("组合重复或权重不合法")
            }
        }
    }
}
