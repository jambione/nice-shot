# Nice Shot: design

## The idea
Two players, two fields. Each field has a paddle area and, at the bottom, four buckets holding N, I, C, E in a random order (never plain NICE). First to land N, I, C, E in order, in the opponent's buckets, wins. You can't see the opponent's field or their letter order. You only hear "right letter" or "no".

## A turn
1. **Build.** Attacker places up to 3 ramps on their own field. Defender places up to 4 obstacles (bar, peg, bumper) on their own field. Pieces persist between turns; tap a plank to rotate it 30 degrees.
2. **Shoot.** Attacker drags the paddle; the ball rides on it. Lift the finger to launch; the flick sets the angle. The ball bounces (constant speed, no gravity, Breakout paddle angles) and leaves the top edge. Missing the paddle loses the ball.
3. **Land.** The ball enters the defender's field at the same x, mirrored heading down. Gravity, obstacles, buckets. The defender watches it happen; the attacker waits.
4. **Result.** Attacker: correct letter, wrong, or lost. Wrong changes nothing. Then swap roles.

## Rule changes after CPU self-play (see docs/selfplay-rule-variants.txt)
- **Position feedback:** after a shot you learn which bucket position (1-4) it landed in, never the letter. Your phone keeps notes ("bucket 3 is not N").
- **2 shots per turn:** the attacker keeps offense for two shots (second skips building). Same total shots, half the turn swaps.
- **Defense budget:** 6 points (peg 1, bar 2, bumper 3) and at most 3 edits per defense turn, so you can't refill the field every time.
- **Defender's read:** paths of the last 3 incoming shots are drawn as ghost lines on your defense field, plus the live ball's trail.
- **Sonar ping:** after 3 misses in a row, your next shot also reveals the letter it landed on.

## Deduction
Because the attacker only gets right/wrong and can't see the defender's obstacles, they must reason: "I aimed at bucket 2 and got a miss; was it the wrong bucket, or was I deflected?" Defenders win by making repeat shots unreliable.

## Fields
360 x 640 logical points, y down. Buckets 90 wide at the bottom, paddle just above them. Offense speed 520 pt/s constant. Defense gravity 720 pt/s2. Constants in `Field` (`Game/Pieces.swift`).

## Multiplayer messages (planned)
`hello(name, version)`, `ready`, `shot(Shot)` attacker to defender, `landing(Landing)` defender to attacker (the attacker's UI only shows right/wrong; the bucket index is used for rules only), `rematch`. Bucket layouts never leave their owner's phone.

## Assumptions to confirm
- Buckets sit below the paddle (ball rises from paddle, falls into buckets on defense).
- First attacker is random; the match ends the moment someone spells NICE, so the second attacker may have one fewer shot. Consider an equal-turns rule.
- You see your own bucket letters at all times.
