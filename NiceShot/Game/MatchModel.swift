import Foundation
import Observation

/// Runs one match against the CPU. Player 0 is the human, player 1 the CPU.
/// (Human-vs-human will replace the CPU calls with network messages.)
@MainActor
@Observable
final class MatchModel {
    enum Phase: Equatable {
        /// Placing ramps (offense) or obstacles (defense).
        case building
        /// Offense: ball is on the paddle, waiting for a flick.
        case aiming
        /// The ball is moving on the visible field (yours, or the opponent's shot arriving).
        case flying
        /// Your ball left the screen; waiting to hear how it landed.
        case waiting
        case banner
        case gameOver
    }

    let human = 0
    let cpu = 1

    private(set) var state: MatchState
    private(set) var phase = Phase.building
    var sim: FieldSim
    /// What the player sees after a shot.
    private(set) var banner = ""
    private(set) var bannerGood = false
    var tool = PieceKind.ramp

    private var brain: CPUBrain
    private var cpuPieces: [Piece] = []
    /// Pieces persist from turn to turn; you only rebuild what you want to change.
    private(set) var ramps: [Piece] = []
    private(set) var obstacles: [Piece] = []

    var isAttacking: Bool { state.attacker == human }
    var tools: [PieceKind] { isAttacking ? PieceKind.offense : PieceKind.defense }
    /// Offense: ramp count. Defense: budget points.
    var pieceLimit: Int { isAttacking ? PieceKind.limit(offense: true) : Field.defenseBudget }
    var piecesUsed: Int { isAttacking ? sim.pieces.count : sim.pieces.reduce(0) { $0 + $1.kind.cost } }
    /// Defense only: edits made so far this turn, against the cap.
    var editsUsed: Int { isAttacking ? 0 : Piece.edits(from: obstacles, to: sim.pieces) }
    var sonarReady: Bool { state.sonarReady(human) }
    /// Paths of the last few shots that arrived on your field, so you can read the attacker.
    private(set) var ghosts: [[V2]] = []
    var currentPieces: [Piece] { sim.pieces }

    /// What you have learned about the CPU's buckets (position 0-3).
    private(set) var found: [Int: Character] = [:]
    private(set) var ruledOut: [Int: Set<Character>] = [:]
    /// Last bucket position you landed in, when the rules reveal it.
    private(set) var lastLanding: Int?

    init(difficulty: Difficulty, rules: RuleSet = .standard, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        state = MatchState(seed: seed, rules: rules)
        brain = CPUBrain(difficulty: difficulty, seed: seed &+ 99)
        sim = FieldSim(mode: .offense)
        startTurn()
    }

    // MARK: Turn flow

    private func startTurn() {
        // A second shot in the same turn skips building.
        if state.shotsLeft < state.rules.shotsPerTurn {
            if isAttacking {
                sim = FieldSim(mode: .offense, pieces: ramps)
                phase = .aiming
            } else {
                sim = FieldSim(mode: .defense, pieces: obstacles)
                fireCPUShot()
            }
            return
        }
        if isAttacking {
            sim = FieldSim(mode: .offense, pieces: ramps)
            tool = .ramp
        } else {
            sim = FieldSim(mode: .defense, pieces: obstacles)
            tool = .bar
        }
        phase = .building
    }

    /// The player finished building.
    func ready() {
        guard phase == .building else { return }
        if isAttacking {
            ramps = sim.pieces
            cpuPieces = brain.chooseObstacles()
            phase = .aiming
        } else {
            obstacles = sim.pieces
            fireCPUShot()
        }
    }

    private func fireCPUShot() {
        brain.needed = state.players[cpu].nextLetter ?? "N"
        sim.enter(brain.chooseShot())
        phase = .flying
    }

    // MARK: Building

