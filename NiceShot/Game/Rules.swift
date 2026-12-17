import Foundation

// The rules of Nice Shot as plain Swift. No UI, no physics, no network, so it is
// all unit-testable. See docs/design.md for the human-readable rules.

enum Word {
    static let target: [Character] = ["N", "I", "C", "E"]
}

/// Where a ball ended up on a defender's field.
enum Landing: Equatable, Codable {
    case bucket(Int)
    /// Never settled in a bucket (timeout, or the attacker missed their own paddle).
    case lost
}

/// Tunable rules, so variants can be compared by self-play (see SelfPlayTests).
struct RuleSet: Equatable {
    /// Shots the attacker takes before roles swap.
    var shotsPerTurn = 2
    /// After a shot the attacker learns which bucket position (1-4) it landed in,
    /// but never the letter. Off = only "right letter" or "no".
    var revealsPosition = true

    /// After this many misses in a row, the next shot also reveals the letter it hit
    /// (a "sonar ping"). 0 = off.
    var sonarAfterMisses = 3

    static let original = RuleSet(shotsPerTurn: 1, revealsPosition: false, sonarAfterMisses: 0)
    static let standard = RuleSet()
}

/// What the attacker is told. `bucket` is only filled in when the rules reveal position.
enum ShotOutcome: Equatable {
    case correct(Character, bucket: Int?)
    /// `revealed` is the letter in the bucket, only when a sonar ping fired.
    case wrong(bucket: Int?, revealed: Character?)
    case lost
}

struct PlayerState: Equatable {
    /// `layout[bucket]` is the letter in that bucket. A shuffle of N, I, C, E that is
    /// never plain NICE. Only the owner of the field can see it.
    var layout: [Character]
    /// How many letters of NICE this player has landed in order.
    var progress = 0

    var nextLetter: Character? { progress < Word.target.count ? Word.target[progress] : nil }
    var hasWon: Bool { progress >= Word.target.count }

    static func shuffledLayout(_ rng: inout SeededRandom) -> [Character] {
        var letters = Word.target
        repeat {
            for i in stride(from: letters.count - 1, to: 0, by: -1) {
                letters.swapAt(i, rng.roll(0...i))
            }
        } while letters == Word.target
        return letters
    }
}

struct MatchState: Equatable {
    var players: [PlayerState]
    /// Index of the player on offense this turn.
    var attacker: Int
    var turn = 1
    var winner: Int?
    var rules: RuleSet
    /// Misses in a row, per player (wrong or lost).
    var missStreak = [0, 0]
    /// Shots the attacker still has this turn.
    var shotsLeft: Int

    var defender: Int { 1 - attacker }
    func sonarReady(_ player: Int) -> Bool { rules.sonarAfterMisses > 0 && missStreak[player] >= rules.sonarAfterMisses }

    init(seed: UInt64, rules: RuleSet = .standard) {
        self.rules = rules
        shotsLeft = rules.shotsPerTurn
        var rng = SeededRandom(seed: seed)
        players = [
            PlayerState(layout: PlayerState.shuffledLayout(&rng)),
            PlayerState(layout: PlayerState.shuffledLayout(&rng)),
        ]
        attacker = rng.roll(0...1)
    }

    /// Resolve this turn's shot, then swap offense and defense (unless someone won).
    @discardableResult
    mutating func apply(_ landing: Landing) -> ShotOutcome {
        guard winner == nil else { return .lost }
        let outcome: ShotOutcome
        switch landing {
        case .lost:
            outcome = .lost
        case .bucket(let index):
            let letter = players[defender].layout[index]
            let shown = rules.revealsPosition ? index : nil
            if let needed = players[attacker].nextLetter, letter == needed {
                players[attacker].progress += 1
                outcome = .correct(letter, bucket: shown)
            } else {
                let ping = rules.sonarAfterMisses > 0 && missStreak[attacker] >= rules.sonarAfterMisses
                outcome = .wrong(bucket: shown, revealed: ping ? letter : nil)
            }
        }
        if case .correct = outcome { missStreak[attacker] = 0 } else {
            // A ping that fired is spent; the streak starts over.
            if case .wrong(_, let revealed?) = outcome { _ = revealed; missStreak[attacker] = 0 } else { missStreak[attacker] += 1 }
        }
        if players[attacker].hasWon {
            winner = attacker
        } else {
            shotsLeft -= 1
            if shotsLeft <= 0 {
                attacker = defender
                turn += 1
                shotsLeft = rules.shotsPerTurn
            }
        }
        return outcome
    }
}
