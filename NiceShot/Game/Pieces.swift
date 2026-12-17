import Foundation

struct V2: Equatable, Codable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }

    static func + (a: V2, b: V2) -> V2 { V2(a.x + b.x, a.y + b.y) }
    static func - (a: V2, b: V2) -> V2 { V2(a.x - b.x, a.y - b.y) }
    static func * (a: V2, k: Double) -> V2 { V2(a.x * k, a.y * k) }
    func dot(_ o: V2) -> Double { x * o.x + y * o.y }
    var length: Double { (x * x + y * y).squareRoot() }
}

/// Shared numbers for every field. Coordinates: x right, y down, 360 by 640.
enum Field {
    static let width = 360.0
    static let height = 640.0
    static let ballRadius = 9.0
    static let bucketCount = 4
    static let bucketWidth = width / Double(bucketCount)
    static let bucketTop = 548.0
    static let bucketFloor = 626.0
    static let paddleY = 500.0
    static let paddleWidth = 80.0
    static let paddleHeight = 10.0
    /// Ball speed on offense (constant, like Breakout) and entry speed on defense.
    static let speed = 520.0
    static let defenseGravity = 720.0
    static let maxFlightTime = 30.0
    /// Defense points to spend, and how many edits you may make per defense turn.
    static let defenseBudget = 6
    static let editsPerTurn = 3
}

enum PieceKind: String, Codable, CaseIterable, Identifiable {
    /// Offense: an angled plank that redirects your own ball.
    case ramp
    /// Defense: a plank, a fixed pin, and a bumper that kicks the ball harder.
    case bar, peg, bumper

    var id: String { rawValue }
    var isOffense: Bool { self == .ramp }
    static let offense: [PieceKind] = [.ramp]
    static let defense: [PieceKind] = [.bar, .peg, .bumper]

    /// How many of a role's pieces can be on a field at once.
    static func limit(offense: Bool) -> Int { offense ? 3 : 4 }

    /// Defense cost in budget points. Ramps are limited by count instead.
    var cost: Int {
        switch self {
        case .ramp: 0
        case .peg: 1
        case .bar: 2
        case .bumper: 3
        }
    }

    var title: String {
        switch self {
        case .ramp: "Ramp"
        case .bar: "Bar"
        case .peg: "Peg"
        case .bumper: "Bumper"
        }
    }
}

struct Piece: Identifiable, Equatable, Codable {
    var id = UUID()
    var kind: PieceKind
    var pos: V2
    /// Radians. Only planks (ramp, bar) use it.
    var angle = 0.0

    enum Shape {
        case segment(V2, V2)
        case circle(V2, Double)
    }

    var restitution: Double {
        switch kind {
        case .ramp: 1.0
        case .bar: 0.8
        case .peg: 0.75
        case .bumper: 1.35
        }
    }

    var length: Double { kind == .ramp ? 90 : 64 }
    var radius: Double { kind == .bumper ? 18 : 11 }

    var shape: Shape {
        switch kind {
        case .ramp, .bar:
            let h = V2(cos(angle), sin(angle)) * (length / 2)
            return .segment(pos - h, pos + h)
        case .peg, .bumper:
            return .circle(pos, radius)
        }
    }

    /// How many edits (place, remove, turn) separate two layouts.
    static func edits(from old: [Piece], to new: [Piece]) -> Int {
        var n = 0
        for p in new {
            if let o = old.first(where: { $0.id == p.id }) { if o.angle != p.angle { n += 1 } } else { n += 1 }
        }
        for o in old where !new.contains(where: { $0.id == o.id }) { n += 1 }
        return n
    }

    /// Where a piece of this role may be put (keeps clear of the paddle and buckets).
    static func allowedY(offense: Bool) -> ClosedRange<Double> { offense ? 120...440 : 70...510 }
}
