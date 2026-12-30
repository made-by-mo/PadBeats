import PadBeatsCore
import SwiftUI

func quadPath(_ pts: [CGPoint]) -> Path {
    var path = Path()
    guard let first = pts.first else { return path }
    path.move(to: first)
    for pt in pts.dropFirst() {
        path.addLine(to: pt)
    }
    path.closeSubpath()
    return path
}

struct ReflectionStageView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        Group {
            switch viewModel.phase {
            case .launcher:
                TitleHomeView(viewModel: viewModel)
            case .songSelect:
                SongSelectView(viewModel: viewModel)
            case .scoreboard:
                ScoreboardView(viewModel: viewModel)
            case .settings:
                SettingsView(viewModel: viewModel)
            case .tourTilt, .tourCorners:
                GuidedTourOverlayView(viewModel: viewModel)
            case .playing, .paused, .results:
                if viewModel.playMode == .trackpadGlow {
                    TrackpadGlowStageView(viewModel: viewModel)
                } else {
                    DirectScreenStageView(viewModel: viewModel)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
