import XCTest
@testable import NiceShot

final class RulesTests: XCTestCase {
    func testLayoutIsShuffleOfNICEButNeverNICE() {
        for seed in 1...200 {
            var rng = SeededRandom(seed: UInt64(seed))
            let layout = PlayerState.shuffledLayout(&rng)
            XCTAssertEqual(layout.sorted(), Word.target.sorted())
            XCTAssertNotEqual(layout, Word.target)
        }
    }

    func testCorrectLetterAdvancesAndSwapsRoles() {
        var s = MatchState(seed: 7, rules: .original)
        let a = s.attacker, d = s.defender
        let bucket = s.players[d].layout.firstIndex(of: "N")!
        XCTAssertEqual(s.apply(.bucket(bucket)), .correct("N", bucket: nil))
        XCTAssertEqual(s.players[a].progress, 1)
        XCTAssertEqual(s.attacker, d)
    }

    func testWrongOrOutOfOrderDoesNothing() {
        var s = MatchState(seed: 7, rules: .original)
        let a = s.attacker, d = s.defender
        let bucket = s.players[d].layout.firstIndex(of: "C")!   // needs N first
        XCTAssertEqual(s.apply(.bucket(bucket)), .wrong(bucket: nil, revealed: nil))
        XCTAssertEqual(s.players[a].progress, 0)
        XCTAssertEqual(s.apply(.lost), .lost)
    }

    func testPositionIsRevealedButNotTheLetter() {
        var s = MatchState(seed: 7, rules: RuleSet(shotsPerTurn: 1, revealsPosition: true, sonarAfterMisses: 0))
        let bucket = s.players[s.defender].layout.firstIndex(of: "C")!
        XCTAssertEqual(s.apply(.bucket(bucket)), .wrong(bucket: bucket, revealed: nil))
    }

    func testTwoShotsPerTurnKeepsTheAttackerUntilBothAreUsed() {
        var s = MatchState(seed: 7, rules: RuleSet(shotsPerTurn: 2, revealsPosition: true, sonarAfterMisses: 0))
        let a = s.attacker
        s.apply(.lost)
        XCTAssertEqual(s.attacker, a)
        s.apply(.lost)
        XCTAssertNotEqual(s.attacker, a)
        XCTAssertEqual(s.shotsLeft, 2)
    }

    func testSonarFiresAfterThreeMissesAndRevealsTheLetter() {
        var s = MatchState(seed: 7, rules: RuleSet(shotsPerTurn: 1, revealsPosition: true, sonarAfterMisses: 3))
        let a = s.attacker
        for _ in 0..<3 { s.attacker = a; s.apply(.lost) }
        XCTAssertTrue(s.sonarReady(a))
        s.attacker = a
        let d = s.defender
        let wrong = s.players[d].layout.firstIndex { $0 != "N" }!
        guard case .wrong(_, let revealed?) = s.apply(.bucket(wrong)) else { return XCTFail("no ping") }
        XCTAssertEqual(revealed, s.players[d].layout[wrong])
        XCTAssertFalse(s.sonarReady(a))
    }

    func testEditsAndBudget() {
        let a = Piece(kind: .peg, pos: V2(10, 10))
        let b = Piece(kind: .bar, pos: V2(20, 20))
        XCTAssertEqual(Piece.edits(from: [a], to: [a, b]), 1)
        var turned = a; turned.angle = 1
        XCTAssertEqual(Piece.edits(from: [a, b], to: [turned]), 2)
        XCTAssertEqual(PieceKind.bumper.cost + PieceKind.bar.cost + PieceKind.peg.cost, Field.defenseBudget)
    }

    func testSpellingNiceWins() {
        var s = MatchState(seed: 3, rules: .original)
        let a = s.attacker
        s.players[a].progress = 3
        let d = s.defender
        s.players[d].layout = ["N", "I", "C", "E"]
        s.apply(.bucket(3))
        XCTAssertEqual(s.winner, a)
    }
}

final class FieldSimTests: XCTestCase {
    func testStraightDropLandsInBucketUnderIt() {
        let shot = Shot(x: 45, vx: 0, vy: 520)
        XCTAssertEqual(FieldSim.landing(of: shot, pieces: []), .bucket(0))
        XCTAssertEqual(FieldSim.landing(of: Shot(x: 315, vx: 0, vy: 520), pieces: []), .bucket(3))
    }

    func testObstacleChangesTheLanding() {
        let shot = Shot(x: 135, vx: 0, vy: 520)
        let clear = FieldSim.landing(of: shot, pieces: [])
        // A steep plank right under the entry point.
        let plank = Piece(kind: .bar, pos: V2(135, 200), angle: .pi / 4)
        XCTAssertNotEqual(FieldSim.landing(of: shot, pieces: [plank]), clear)
    }

    func testOffenseBallLeavesTheTop() {
        var sim = FieldSim(mode: .offense)
        sim.launch(vx: 0)
        var event: FieldSim.Event?
        for _ in 0..<600 where event == nil { event = sim.advance(1.0 / 60.0) }
        guard case .exited(let shot)? = event else { return XCTFail("got \(String(describing: event))") }
        XCTAssertEqual(shot.x, 180, accuracy: 1)
        XCTAssertGreaterThan(shot.vy, 0)
    }

    func testMissingThePaddleLosesTheBall() {
        var sim = FieldSim(mode: .offense, pieces: [Piece(kind: .ramp, pos: V2(180, 300), angle: 0)])
        sim.launch(vx: 0)       // straight up into a flat ramp, back down past the paddle
        sim.movePaddle(to: 40)
        var event: FieldSim.Event?
        for _ in 0..<600 where event == nil { event = sim.advance(1.0 / 60.0) }
        XCTAssertEqual(event, .lost)
    }

    func testDeterministic() {
        let pieces = [Piece(kind: .bumper, pos: V2(150, 250)), Piece(kind: .peg, pos: V2(200, 350))]
        let shot = Shot(x: 170, vx: 40, vy: 518)
        XCTAssertEqual(FieldSim.landing(of: shot, pieces: pieces), FieldSim.landing(of: shot, pieces: pieces))
    }
}

final class CPUTests: XCTestCase {
    func testHardCPUHitsAimedBucketOnEmptyFieldMostOfTheTime() {
        var brain = CPUBrain(difficulty: .hard, seed: 42)
        var hits = 0
        for _ in 0..<40 {
            let shot = brain.chooseShot()
            if case .bucket = FieldSim.landing(of: shot, pieces: []) { hits += 1 }
        }
        XCTAssertEqual(hits, 40)
    }

    func testCPUEventuallySpellsNICEAgainstEmptyField() {
        var brain = CPUBrain(difficulty: .hard, seed: 5)
        var state = MatchState(seed: 11, rules: .original)
        state.attacker = 1
        var guesses = 0
        while state.winner == nil, guesses < 200 {
            guard state.attacker == 1 else { state.attacker = 1; continue }
            brain.needed = state.players[1].nextLetter ?? "N"
            let landing = FieldSim.landing(of: brain.chooseShot(), pieces: [])
            let outcome = state.apply(landing)
            brain.feedback(outcome)
            guesses += 1
        }
        XCTAssertEqual(state.winner, 1, "took \(guesses) shots")
    }
}
