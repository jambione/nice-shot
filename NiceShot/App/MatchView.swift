import SwiftUI

struct MatchView: View {
    @Environment(\.theme) private var theme
    let model: MatchModel
    var onExit: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            scoreboard
            roleLine
            intelRow
            FieldView(model: model)
                .overlay(alignment: .center) { bannerOverlay }
            controls
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .task {
            let clock = ContinuousClock()
            var last = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = clock.now
                let d = now - last
                let dt = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
                last = now
                model.tick(dt)
            }
        }
    }

    // MARK: Pieces of the screen

    private var scoreboard: some View {
        HStack {
            progress(title: "YOU", index: model.human)
            Spacer()
            Button("Quit", action: onExit).font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(theme.inkDim.color)
            Spacer()
            progress(title: "CPU", index: model.cpu)
        }
        .padding(.top, 4)
    }

    private func progress(title: String, index: Int) -> some View {
        let done = model.state.players[index].progress
        return HStack(spacing: 4) {
            Text(title).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(theme.inkDim.color).fixedSize()
            ForEach(0..<4, id: \.self) { i in
                Text(String(Word.target[i]))
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .frame(width: 22, height: 28)
                    .foregroundStyle(i < done ? theme.onAccent.color : theme.inkDim.color.opacity(0.5))
                    .background(i < done ? theme.accent.color : theme.panel.color, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    /// What you've learned about the CPU's four buckets (position only, never letters you haven't earned).
    private var intelRow: some View {
        HStack(spacing: 6) {
            Text("THEIR BUCKETS").font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(theme.inkDim.color).fixedSize()
            ForEach(0..<Field.bucketCount, id: \.self) { i in
                let letter = model.found[i]
                let out = model.ruledOut[i]?.sorted().map(String.init).joined() ?? ""
                VStack(spacing: 0) {
                    Text(letter.map(String.init) ?? "?")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(letter != nil ? theme.onAccent.color : theme.ink.color)
                    Text(out.isEmpty ? " " : "not " + out)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(letter != nil ? theme.onAccent.color : theme.danger.color)
                }
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(letter != nil ? theme.accent.color : theme.panel.color, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .stroke(model.lastLanding == i ? theme.bucket.color : .clear, lineWidth: 2))
            }
        }
    }

    private var roleLine: some View {
        Text(roleText + (model.sonarReady && model.isAttacking ? "  📡 SONAR READY" : ""))
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(model.isAttacking ? theme.positive.color : theme.obstacle.color)
    }

    private var roleText: String {
        switch (model.isAttacking, model.phase) {
        case (true, .building): "OFFENSE: place ramps, then Ready"
        case (true, .aiming): "OFFENSE: drag the paddle, flick to launch"
        case (true, .waiting): "Ball is on their field…"
        case (true, _): "OFFENSE"
        case (false, .building): "DEFENSE: place obstacles, then Ready"
        case (false, _): "DEFENSE: no paddle, protect your buckets"
        }
    }

    @ViewBuilder private var bannerOverlay: some View {
        if model.phase == .banner || model.phase == .gameOver {
            VStack(spacing: 12) {
                Text(model.banner)
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(model.bannerGood ? theme.positive.color : theme.danger.color)
                if model.phase == .gameOver {
                    Button("Menu", action: onExit).buttonStyle(ChunkyButtonStyle(prominent: true))
                }
            }
            .padding(20)
            .background(theme.panel.color, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    @ViewBuilder private var controls: some View {
        if model.phase == .building {
            VStack(spacing: 6) {
                HStack {
                    ForEach(model.tools) { kind in
                        Button(kind.cost > 0 ? "\(kind.title) \(kind.cost)" : kind.title) { model.tool = kind }
                            .buttonStyle(ChunkyButtonStyle(prominent: model.tool == kind))
                    }
                    Spacer()
                    Text(model.isAttacking ? "\(model.piecesUsed)/\(model.pieceLimit)"
                         : "\(model.piecesUsed)/\(model.pieceLimit) pts · \(model.editsUsed)/\(Field.editsPerTurn) edits")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.inkDim.color)
                }
                HStack {
                    Button("Undo") { model.removeLast() }.buttonStyle(ChunkyButtonStyle())
                    Button("Clear") { model.clearPieces() }.buttonStyle(ChunkyButtonStyle())
                    Spacer()
                    Button("Ready") { model.ready() }.buttonStyle(ChunkyButtonStyle(prominent: true))
                }
            }
        } else {
            Color.clear.frame(height: 98)
        }
    }
}
