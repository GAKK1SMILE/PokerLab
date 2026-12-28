import Foundation

public enum SixMaxStyle: String, CaseIterable, Codable, Sendable {
    case steady = "稳健", tight = "紧凶", loose = "松凶", caller = "跟注型", tricky = "多变"

    public var summary: String {
        switch self {
        case .steady: "重视位置和底池赔率，强牌主动下注"
        case .tight: "起手牌挑得严，入池后更常加注"
        case .loose: "入池范围宽，常在后位施压"
        case .caller: "喜欢看翻牌，常跟注到摊牌"
        case .tricky: "会用强牌慢打，也会用听牌加注"
        }
    }

    fileprivate var settings: (width: Int, aggression: Int, bluff: Int) {
        switch self {
        case .steady: (100, 77, 9)
        case .tight:  (78, 94, 7)
        case .loose:  (135, 91, 26)
        case .caller: (150, 29, 3)
        case .tricky: (112, 64, 20)
        }
    }
}

/// A value snapshot follows one physical player, even after the button moves.
/// Width is a percentage of the positional baseline. The two other inputs
/// are tendencies conditioned on strength, position and the price faced.
public struct SixMaxProfile: Hashable, Codable, Sendable {
    public let preset: SixMaxStyle?
    public let name: String
    public let width: Int
    public let aggression: Int
    public let bluff: Int
    public static let defaults = SixMaxStyle.allCases.map(SixMaxProfile.init)

    public init(_ style: SixMaxStyle) {
        let values = style.settings
        preset = style
        name = ""
        width = values.width
        aggression = values.aggression
        bluff = values.bluff
    }

    public init(width: Int, aggression: Int, bluff: Int, name: String = "") {
        preset = nil
        let clean = name.components(separatedBy:CharacterSet.controlCharacters.union(.newlines)).joined()
            .trimmingCharacters(in:.whitespacesAndNewlines)
        self.name = String(clean.prefix(6))
        self.width = min(180,max(50,width))
        self.aggression = min(100,max(0,aggression))
        self.bluff = min(100,max(0,bluff))
    }

    public init(from decoder:Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        // Keep the saved numbers even if a future release changes a preset.
        let width = try c.decode(Int.self,forKey:.width)
        let aggression = try c.decode(Int.self,forKey:.aggression)
        let bluff = try c.decode(Int.self,forKey:.bluff)
        if let id = try c.decodeIfPresent(String.self,forKey:.preset),
           let style = SixMaxStyle(rawValue:id), style.settings == (width,aggression,bluff) {
            self.init(style)
        } else {
            self.init(width:width,aggression:aggression,bluff:bluff,
                      name:try c.decodeIfPresent(String.self,forKey:.name) ?? "")
        }
    }

    public var label: String { preset?.rawValue ?? (name.isEmpty ? "自定义" : name) }
    public var summary: String {
        preset?.summary ?? "入池宽度 \(width)% · 主动进攻 \(aggression)% · 诈唬倾向 \(bluff)%"
    }
    public static func validate(_ profiles:[SixMaxProfile]) throws {
        guard profiles.count == 5 else { throw LabError("请为五个电脑座位设置打法") }
    }
}

/// Lightweight practice opponents. The random stream is separate from the deal.
/// Only own cards and public information from the current turn are available.
public enum SixMaxBot {
    public static func choose(_ turn: SixMaxTurn, style: SixMaxStyle, seed: UInt32) -> SixMaxMove {
        choose(turn,profile:SixMaxProfile(style),seed:seed)
    }

    public static func choose(_ turn: SixMaxTurn, profile: SixMaxProfile, seed: UInt32) -> SixMaxMove {
        response(turn,profile:profile,seed:seed,trials:144)
    }

