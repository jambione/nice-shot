import SwiftUI

/// Draws one field (360 x 640 logical points, scaled to fit) and turns touches into model calls.
struct FieldView: View {
    @Environment(\.theme) private var theme
    let model: MatchModel
    @State private var lastX = 0.0
    @State private var lastTime = Date()
    @State private var flick = 0.0

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / Field.width, geo.size.height / Field.height)
            let size = CGSize(width: Field.width * scale, height: Field.height * scale)
            Canvas { ctx, _ in draw(&ctx, scale: scale) }
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border.color, lineWidth: 2))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            guard model.phase == .aiming else { return }
                            let x = v.location.x / scale
                            let now = Date()
                            let dt = now.timeIntervalSince(lastTime)
                            if dt > 0, dt < 0.2 { flick = flick * 0.6 + ((x - lastX) / dt) * 0.4 }
                            lastX = x; lastTime = now
                            model.dragPaddle(to: x)
                        }
                        .onEnded { v in
                            if model.phase == .building {
                                model.tap(at: V2(v.location.x / scale, v.location.y / scale))
                            } else if model.phase == .aiming {
                                model.releasePaddle(flick: flick * 0.5)
                                flick = 0
                            }
                        }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draw(_ ctx: inout GraphicsContext, scale s: CGFloat) {
        let bg = Gradient(colors: [theme.fieldTop.color, theme.fieldBottom.color])
        ctx.fill(Path(CGRect(x: 0, y: 0, width: Field.width * s, height: Field.height * s)),
                 with: .linearGradient(bg, startPoint: .zero, endPoint: CGPoint(x: 0, y: Field.height * s)))

        // Buckets with this player's own letters.
        let layout = model.state.players[model.human].layout
        for i in 0..<Field.bucketCount {
            let x = Double(i) * Field.bucketWidth
            let rect = CGRect(x: x * s + 2, y: Field.bucketTop * s, width: (Field.bucketWidth - 4) * s,
                              height: (Field.height - Field.bucketTop) * s)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 6 * s), with: .color(theme.bucket.color.opacity(0.22)))
            ctx.stroke(Path(roundedRect: rect, cornerRadius: 6 * s), with: .color(theme.bucket.color), lineWidth: 2)
            ctx.draw(Text(String(layout[i])).font(.system(size: 34 * s, weight: .black, design: .rounded))
                .foregroundColor(theme.bucket.color),
                     at: CGPoint(x: (x + Field.bucketWidth / 2) * s, y: (Field.bucketTop + 50) * s))
        }

        // Where recent incoming shots went (defense), plus the live ball's path.
        if model.sim.mode == .defense {
            for (n, g) in model.ghosts.enumerated() {
                stroke(&ctx, g, s, theme.ink.color.opacity(0.12 + 0.1 * Double(n)), dash: true)
            }
            stroke(&ctx, model.sim.trail, s, theme.accent.color.opacity(0.7), dash: false)
        }

        // Pieces.
        for piece in model.currentPieces {
            switch piece.shape {
            case .segment(let a, let b):
                var path = Path()
                path.move(to: CGPoint(x: a.x * s, y: a.y * s))
                path.addLine(to: CGPoint(x: b.x * s, y: b.y * s))
                let color = piece.kind == .ramp ? theme.ramp : theme.obstacle
                ctx.stroke(path, with: .color(color.color), style: StrokeStyle(lineWidth: 7 * s, lineCap: .round))
            case .circle(let c, let r):
                let color = piece.kind == .bumper ? theme.bumper : theme.obstacle
                let rect = CGRect(x: (c.x - r) * s, y: (c.y - r) * s, width: 2 * r * s, height: 2 * r * s)
                ctx.fill(Path(ellipseIn: rect), with: .color(color.color))
                ctx.stroke(Path(ellipseIn: rect), with: .color(theme.ink.color), lineWidth: 2)
            }
        }

        // Paddle (offense only).
        if model.sim.mode == .offense {
            let rect = CGRect(x: (model.sim.paddleX - Field.paddleWidth / 2) * s, y: Field.paddleY * s,
                              width: Field.paddleWidth * s, height: Field.paddleHeight * s)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 5 * s), with: .color(theme.accent.color))
        }

        // Ball.
        if let b = model.sim.ball {
            let r = Field.ballRadius
            ctx.fill(Path(ellipseIn: CGRect(x: (b.x - r) * s, y: (b.y - r) * s, width: 2 * r * s, height: 2 * r * s)),
                     with: .color(theme.ball.color))
        }
    }

    private func stroke(_ ctx: inout GraphicsContext, _ pts: [V2], _ s: CGFloat, _ color: Color, dash: Bool) {
        guard pts.count > 1 else { return }
        var path = Path()
        path.move(to: CGPoint(x: pts[0].x * s, y: pts[0].y * s))
        for p in pts.dropFirst() { path.addLine(to: CGPoint(x: p.x * s, y: p.y * s)) }
        ctx.stroke(path, with: .color(color),
                   style: StrokeStyle(lineWidth: 2.5 * s, lineCap: .round, lineJoin: .round, dash: dash ? [6 * s, 5 * s] : []))
    }
}
