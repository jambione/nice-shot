import SwiftUI

struct HomeView: View {
    @Environment(\.theme) private var theme
    @State private var difficulty = Difficulty.medium
    @State private var match: MatchModel?

    var body: some View {
        ZStack {
            theme.background.color.ignoresSafeArea()
            if let match {
                MatchView(model: match) { self.match = nil }
            } else {
                VStack(spacing: 22) {
                    Spacer()
                    Text("NICE\nSHOT")
                        .font(.system(size: 64, weight: .black, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(theme.accent.color)
                    Text("Spell NICE in your opponent's buckets.\nYou can't see their field.")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(theme.inkDim.color)
                    Spacer()
                    Picker("CPU level", selection: $difficulty) {
                        ForEach(Difficulty.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 40)
                    Button("Play vs CPU") { match = MatchModel(difficulty: difficulty) }
                        .buttonStyle(ChunkyButtonStyle(prominent: true))
                    Button("Play a friend (soon)") {}
                        .buttonStyle(ChunkyButtonStyle())
                        .disabled(true).opacity(0.5)
                    Spacer().frame(height: 30)
                }
                .foregroundStyle(theme.ink.color)
            }
        }
    }
}
