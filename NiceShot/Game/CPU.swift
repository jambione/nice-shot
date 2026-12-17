import Foundation

enum Difficulty: String, CaseIterable, Identifiable {
    case easy, medium, hard
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Standard deviation of the CPU's aim, in points of landing x.
    var aimNoise: Double {
        switch self { case .easy: 95; case .medium: 45; case .hard: 16 }
    }
    var obstacleCount: Int {
        switch self { case .easy: 2; case .medium: 3; case .hard: 4 }
    }
}

/// The computer opponent. It only knows what a human would: its own buckets, and
/// after each shot whether it landed the right letter. It never sees your field.
struct CPUBrain {
    var difficulty: Difficulty
    var rng: SeededRandom
    /// What it has learned about each bucket position.
    private(set) var found: [Int: Character] = [:]
    private(set) var ruledOut: [Int: Set<Character>] = [:]
    private var lastAim: Int?
    private var lastNeeded: Character?
    /// Set before each shot so it knows which letter it is chasing.
    var needed: Character = "N"

    init(difficulty: Difficulty, seed: UInt64) {
        self.difficulty = difficulty
        rng = SeededRandom(seed: seed)
    }

    // MARK: Defense

    /// Obstacles for its own field. Smarter levels put more of them between the
    /// entry points and the buckets.
    mutating func chooseObstacles() -> [Piece] {
        let kinds = PieceKind.defense
        var pieces: [Piece] = []
        var budget = Field.defenseBudget - (difficulty == .easy ? 2 : 0)
        var tries = 0
        while budget > 0, tries < 20 {
            tries += 1
            let kind = kinds[rng.roll(0...(kinds.count - 1))]
            guard kind.cost <= budget else { continue }
            budget -= kind.cost
            let x = Double(rng.roll(50...310))
            let y = Double(rng.roll(130...480))
            let angle = Double(rng.roll(-60...60)) * .pi / 180
            pieces.append(Piece(kind: kind, pos: V2(x, y), angle: angle))
        }
        return pieces
    }

    // MARK: Offense

    /// Pick a bucket to try, and a shot meant to land there.
    mutating func chooseShot() -> Shot {
        // Positions that could still hold the needed letter.
        // A letter it has already seen (e.g. from a sonar ping) is a sure thing.
        let known = found.first { $0.value == needed }?.key
        var candidates = (0..<Field.bucketCount).filter {
            found[$0] == nil && !(ruledOut[$0]?.contains(needed) ?? false)
        }
        if candidates.isEmpty { candidates = Array(0..<Field.bucketCount) }
        let target = known ?? candidates[rng.roll(0...(candidates.count - 1))]
        lastAim = target
        lastNeeded = needed

        let targetX = (Double(target) + 0.5) * Field.bucketWidth
        let entryX = Double(rng.roll(60...300))
        var best = (vx: 0.0, error: Double.infinity)
        // Try sideways speeds on an empty field and keep the one landing closest.
        for vx in stride(from: -400.0, through: 400.0, by: 20.0) {
            let vy = (Field.speed * Field.speed - vx * vx).squareRoot()
            let shot = Shot(x: entryX, vx: vx, vy: vy)
            var sim = FieldSim(mode: .defense)
            sim.enter(shot)
            var landedX: Double?
            while landedX == nil, sim.elapsed < 10 {
                _ = sim.advance(1.0 / 60.0)
                if sim.ball == nil { break }
                if let b = sim.ball, b.y >= Field.bucketTop { landedX = b.x }
            }
            let error = abs((landedX ?? -1000) - targetX)
            if error < best.error { best = (vx, error) }
        }
        let noise = gaussian() * difficulty.aimNoise / 4   // vx error of a few speed units per point
        let vx = max(-420, min(420, best.vx + noise))
        let vy = (Field.speed * Field.speed - vx * vx).squareRoot()
        return Shot(x: entryX, vx: vx, vy: vy)
    }

    /// Learn from a result. With position feedback it trusts where the ball
    /// actually landed; without, it can only blame the bucket it aimed at.
    mutating func feedback(_ outcome: ShotOutcome) {
        guard let needed = lastNeeded else { return }
        switch outcome {
        case .correct(let letter, let bucket):
            found[bucket ?? lastAim ?? 0] = letter
        case .wrong(let bucket, let revealed):
            if let bucket, let revealed { found[bucket] = revealed }
            else if let bucket { ruledOut[bucket, default: []].insert(needed) }
            else if let aim = lastAim, rng.roll(0...99) < 55 { ruledOut[aim, default: []].insert(needed) }
        case .lost:
            break
        }
    }

    private mutating func gaussian() -> Double {
        let u1 = max(Double(rng.roll(1...1_000_000)) / 1_000_000, 1e-6)
        let u2 = Double(rng.roll(0...1_000_000)) / 1_000_000
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }
}
