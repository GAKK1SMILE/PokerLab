import PokerCore

/// The random draw stays intact while inspecting the matrix. Both the
/// highlighted cell and the illustrated hand are derived from one Combo.
public struct StartingHandSelection: Equatable, Sendable {
    public enum Display: Equatable, Sendable {
        case drawn, preview(Combo), pinned(Combo)
    }
    public let draw: Combo
    public private(set) var display: Display = .drawn
    public init(seed:UInt32 = .random(in:.min ... .max)) {
        var generator = DealRandom(seed)
        let cards = generator.sample(Cards.deck,2)
        draw = Combo(cards[0],cards[1])
    }
    public var hand: Combo {
        switch display {
        case .drawn: return draw
        case let .preview(pair),let .pinned(pair): return pair
        }
    }
    public var isPinned: Bool {
        if case .pinned = display { return true }
        return false
    }
    /// A cell has 4, 6 or 12 realizations. Use a stable example, preserving
    /// the exact suits when the pointer returns to the original draw.
    private func example(_ name:String) -> Combo? {
        if draw.name == name { return draw }
        return Cards.classes[name]?.first
    }
    public mutating func hover(_ name:String?) {
        guard !isPinned else { return }
        if let name,let pair = example(name) { display = .preview(pair) }
        else { display = .drawn }
    }
    public mutating func toggle(_ name:String) {
        guard let pair = example(name) else { return }
        if isPinned && hand.name == name { display = .preview(hand) }
        else { display = .pinned(pair) }
    }
    public mutating func pin(_ combo:Combo) {
        guard Cards.classes[hand.name]?.contains(combo) == true else { return }
        display = .pinned(combo)
    }
    public mutating func reset() { display = .drawn }
}

public extension Combo {
    /// Show the high rank first to mirror the label on the grid, without
    /// changing canonical card IDs, weights or simulator ordering.
    var displayCards: [Int] { a%13 >= b%13 ? [a,b]:[b,a] }
}