    func tap(at point: V2) {
        guard phase == .building else { return }
        let before = sim.pieces
        // Tapping a piece turns it 30 degrees (planks only).
        if let i = sim.pieces.firstIndex(where: { ($0.pos - point).length < 30 }) {
            if sim.pieces[i].kind == .ramp || sim.pieces[i].kind == .bar {
                sim.pieces[i].angle += .pi / 6
            }
        } else {
            let range = Piece.allowedY(offense: isAttacking)
            guard range.contains(point.y) else { return }
            sim.pieces.append(Piece(kind: tool, pos: point, angle: tool == .ramp ? -.pi / 6 : 0))
        }
        if !layoutIsLegal { sim.pieces = before }
    }

    private var layoutIsLegal: Bool {
        if isAttacking { return sim.pieces.count <= PieceKind.limit(offense: true) }
        return piecesUsed <= Field.defenseBudget && editsUsed <= Field.editsPerTurn
    }

    func removeLast() {
        guard phase == .building, !sim.pieces.isEmpty else { return }
        let before = sim.pieces
        sim.pieces.removeLast()
        if !layoutIsLegal { sim.pieces = before }
    }

    func clearPieces() {
        guard phase == .building else { return }
        let before = sim.pieces
        sim.pieces.removeAll()
        if !layoutIsLegal { sim.pieces = before }
    }

    // MARK: Aiming

    func dragPaddle(to x: Double) {
        guard phase == .aiming else { return }
        sim.movePaddle(to: x)
    }

    func releasePaddle(flick vx: Double) {
        guard phase == .aiming else { return }
        sim.launch(vx: vx)
        phase = .flying
    }

    // MARK: Ticking

    func tick(_ dt: Double) {
        guard phase == .flying || phase == .aiming else { return }
        guard let event = sim.advance(min(dt, 0.05)) else { return }
        switch event {
        case .exited(let shot):
            // Resolve on the CPU's field right away, but show the wait.
            phase = .waiting
            let landing = FieldSim.landing(of: shot, pieces: cpuPieces)
            Task {
                try? await Task.sleep(for: .milliseconds(1100))
                resolve(landing)
            }
        case .landed(let i):
            remember(sim.trail)
            resolve(.bucket(i))
        case .lost:
            remember(sim.trail)
            resolve(.lost)
        }
    }

    private func remember(_ trail: [V2]) {
        guard sim.mode == .defense else { return }
        ghosts.append(trail)
        if ghosts.count > 3 { ghosts.removeFirst() }
    }

    private func resolve(_ landing: Landing) {
        let attacker = state.attacker
        let neededBefore = state.players[attacker].nextLetter ?? "N"
        let defenderLayout = state.players[state.defender].layout
        let outcome = state.apply(landing)
        if attacker == cpu { brain.feedback(outcome) }

        if attacker == human {
            lastLanding = nil
            switch outcome {
            case .correct(let c, let b):
                banner = "Nice! \(c) is in."; bannerGood = true
                if let b { found[b] = c; lastLanding = b }
            case .wrong(let b, let revealed):
                banner = b.map { "Landed in bucket \($0 + 1). Not it." } ?? "Wrong bucket."
                bannerGood = false
                if let b {
                    lastLanding = b
                    if let revealed {
                        found[b] = revealed
                        banner = "SONAR: bucket \(b + 1) holds \(revealed)."
                    } else { ruledOut[b, default: []].insert(neededBefore) }
                }
            case .lost: banner = "Ball lost."; bannerGood = false
            }
        } else {
            switch outcome {
            case .correct(let c, _): banner = "CPU landed \(c)."; bannerGood = false
            case .wrong:
                if case .bucket(let i) = landing { banner = "CPU hit \(defenderLayout[i]), wrong letter for them." }
                bannerGood = true
            case .lost: banner = "CPU's ball got stuck."; bannerGood = true
            }
        }
        phase = .banner

        Task {
            try? await Task.sleep(for: .milliseconds(1800))
            if let winner = state.winner {
                banner = winner == human ? "You spelled NICE!" : "CPU spelled NICE."
                bannerGood = winner == human
                phase = .gameOver
            } else {
                startTurn()
            }
        }
    }
}
