import SwiftUI

/// Legacy wrapper forwarding to the new progressive-disclosure TitleHomeView.
struct LauncherWindowView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        TitleHomeView(viewModel: viewModel)
    }
}