    // The post-hand model can use the same decision policy for hypothetical
    // cards without ever consulting a live hand or its deal stream.
    static func response(_ turn: SixMaxTurn, profile: SixMaxProfile, seed: UInt32, trials: Int) -> SixMaxMove {
        var rng = DealRandom(seed)
        let passive = SixMaxMove(turn.available.contains(.check) ? .check : .call)
        guard turn.hole.count == 2, (0..<6).contains(turn.seat), Cards.stages.contains(turn.street),
              (turn.hole + turn.board).allSatisfy({ Cards.deck.indices.contains($0) }) else {
            return passive
        }
        let raises = turn.actions.filter {
            $0.street == turn.street && ($0.kind.usesAmount || $0.kind == .allIn)
        }.count
        let fold = turn.available.contains(.fold) ? SixMaxMove(.fold) : passive
        let high = turn.high
        // A short caller cannot win another player's unmatched overbet.
        let excess = turn.contributions.reduce(0) { $0 + max(0, $1 - turn.maxRaiseTo) }
        let potAfterCall = max(1, turn.pot + turn.cost - excess)
        let price = Double(turn.cost) / Double(potAfterCall)

        func attack(to target: Int) -> SixMaxMove {
            guard raises < 3, turn.maxRaiseTo > high else { return passive }
            let total = max(turn.minRaiseTo, (target + 12) / 25 * 25)
            if total >= turn.maxRaiseTo, turn.available.contains(.allIn) { return SixMaxMove(.allIn) }
            let kind: HandAction.Kind = high == 0 ? .bet : .raise
            guard total <= turn.maxRaiseTo, turn.available.contains(kind) else { return passive }
            return SixMaxMove(kind, to: total)
        }

        let widthFactor = Double(profile.width)/100
        let aggression = Double(profile.aggression)/100
        let bluffFactor = Double(profile.bluff)/100
        if turn.street == 0 {
            let name = Cards.handClass(turn.hole[0], turn.hole[1])
            let percentile = topPercent[name] ?? 100
            let blind = turn.seat >= 4
            let width = widthFactor * (0.86 + rng.unit() * 0.28)
            if high <= 100 {
                let open = openWidths[turn.seat] * width
                guard percentile <= open else { return fold }
                let limpers = turn.actions.filter { $0.kind == .call }.count
                if percentile < 4 || rng.unit() < aggression {
                    return attack(to: 250 + 75 * limpers + (blind ? 50 : 0))
                }
                return passive
            }

            // Defend wider in the BB or when already priced in. Tighten against
            // large opens and re-raises, even for the looser profiles.
            let defend = [13.0, 14, 16, 19, 15, 34][turn.seat]
            let size = pow(250 / Double(min(high, turn.maxRaiseTo)), 0.65)
            let threshold = max(2.5, defend * size * width + max(0, 0.24 - price) * 55)
            guard percentile <= threshold || price < 0.06 else { return fold }
            let strong = percentile < (raises <= 1 ? 5.5 : 2.0) * widthFactor
            let bluff = raises <= 1 && high <= 400 && rng.unit() < bluffFactor * 0.55
            if percentile < 1 || (strong && rng.unit() < aggression) || bluff {
                return attack(to: high + Int(Double(potAfterCall) * (blind ? 1.0 : 0.8)))
            }
            return passive
        }

        let rivals = max(1, 5 - turn.folded.count)
        let estimate = sample(turn, rivals: rivals, trials:trials, rng: &rng)
        if estimate.shared { return passive }
        let last = [4, 5, 0, 1, 2, 3].last { !turn.folded.contains($0) } == turn.seat
        let hasAllIn = turn.stacks.indices.contains { turn.stacks[$0] == 0 && !turn.folded.contains($0) }
        // Discount equity against random cards when opponents show strength.
        let pressure = 0.09 * Double(min(raises, 2)) + price * 0.50
        let margin = pressure - (widthFactor - 1) * 0.18
        let value = estimate.share > (turn.cost > 0 ? 0.78 : 0.60) - 0.04 * Double(rivals - 1)
        let canBluff = !hasAllIn && raises <= 1 && price < 0.30
        let aggressor = turn.actions.last { $0.street < turn.street && $0.kind.usesAmount }
        let initiative = aggressor?.position == ActionLedger.seats[turn.seat]
        let bluffRate = bluffFactor * (last || initiative ? 1.35 : 0.7) / Double(rivals)
        let draw = estimate.drawRate > 0.13
        let bluff = canBluff && !value && rng.unit() < bluffRate * (draw ? 2.5 : 1) * (turn.cost > 0 ? 0.4 : 1)
        if bluff || (value && rng.unit() < aggression) {
            let fraction = [0.33, 0.50, 0.67, 0.80][rng.index(4)]
            return attack(to: high + Int(Double(potAfterCall) * fraction))
        }
        if turn.cost > 0 && estimate.share + (draw ? 0.06 : 0) < price + margin { return fold }
        return passive
    }

    /// Top percentage of the 1,326 physical combinations, using a hand-ordered
    /// opening range. Hands below this list can still check or take a tiny price.
    static let openWidths = [18.0, 23, 31, 43, 41, 16]
    static let topPercent: [String: Double] = {
        let order = """
        AA KK QQ AKs JJ AKo AQs TT AJs KQs AQo 99 ATs KJs QJs KQo 88 AJo KTs QTs JTs
        A9s 77 A8s KJo A5s T9s 66 ATo A4s 98s J9s K9s QJo 55 87s Q9s A3s A7s 44 T8s
        76s A2s A6s 33 KTo 22 QTo 65s JTo 54s K8s A9o 97s 86s K7s 75s T7s K9o A8o
        K6s Q8s J8s A7o T9o K5s 64s 53s Q9o J9o K4s Q7s A5o A6o K3s Q6s 96s 85s
        A4o 98o K2s Q5s J7s T8o K8o 74s 87o A3o Q4s 43s T6s A2o J6s Q3s 63s 95s
        76o K7o Q8o Q2s 97o 54o 65o J8o J5s 52s 84s K6o T5s 86o T7o 73s J4s 42s
        """
        var result: [String: Double] = [:]
        var count = 0
        for item in order.split(whereSeparator: { $0.isWhitespace }) {
            let combos = item.count == 2 ? 6 : (item.last == "s" ? 4 : 12)
            result[String(item)] = Double(count + combos / 2) * 100 / 1326
            count += combos
        }
        return result
    }()

    /// A fixed budget keeps a full six-way flop cheap. All live opponents and
    /// missing board cards are sampled without replacement within each trial.
    private static func sample(_ turn: SixMaxTurn, rivals: Int, trials:Int, rng: inout DealRandom)
        -> (share: Double, drawRate: Double, shared: Bool) {
        let hand = Rank.mask(turn.hole), board = Rank.mask(turn.board)
        let category = Rank.score(hand | board) / 1_000_000
        var share = 0.0, draws = 0, shared = turn.street == 5
        for _ in 0..<trials {
            var used = board | hand
            func next() -> Int {
                var bit: Int
                repeat { bit = 1 << rng.index(52) } while used & bit != 0
                used |= bit
                return bit
            }
            var runout = board
            for _ in turn.street..<5 { runout |= next() }
            let score = Rank.score(hand | runout)
            if category < 4, score >= 4_000_000, score > Rank.score(runout) { draws += 1 }
            var ties = 1
            for _ in 0..<rivals {
                let other = Rank.score(runout | next() | next())
                if other > score { ties = 0; break }
                if other == score { ties += 1 }
            }
            if ties != rivals + 1 { shared = false }
            if ties > 0 { share += 1 / Double(ties) }
        }
        return (share / Double(trials), Double(draws) / Double(trials), shared)
    }
}
