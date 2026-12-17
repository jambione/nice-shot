import Foundation

// SplitMix64, stored in the game state (spec 4). The same seed always continues
// the same sequence, and encoding the value keeps the place in that sequence.
// The game never reads the system clock or a global random source.

/// A deterministic generator. `state` is the whole position in the sequence.
/// JSON stores it as a decimal string: a JSON number cannot hold every `UInt64`,
/// and a sent game has to continue the same rolls.
struct SeededRandom: Codable, Equatable, Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    private enum CodingKeys: String, CodingKey { case state }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .state)
        guard let state = UInt64(text) else {
            throw DecodingError.dataCorruptedError(
                forKey: .state, in: container,
                debugDescription: "SeededRandom state must be a decimal UInt64")
        }
        self.state = state
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(String(state), forKey: .state)
    }

    /// The next 64 bits. This is the SplitMix64 mix: add the golden-ratio
    /// constant, then the Stafford mix.
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// A uniform value inside `range`, including both ends.
    /// The span must fit in an `Int` (every roll in this game does).
    mutating func roll(_ range: ClosedRange<Int>) -> Int {
        let span = range.upperBound - range.lowerBound + 1
        precondition(span > 0, "roll range does not fit in an Int")
        return range.lowerBound + Int(next(upperBound: UInt64(span)))
    }

    /// Uniform in `0..<upperBound`, without modulo bias (Lemire's method).
    private mutating func next(upperBound: UInt64) -> UInt64 {
        precondition(upperBound > 0)
        var random = next()
        var (high, low) = random.multipliedFullWidth(by: upperBound)
        if low < upperBound {
            let threshold = (0 &- upperBound) % upperBound
            while low < threshold {
                random = next()
                (high, low) = random.multipliedFullWidth(by: upperBound)
            }
        }
        return high
    }
}
