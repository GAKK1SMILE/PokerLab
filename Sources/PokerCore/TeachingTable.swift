import Foundation

public struct TableNode: Codable, Hashable, Sendable {
    public var seats: Int = 6, position: String, sb: Double = 0.5, bigBlind: Double = 1, ante: Double = 0
    public var stack: Double = 100, rake: Double = 0
    public var history: [String], raiseTo: Double?
    public init(position: String, history: [String], stack: Double = 100, raiseTo: Double? = nil) {
        self.position = position; self.history = history; self.stack = stack; self.raiseTo = raiseTo
    }
    public var summary: String {
        "\(seats) 人桌 · \(position) · \(stack.formatted()) BB · 盲注 \(sb.formatted())/\(bigBlind.formatted()) · 前注 \(ante.formatted()) · 抽水 \(rake.formatted())\n"+history.joined(separator:"，")
    }
}
public struct TeachingTable: Codable, Sendable, Equatable {
    public var version: String, source: String, node: TableNode
    public var actions: [String], rows: [String:[Double]]
    public var ev: [String:[Double]]?
    public var context: String { node.summary }
    public init(version: String = "1.0", source: String = "PokerLab 教学表 1.0 · 人工分档，只练读表与执行", node: TableNode, actions: [String], rows: [String:[Double]], ev: [String:[Double]]? = nil) {
        self.version = version; self.source = source; self.node = node; self.actions = actions; self.rows = rows; self.ev = ev
    }
    public static let button: TeachingTable = {
        var rows = [String:[Double]]()
        let tiers: [(Double,String)] = [
            (1,"AA KK QQ JJ TT 99 88 77 66 AKs AQs AJs ATs A9s A8s KQs KJs KTs QJs QTs AKo AQo AJo KQo"),
            (0.75,"55 44 33 A7s A6s A5s A4s K9s Q9s J9s T9s 98s ATo KJo QJo"),
            (0.5,"22 A3s A2s K8s Q8s JTs T8s 87s 76s A9o KTo QTo"),
            (0.25,"65s 54s K7s Q7s J8s 97s 86s 75s A8o K9o"),
            (0,"JTo 72o 32o 83o 42o 62o 92o T3o 93o 84o J4o T6o 53o 73o 52o")
        ]
        for (f,text) in tiers { for name in text.split(separator:" ") { rows[String(name)] = [f,1-f] } }
        return TeachingTable(node:.init(position:"BTN",history:["UTG 弃牌","HJ 弃牌","CO 弃牌"],raiseTo:2.5),actions:["加到 2.5 BB","弃牌"],rows:rows)
    }()
    public func validate(matching expected: TableNode? = nil) throws {
        let positions = ["UTG","HJ","CO","BTN","SB","BB"]
        guard !version.isEmpty, !source.isEmpty, node.seats == 6, positions.contains(node.position),
              node.sb > 0, node.bigBlind >= node.sb, node.ante >= 0, node.stack >= node.bigBlind,
              node.rake >= 0, !node.history.isEmpty, node.history.allSatisfy({ !$0.isEmpty }),
              !actions.isEmpty, actions.allSatisfy({ !$0.isEmpty }), Set(actions).count == actions.count,
              !rows.isEmpty, node.raiseTo.map({ $0 > node.bigBlind && $0 <= node.stack }) ?? true else {
            throw LabError("请补齐合法的来源、节点、历史及动作尺度")
        }
        if let expected, expected != node { throw LabError("位置、筹码、行动历史或尺度与当前节点不匹配") }
        for (k,freq) in rows {
            guard Cards.classes[k] != nil, freq.count == actions.count else { throw LabError("非法手牌或动作列 \(k)") }
            _ = try Ranges.execute(freq,draw:0)
        }
        if let ev {
            for (k,row) in ev where rows[k] == nil || row.count != actions.count || !row.allSatisfy(\.isFinite) {
                throw LabError("EV 列与频率表不匹配 \(k)")
            }
        }
    }
    public func weight(_ i: Int, excluding: [Int] = []) -> Double {
        guard actions.indices.contains(i) else { return 0 }
        return rows.reduce(0.0) { $0 + $1.value[i]*Double(Cards.combos($1.key,excluding:excluding).count) }
    }
    public func loss(hand: String, action: Int) -> Double? {
        guard let values = ev?[hand], values.indices.contains(action), let best = values.max() else { return nil }
        return best-values[action]
    }
}

/// Fixed ordinal teaching chart. The ranks deliberately define a didactic
/// ordering, not a solver estimate or a hand strength oracle.
public enum ChartBook {
    public static let order = """
    AA KK QQ AKs JJ AKo AQs TT AJs KQs AQo 99 ATs KJs QJs KQo 88 AJo KTs QTs JTs A9s 77 A8s KJo A5s T9s 66 ATo A4s 98s J9s K9s QJo 55 87s Q9s A3s 44 T8s 76s A2s 33 KTo 22 QTo 65s JTo 54s K8s A9o 97s 86s K7s 75s T7s K9o A6o 64s 53s 85o 42s J3o 82o 72o 32o
    """.split(separator:" ").map(String.init)
    public static let seats = ["UTG","HJ","CO","BTN","SB","BB"]
    public static let source = "PokerLab · 翻前教学表 v1.1，按人工次序分档。仅核对给定节点。未列手牌未知。"
    public struct Band {
        public let pure: Int, mix: Int, call: Int, fringe: Int
        public init(_ pure: Int,_ mix: Int,_ call: Int,_ fringe: Int) {
            self.pure = pure; self.mix = mix; self.call = call; self.fringe = fringe
        }
        /// Columns are fold, passive, aggressive. One-based row boundaries.
        public func response(_ n: Int) -> [Double] {
            if n <= pure { return [0,0,1] }
            if n <= mix { return n%2 == 0 ? [0,0.5,0.5] : [0,0.25,0.75] }
            if n <= call { return [0,1,0] }
            if n <= fringe { return n%2 == 0 ? [0.4,0.6,0] : [0.75,0.25,0] }
            return [1,0,0]
        }
    }
    public static func chart(_ node: TableNode, band: Band, passive: String = "跟注", aggressive: String = "加注") -> TeachingTable {
        var rows = [String:[Double]]()
        for (offset,name) in order.enumerated() { rows[name] = band.response(offset+1) }
        return TeachingTable(version:"1.1",source:source,node:node,actions:["弃牌",passive,aggressive],rows:rows)
    }
    public static func opening(_ pos: String) -> TeachingTable {
        let bounds = ["UTG":(18,26),"HJ":(23,32),"CO":(29,40),"BTN":(37,51)][pos] ?? (0,0)
        let history = seats.prefix { $0 != pos }.map { $0+" 弃牌" }
        let node = TableNode(position:pos,history:history.isEmpty ? ["尚无人行动"] : history,raiseTo:2.5)
        var rows = [String:[Double]]()
        for (i,name) in order.enumerated() {
            let f: Double = i < bounds.0 ? 1 : i < bounds.1 ? 0.5 : 0
            rows[name] = [1-f,f]
        }
        return TeachingTable(version:"1.1",source:source,node:node,actions:["弃牌","开到 2.5 BB"],rows:rows)
    }
}
