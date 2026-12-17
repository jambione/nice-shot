# Nice Shot

An iPhone two-player game. Each player has a Breakout-style field with four buckets holding the letters N, I, C, E in a random order. You win by landing balls in the *opponent's* buckets in the order N-I-C-E. You cannot see their field; you only learn whether a shot was the right letter. Full design: `docs/design.md`. Backlog: `docs/specs/work-items.md`.

## Core decisions (don't change without asking)

- **Alternating turns.** One shot per turn. The attacker has a paddle and builds ramps. The defender has no paddle and builds obstacles. Roles swap after every shot.
- **Each phone simulates its own field.** A shot leaves the attacker's top edge as `Shot(x, vx, vy)` and enters the defender's top edge at the same x and angle, heading down. The defender's phone runs it and reports `Landing`.
- **Attacker feedback is only right letter / not.** Never which bucket.
- **Wrong letter changes nothing.** You just need the next letter.
- **Local multiplayer** via MultipeerConnectivity (reuse `napkin-quest/NapkinQuest/Net/PeerLink.swift`). Online play (Game Center) later, behind a protocol.
- **CPU opponent plays by the human's rules:** it sees only its own field and ✓/✗ feedback. Levels: easy, medium, hard.

## Tech

Swift, SwiftUI Canvas (no SpriteKit), iOS 17+, iPhone only, XcodeGen (`project.yml`; never commit the `.xcodeproj`). Physics is our own deterministic sim (`Game/FieldSim.swift`) so it runs headless for the CPU and gives the same result on any phone.

## How to work

- Game logic lives in plain Swift in `NiceShot/Game/` with tests in `NiceShotTests/`. Views stay thin.
- Run tests: `xcodegen generate && xcodebuild -project NiceShot.xcodeproj -scheme NiceShot -destination 'platform=iOS Simulator,name=NiceShot iPhone 17 Pro' test`
- One backlog item per change; keep the app building.
- Reused from napkin-quest: `SeededRandom`, the `Paint`/`Theme` idea, the PeerLink approach.
