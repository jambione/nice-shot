import Foundation

/// A shot as it leaves the attacker's top edge. `vy` is the upward speed (positive).
/// The defender's field mirrors it: same x and same angle, heading down.
struct Shot: Equatable, Codable {
    var x: Double
    var vx: Double
    var vy: Double
}

/// One player's field, simulated with plain deterministic physics (no SpriteKit), so
/// it runs headless for the CPU and gives the same result on any phone.
///
/// Offense: no gravity, constant speed, a paddle, ramps. The ball leaves at the top.
/// Defense: gravity, obstacles, four buckets. The ball enters at the top.
struct FieldSim {
    enum Mode { case offense, defense }
    enum Event: Equatable {
        case exited(Shot)
        case landed(Int)
        case lost
    }

    let mode: Mode
    var pieces: [Piece]
    var paddleX = Field.width / 2
    private(set) var ball: V2?
    private(set) var velocity = V2(0, 0)
    private(set) var docked = false
    private(set) var elapsed = 0.0
    private var stalled = 0.0
    /// Where the ball has been (sampled), for drawing its path.
    private(set) var trail: [V2] = []
    private var lastTrail = -1.0

    init(mode: Mode, pieces: [Piece] = []) {
        self.mode = mode
        self.pieces = pieces
        if mode == .offense { dock() }
    }

    // MARK: Setup

    /// Offense: put the ball back on the paddle.
    mutating func dock() {
        docked = true
        velocity = V2(0, 0)
        ball = V2(paddleX, Field.paddleY - Field.ballRadius - 1)
    }

    mutating func movePaddle(to x: Double) {
        let half = Field.paddleWidth / 2
        paddleX = min(max(x, half), Field.width - half)
        if docked { ball = V2(paddleX, Field.paddleY - Field.ballRadius - 1) }
    }

    /// Offense: launch from the paddle. `vx` is the sideways speed.
    mutating func launch(vx: Double) {
        guard mode == .offense, docked else { return }
        let sx = min(max(vx, -Field.speed * 0.8), Field.speed * 0.8)
        velocity = V2(sx, -(Field.speed * Field.speed - sx * sx).squareRoot())
        docked = false
    }

    /// Defense: a ball arrives from the opponent.
    mutating func enter(_ shot: Shot) {
        let x = min(max(shot.x, Field.ballRadius), Field.width - Field.ballRadius)
        ball = V2(x, -Field.ballRadius)
        velocity = V2(shot.vx, abs(shot.vy))
        docked = false
    }

    // MARK: Stepping

    /// Advance by `dt` seconds in fixed sub-steps. Returns an event when the ball's journey ends.
    mutating func advance(_ dt: Double) -> Event? {
        let h = 1.0 / 240.0
        var left = dt
        while left > 1e-9 {
            let step = min(h, left)
            left -= step
            if let event = step1(step) { return event }
        }
        return nil
    }

    private mutating func step1(_ dt: Double) -> Event? {
        guard var p = ball, !docked else { return nil }
        elapsed += dt
        if elapsed - lastTrail >= 0.025 { trail.append(p); lastTrail = elapsed }
        if mode == .defense { velocity.y += Field.defenseGravity * dt }
        p = p + velocity * dt
        let r = Field.ballRadius

        // Side walls.
        if p.x < r { p.x = r; velocity.x = abs(velocity.x) * wallBounce }
        if p.x > Field.width - r { p.x = Field.width - r; velocity.x = -abs(velocity.x) * wallBounce }

        switch mode {
        case .offense:
            // Paddle: Breakout-style, where it lands sets the angle.
            let top = Field.paddleY
            if velocity.y > 0, p.y + r >= top, p.y - r <= top + Field.paddleHeight,
               abs(p.x - paddleX) <= Field.paddleWidth / 2 + r {
                let offset = max(-1, min(1, (p.x - paddleX) / (Field.paddleWidth / 2)))
                let vx = offset * Field.speed * 0.75
                velocity = V2(vx, -(Field.speed * Field.speed - vx * vx).squareRoot())
                p.y = top - r
            }
            collide(&p)
            ball = p
            if p.y < -r * 2 { ball = nil; return .exited(Shot(x: p.x, vx: velocity.x, vy: -velocity.y)) }
            if p.y > Field.paddleY + 40 { ball = nil; return .lost }
            if elapsed > Field.maxFlightTime { ball = nil; return .lost }
        case .defense:
            collide(&p)
            for k in 1..<Field.bucketCount {
                let x = Double(k) * Field.bucketWidth
                bounceSegment(&p, V2(x, Field.bucketTop), V2(x, Field.bucketFloor), 0.5, extra: 2)
            }
            // A ball that stops on a flat surface gets a small shove, so nobody can
            // park a ball forever.
            if velocity.length < 25 {
                stalled += dt
                if stalled > 1.2 { velocity.x += p.x < Field.width / 2 ? 90 : -90; stalled = 0 }
            } else { stalled = 0 }
            ball = p
            if p.y >= Field.bucketFloor - r {
                ball = nil
                let index = min(max(Int(p.x / Field.bucketWidth), 0), Field.bucketCount - 1)
                return .landed(index)
            }
            if elapsed > Field.maxFlightTime { ball = nil; return .lost }
        }
        return nil
    }

    private var wallBounce: Double { mode == .offense ? 1.0 : 0.85 }

    private mutating func collide(_ p: inout V2) {
        for piece in pieces {
            switch piece.shape {
            case .segment(let a, let b):
                bounceSegment(&p, a, b, piece.restitution, extra: 3)
            case .circle(let c, let radius):
                let d = p - c
                let dist = d.length
                let minDist = radius + Field.ballRadius
                if dist < minDist, dist > 1e-9 {
                    bounce(&p, normal: d * (1 / dist), push: minDist - dist, e: piece.restitution)
                }
            }
        }
        if mode == .offense {
            let speed = velocity.length
            if speed > 1e-6 { velocity = velocity * (Field.speed / speed) }
        }
    }

    private mutating func bounceSegment(_ p: inout V2, _ a: V2, _ b: V2, _ e: Double, extra: Double) {
        let ab = b - a
        let t = max(0, min(1, (p - a).dot(ab) / ab.dot(ab)))
        let closest = a + ab * t
        let d = p - closest
        let dist = d.length
        let minDist = Field.ballRadius + extra
        guard dist < minDist, dist > 1e-9 else { return }
        bounce(&p, normal: d * (1 / dist), push: minDist - dist, e: e)
    }

    private mutating func bounce(_ p: inout V2, normal n: V2, push: Double, e: Double) {
        p = p + n * push
        let vn = velocity.dot(n)
        if vn < 0 { velocity = velocity - n * ((1 + e) * vn) }
    }

    // MARK: Headless

    /// Run a whole incoming shot against a defender's obstacles, without drawing.
    static func landing(of shot: Shot, pieces: [Piece]) -> Landing {
        var sim = FieldSim(mode: .defense, pieces: pieces)
        sim.enter(shot)
        while sim.elapsed <= Field.maxFlightTime + 1 {
            switch sim.advance(1.0 / 60.0) {
            case .landed(let i): return .bucket(i)
            case .lost: return .lost
            default: break
            }
        }
        return .lost
    }
}
