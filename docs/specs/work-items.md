# Work items

Done:
- [x] Rules engine (`Rules.swift`) with tests
- [x] Deterministic field physics (`FieldSim.swift`) with tests
- [x] CPU opponent, three levels (`CPU.swift`)
- [x] SwiftUI home, match and field screens; full vs-CPU loop

- [x] Position feedback, 2 shots per turn, defense budget and edit cap, ghost paths, sonar ping

Next, in order:
1. [ ] Playtest and tune: ball speed, gravity, piece sizes, CPU levels (target: Medium wins ~50% vs a new player). Add an "equal turns" option.
2. [ ] Aim guide and paddle feel: show launch direction while dragging; haptics on bounce and on ✓.
3. [ ] Sound and juice: bucket splash, ✓ / ✗ stinger, ball trail.
4. [ ] `Opponent` protocol; refactor `MatchModel` so CPU and remote are interchangeable.
5. [ ] Copy `PeerLink`/`PlayerIdentity` from napkin-quest; add Bonjour service `_nice-shot._tcp`; lobby (host / join).
6. [ ] Network messages (see design.md) with version check and reconnect handling.
7. [ ] Pieces: more obstacle types (spinner, moving bar, sticky pad); power-ups.
8. [ ] Settings (themes, CPU level, haptics), stats, app icon.
9. [ ] Game Center online play behind the same `Opponent` protocol.
