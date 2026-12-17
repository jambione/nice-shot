import XCTest
@testable import NiceShot

/// Two CPUs play full matches. Prints stats so we can judge pacing and balance.
final class SelfPlayTests: XCTestCase {
    struct Result { var turns = 0; var winner = 0; var correct = 0; var wrong = 0; var lost = 0; var longestDrought = 0 }

    func play(_ da: Difficulty, _ db: Difficulty, rules: RuleSet, seed: UInt64) -> Result {
        var state = MatchState(seed: seed, rules: rules)
        var brains = [CPUBrain(difficulty: da, seed: seed &+ 1), CPUBrain(difficulty: db, seed: seed &+ 2)]
        var obstacles = [brains[0].chooseObstacles(), brains[1].chooseObstacles()]
        var r = Result()
        var drought = [0, 0]
        while state.winner == nil, r.turns < 400 {
            let a = state.attacker, d = state.defender
            brains[a].needed = state.players[a].nextLetter ?? "N"
            let shot = brains[a].chooseShot()
            let landing = FieldSim.landing(of: shot, pieces: obstacles[d])
            let outcome = state.apply(landing)
            brains[a].feedback(outcome)
            r.turns += 1
            switch outcome {
            case .correct: r.correct += 1; drought[a] = 0
            case .wrong: r.wrong += 1; drought[a] += 1
            case .lost: r.lost += 1; drought[a] += 1
            }
            r.longestDrought = max(r.longestDrought, drought[a])
            // Defenders rebuild now and then, like a human tweaking.
            if r.turns % 3 == 0 { obstacles[d] = brains[d].chooseObstacles() }
        }
        r.winner = state.winner ?? -1
        return r
    }

    /// Slow (minutes). Run with: TEST_RUNNER_SELFPLAY=1 xcodebuild ... test -only-testing:NiceShotTests/SelfPlayTests
    func testReport() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SELFPLAY"] != nil, "opt-in: set TEST_RUNNER_SELFPLAY=1")
        let matches = 300
        var out = "\n=== SELF PLAY (\(matches) matches per row; shots = total shots by both players) ===\n"
        let variants: [(String, RuleSet)] = [
            ("original (1 shot, right/no only)", .original),
            ("position feedback (1 shot)", RuleSet(shotsPerTurn: 1, revealsPosition: true)),
            ("position + 2 shots/turn", RuleSet(shotsPerTurn: 2, revealsPosition: true, sonarAfterMisses: 0)),
            ("position + 2 shots + sonar", .standard),
        ]
        let pairs: [(Difficulty, Difficulty)] = [(.easy, .easy), (.medium, .medium), (.hard, .hard), (.hard, .easy)]
        for (name, rules) in variants {
            out += "\n-- \(name)\n"
            for (a, b) in pairs {
                var results: [Result] = []
                for s in 1...matches { results.append(play(a, b, rules: rules, seed: UInt64(s) * 7919)) }
                let n = Double(matches)
                let shots = results.map { Double($0.turns) }.sorted()
                let total = shots.reduce(0, +)
                let swaps = total / Double(rules.shotsPerTurn) / n
                let strongerWins = Double(results.filter { $0.winner == 0 }.count) / n   // seat 0 attacks first or not; seat is random
                _ = strongerWins
                out += String(format: "%@ vs %@: avg %.1f shots (p90 %.0f, max %.0f) = %.1f turns | right %.0f%% | worst drought %d shots\n",
                              a.title, b.title, total / n, shots[Int(n * 0.9)], shots.last!, swaps,
                              Double(results.reduce(0) { $0 + $1.correct }) / total * 100,
                              results.map(\.longestDrought).max() ?? 0)
            }
            // Skill check: does the Hard seat (0) beat the Easy seat (1)?
            var hardWins = 0
            for s in 1...matches where play(.hard, .easy, rules: rules, seed: UInt64(s) * 104729).winner == 0 { hardWins += 1 }
            out += String(format: "Hard beats Easy %.0f%% of matches\n", Double(hardWins) / Double(matches) * 100)
        }
        print(out)
        try? out.write(toFile: "/private/tmp/claude-501/s/967816502369/scratchpad/selfplay2.txt", atomically: true, encoding: .utf8)
    }
}
